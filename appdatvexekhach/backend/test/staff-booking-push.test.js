// Test notification routing with mock SQL/providers (no Firebase credentials or live SQL needed).
const test = require('node:test');
const assert = require('node:assert/strict');
process.env.JWT_SECRET = 'mock-test-secret-only-not-credential';
let state;
const type = () => {};
const replaceModule = (specifier, exports) => {
  const id = require.resolve(specifier);
  require.cache[id] = { id, filename: id, loaded: true, exports };
};
replaceModule('../src/db', {
  sql: { NVarChar: type, Int: type, MAX: -1 },
  query: async (statement, params) => {
    if (/SELECT Id, FullName, Email, Role, IsActive FROM dbo.Users/.test(statement)) {
      const user = state.users.find(u => u.Id === params.id[1]);
      return user ? [{ Id: user.Id, FullName: 'Test', Email: 'demo@example.test', Role: user.role, IsActive: user.active }] : [];
    }
    if (/SELECT Id FROM dbo.Users WHERE Role = N'CUSTOMER'/.test(statement)) {
      return state.users.filter(u => u.role === 'CUSTOMER' && u.active);
    }
    if (/SELECT DISTINCT UserId FROM dbo.Bookings/.test(statement)) return [{ UserId: 12 }];
    if (/DELETE FROM dbo.DeviceTokens/.test(statement)) {
      state.removed.push(params.t[1]);
      if (state.cleanupFailure) throw new Error('mock cleanup failed');
      return [];
    }
    if (/SELECT Id FROM dbo.Users/.test(statement)) {
      assert.match(statement, /Role = N'STAFF' AND IsActive = 1 AND Id <> @customerId/);
      assert.equal(params.customerId[1], state.booking.userId);
      if (state.staffLookupError) throw new Error('mock staff query failed');
      return state.users.filter(u => u.role === 'STAFF' && u.active && u.Id !== params.customerId[1]);
    }
    if (/SELECT UserId, Token FROM dbo.DeviceTokens/.test(statement)) {
      return params.ids[1].split(',').filter(id => !state.noToken.includes(Number(id)))
        .flatMap(id => [{ UserId: Number(id), Token: 'device-' + id },
          ...(state.extraDevice.includes(Number(id)) ? [{ UserId: Number(id), Token: 'extra-' + id }] : [])]);
    }
    if (/INSERT INTO dbo.NotificationLogs/.test(statement)) {
      state.logs.push({ audience: params.audience[1], channel: params.channel[1] });
      return [];
    }
    throw Error('Unmocked SQL: ' + statement);
  },
});
replaceModule('../src/services/bookingService', { getBookingById: async () => state.booking });
replaceModule('../src/services/push/fcm', {
  isConfigured: () => state.fcmConfigured,
  sendToTokens: async (tokens, message) => {
    state.messages.push({ tokens, message, channel: 'FCM' });
    if (state.failCustomer && message.data.type === 'PAYMENT_SUCCESS') throw new Error('mock FCM failure');
    const successfulTokens = tokens.filter(t => !state.failedTokens.includes(t));
    return { sent: successfulTokens.length, failed: tokens.length - successfulTokens.length,
      successfulTokens, invalidTokens: tokens.filter(t => state.invalidTokens.includes(t)),
      error: successfulTokens.length < tokens.length ? 'mock token failed' : undefined };
  },
});
replaceModule('../src/services/push/onesignal', {
  isConfigured: () => state.oneSignalConfigured,
  sendToUsers: async (ids, message) => {
    state.messages.push({ ids, message, channel: 'ONESIGNAL' });
    if (state.backupFailure) throw new Error('mock OneSignal failure');
    return { sent: ids.length, failed: 0 };
  },
});
const notifications = require('../src/services/notificationService');
const setup = () => {
  state = {
    booking: { id: 3, userId: 12, code: 'MOCK1', status: 'PAID', seats: ['A2'],
      trip: { origin: 'Hà Nội', destination: 'Hải Phòng', status: 'SCHEDULED' },
      pickup: { time: '2026-12-30T00:00:00Z', name: 'Bến xe' } },
    users: [{ Id: 12, role: 'CUSTOMER', active: true }, { Id: 20, role: 'STAFF', active: true },
      { Id: 21, role: 'STAFF', active: false }, { Id: 22, role: 'STAFF', active: true },
      { Id: 23, role: 'ADMIN', active: true }, { Id: 24, role: 'CUSTOMER', active: true }],
    messages: [], logs: [], fcmConfigured: true, oneSignalConfigured: true,
    noToken: [], extraDevice: [], failedTokens: [], invalidTokens: [], removed: [],
  };
};
test('Vé PAID: một tin đến chủ vé và một tin riêng chỉ đến các STAFF hoạt động', async () => {
  setup();
  const result = await notifications.notifyPaymentSuccess(3);
  assert.equal(result.customer.sent, 1);
  assert.equal(result.staff.sent, 2);
  assert.equal(state.messages.length, 2);
  const customer = state.messages.find(x => x.message.data.type === 'PAYMENT_SUCCESS');
  const staff = state.messages.find(x => x.message.data.type === 'STAFF_BOOKING_PAID');
  assert.deepEqual(customer.tokens, ['device-12']);
  assert.deepEqual(staff.tokens, ['device-20', 'device-22']);
  assert.equal(staff.message.title, 'Có khách đặt vé thành công');
  assert.match(staff.message.body, /MOCK1.*Hà Nội.*Hải Phòng/);
  assert.match(staff.message.body, /07:00 30\/12\/2026/);
  assert.equal(staff.message.data.bookingId, 3);
  assert.deepEqual(state.logs.map(x => x.audience).sort(), ['BOOKING:MOCK1', 'STAFF_BOOKING:MOCK1']);
});
test('Đơn PENDING, vé bị huỷ hoặc không tồn tại: không có push', async () => {
  setup();
  state.booking.status = 'PENDING';
  assert.equal(await notifications.notifyPaymentSuccess(3), null);
  state.booking.status = 'PAID';
  state.booking.trip.status = 'CANCELLED';
  assert.equal(await notifications.notifyPaymentSuccess(3), null);
  state.booking = null;
  assert.equal(await notifications.notifyPaymentSuccess(3), null);
  assert.equal(state.messages.length, 0);
});
test('Không có STAFF hoạt động: chỉ gửi khách, không báo lỗi đặt vé', async () => {
  setup();
  state.users.forEach(u => { if (u.role === 'STAFF') u.active = false; });
  const result = await notifications.notifyPaymentSuccess(3);
  assert.equal(result.customer.sent, 1);
  assert.equal(result.staff, null);
  assert.equal(state.messages.length, 1);
});
test('FCM gửi cho khách lỗi: nhân viên vẫn được báo', async () => {
  setup();
  state.failCustomer = true;
  const result = await notifications.notifyPaymentSuccess(3);
  assert.equal(result.customer.failed, 0);
  assert.equal(result.customer.channel, 'ONESIGNAL');
  assert.equal(result.customer.fallbackUsed, true);
  assert.equal(result.staff.sent, 2);
});
test('Truy vấn nhân viên lỗi: khách vẫn nhận thông báo', async () => {
  setup();
  state.staffLookupError = true;
  const result = await notifications.notifyPaymentSuccess(3);
  assert.equal(result.customer.sent, 1);
  assert.equal(result.staff, null);
});
test('FCM chưa cấu hình: giữ cơ chế dự phòng OneSignal cho cả hai nhóm', async () => {
  setup();
  state.fcmConfigured = false;
  await notifications.notifyPaymentSuccess(3);
  assert.deepEqual(state.messages.map(m => m.channel), ['ONESIGNAL', 'ONESIGNAL']);
  assert.deepEqual(state.messages.find(m => m.message.data.type === 'STAFF_BOOKING_PAID').ids, [20, 22]);
});

const msg = { title: 'Demo', body: 'Nội dung', data: { type: 'ADMIN_MESSAGE' } };
test('Firebase thành công tất cả: không gọi OneSignal, đếm theo người nhận không theo thiết bị', async () => {
  setup();
  state.extraDevice = [12];
  const r = await notifications.sendToUsers([12, 20, 12], msg);
  assert.equal(r.recipients, 2);
  assert.equal(r.sent, 2);
  assert.equal(r.failed, 0);
  assert.equal(r.fallbackUsed, false);
  assert.equal(state.messages.length, 1);
  assert.equal(state.messages[0].tokens.length, 3);
});
test('FCM thành công một phần: dự phòng đúng người không có token hoặc tất cả token lỗi', async () => {
  setup();
  state.extraDevice = [12];
  state.failedTokens = ['extra-12', 'device-20'];
  state.invalidTokens = ['device-20'];
  state.noToken = [22];
  const r = await notifications.sendToUsers([12, 20, 22], msg);
  assert.deepEqual(state.messages[1].ids, [20, 22]);
  assert.deepEqual(state.removed, ['device-20']);
  assert.equal(r.sent, 3);
  assert.equal(r.failed, 0);
  assert.equal(r.channel, 'FCM+ONESIGNAL');
  assert.deepEqual(r.attempts.map(a => [a.channel, a.recipients, a.sent, a.failed]),
    [['FCM', 3, 1, 2], ['ONESIGNAL', 2, 2, 0]]);
});
test('FCM không có token: tự động OneSignal', async () => {
  setup();
  state.noToken = [12];
  const r = await notifications.sendToUsers([12], msg);
  assert.equal(r.channel, 'ONESIGNAL');
  assert.equal(r.sent, 1);
  assert.deepEqual(state.messages.map(m => m.channel), ['ONESIGNAL']);
  assert.deepEqual(state.messages[0].ids, [12]);
});
test('Lỗi xoá token không làm gửi trùng cho người đã được Firebase chấp nhận', async () => {
  setup();
  state.failedTokens = ['device-20'];
  state.invalidTokens = ['device-20'];
  state.cleanupFailure = true;
  const r = await notifications.sendToUsers([12, 20], msg);
  assert.deepEqual(state.messages[1].ids, [20]);
  assert.equal(r.sent, 2);
});
test('Cả Firebase và OneSignal thất bại: không ném lỗi, số người thất bại chính xác', async () => {
  setup();
  state.failedTokens = ['device-12'];
  state.backupFailure = true;
  const r = await notifications.sendToUsers([12], msg);
  assert.equal(r.sent, 0);
  assert.equal(r.failed, 1);
  assert.equal(r.fallbackUsed, true);
  assert.ok(r.error);
});
test('OneSignal chưa cấu hình: vẫn dùng Firebase, ghi lỗi cho người còn lại', async () => {
  setup();
  state.oneSignalConfigured = false;
  state.failedTokens = ['device-20'];
  const r = await notifications.sendToUsers([12, 20], msg);
  assert.equal(r.sent, 1);
  assert.equal(r.failed, 1);
  assert.equal(r.fallbackUsed, false);
  assert.equal(state.messages.length, 1);
  assert.match(r.error, /OneSignal.*chưa được cấu hình/);
});
test('Hủy chuyến: Firebase trước, không chuyển OneSignal nếu đã thành công', async () => {
  setup();
  const trip = { id: 4, route: { origin: 'A', destination: 'B' }, departureTime: '2026-12-30T00:00:00Z' };
  const r = await notifications.notifyTripCancelled(trip);
  assert.equal(r.channel, 'FCM');
  assert.equal(state.messages.length, 1);
  assert.equal(state.messages[0].message.data.type, 'TRIP_CANCELLED');
});
test('Luồng cũ yêu cầu OneSignal vẫn tuân chính sách Firebase chính', async () => {
  setup();
  await notifications.sendToUsers([12], msg, { channel: 'ONESIGNAL', fallback: false });
  assert.equal(state.messages[0].channel, 'FCM');
});

test('API admin gửi tự động, app cũ chọn OneSignal cũng không bỏ qua Firebase', async () => {
  setup();
  const app = require('../src/app');
  const { signToken } = require('../src/middleware/auth');
  const server = app.listen(0);
  await new Promise(resolve => server.once('listening', resolve));
  try {
    const url = `http://127.0.0.1:${server.address().port}/api/admin/notifications`;
    const token = signToken({ Id: 23, Role: 'ADMIN', FullName: 'Test', Email: 'demo@example.test' });
    const headers = { 'Content-Type': 'application/json', Authorization: 'Bearer ' + token };
    const first = await fetch(url, { method: 'POST', headers, body: JSON.stringify({
      channel: 'ONESIGNAL', audience: 'ALL_CUSTOMERS', title: 'Demo', body: 'Test notification',
    }) });
    assert.equal(first.status, 201);
    assert.equal((await first.json()).channel, 'FCM');
    assert.deepEqual(state.messages.map(m => m.channel), ['FCM']);
    state.messages = [];
    state.failedTokens = ['device-12'];
    const second = await fetch(url, { method: 'POST', headers, body: JSON.stringify({
      audience: 'ALL_CUSTOMERS', title: 'Demo', body: 'Test fallback',
    }) });
    assert.equal(second.status, 201);
    const result = await second.json();
    assert.equal(result.channel, 'FCM+ONESIGNAL');
    assert.equal(result.sent, 2);
    assert.equal(result.failed, 0);
    assert.deepEqual(state.messages[1].ids, [12]);
  } finally {
    await new Promise(resolve => server.close(resolve));
  }
});
