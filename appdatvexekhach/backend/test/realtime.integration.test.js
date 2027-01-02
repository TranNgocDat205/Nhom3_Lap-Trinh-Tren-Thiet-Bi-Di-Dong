// HTTP SSE thực với DB mock: test ranh giới phân quyền, đồng bộ và hộp thư.
process.env.JWT_SECRET = 'realtime-test-secret-not-a-real-credential';
const test = require('node:test');
const assert = require('node:assert/strict');
const dbPath = require.resolve('../src/db');
const type = () => {};
const users = [
  { Id: 10, Role: 'STAFF', IsActive: true },
  { Id: 11, Role: 'STAFF', IsActive: true },
  { Id: 20, Role: 'CUSTOMER', IsActive: true },
  { Id: 21, Role: 'CUSTOMER', IsActive: true },
  { Id: 30, Role: 'ADMIN', IsActive: true },
  { Id: 40, Role: 'STAFF', IsActive: false },
].map(u => ({ ...u, FullName: 'Demo', Email: 'demo@example.test' }));
let notices = [];
function reset() {
  notices = [
    { StaffUserId: 10, BookingId: 1, ReadAt: null },
    { StaffUserId: 11, BookingId: 1, ReadAt: null },
    { StaffUserId: 11, BookingId: 2, ReadAt: null },
  ].map(r => ({ ...r, CreatedAt: new Date('2027-01-02T05:00:00Z'),
    Code: 'XKDEMO' + r.BookingId, TripId: 4, SeatCount: 2, Origin: 'Đà Lạt', Destination: 'Sài Gòn' }));
}
require.cache[dbPath] = {
  id: dbPath, filename: dbPath, loaded: true, exports: {
    sql: { Int: type, NVarChar: type },
    query: async (statement, params) => {
      if (statement.startsWith('SELECT Id, FullName, Email, Role, IsActive')) {
        return users.filter(u => u.Id === params.id[1]);
      }
      if (statement.includes('SELECT TOP (100) n.BookingId')) {
        assert.match(statement, /WHERE n.StaffUserId = @staffId/);
        const list = notices.filter(n => n.StaffUserId === params.staffId[1]);
        return list.map(n => ({ ...n, UnreadCount: list.filter(x => !x.ReadAt).length }));
      }
      if (statement.startsWith('UPDATE dbo.StaffBookingNotices')) {
        assert.match(statement, /WHERE StaffUserId = @staffId AND ReadAt IS NULL/);
        for (const n of notices) {
          if (n.StaffUserId === params.staffId[1] && !n.ReadAt &&
              (!params.bookingId || n.BookingId === params.bookingId[1])) n.ReadAt = new Date();
        }
        return [];
      }
      throw Error('Unmocked SQL: ' + statement);
    }
  }
};
const app = require('../src/app');
const { signToken } = require('../src/middleware/auth');
const rt = require('../src/services/realtimeService');
let server, base;
const connections = new Set();
test.before(async () => {
  server = app.listen(0, '127.0.0.1');
  await new Promise(r => server.once('listening', r));
  base = 'http://127.0.0.1:' + server.address().port + '/api';
});
test.after(() => {
  for (const controller of connections) controller.abort();
  server.closeAllConnections();
  server.close();
});
function headers(userId) {
  const u = users.find(x => x.Id === userId);
  return u ? { Authorization: 'Bearer ' + signToken(u) } : {};
}
function request(userId, path, method = 'GET') {
  return fetch(base + path, { headers: headers(userId), method, signal: AbortSignal.timeout(3000) });
}
async function open(userId) {
  const controller = new AbortController();
  connections.add(controller);
  const timer = setTimeout(() => controller.abort(), 6000);
  const response = await fetch(base + '/realtime/events', { headers: headers(userId), signal: controller.signal });
  assert.equal(response.status, 200);
  assert.match(response.headers.get('content-type'), /text\/event-stream/);
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let buffer = '';
  const stream = {
    async next() {
      for (;;) {
        const index = buffer.indexOf('\n\n');
        if (index >= 0) {
          const message = buffer.slice(0, index);
          buffer = buffer.slice(index + 2);
          if (message.startsWith('data: ')) return JSON.parse(message.slice(6));
          continue;
        }
        const { value, done } = await reader.read();
        assert.equal(done, false, 'SSE stream unexpectedly closed');
        buffer += decoder.decode(value, { stream: true });
      }
    },
    close() {
      clearTimeout(timer);
      controller.abort();
      connections.delete(controller);
    }
  };
  assert.deepEqual(await stream.next(), { type: 'sync' });
  return stream;
}
test('SSE cần JWT hợp lệ; tài khoản khóa bị chặn', async () => {
  assert.equal((await request(null, '/realtime/events')).status, 401);
  assert.equal((await request(40, '/realtime/events')).status, 403);
});
test('Booking realtime chỉ đến chủ vé, staff, admin; cập nhật ghế công khai không lộ dữ liệu', async () => {
  const streams = await Promise.all([open(10), open(20), open(21), open(30)]);
  const [staff, owner, other, admin] = streams;
  try {
    rt.bookingChanged({ bookingId: 123, tripId: 4, userId: 20 });
    rt.tripChanged(4);
    const booking = { type: 'booking', bookingId: 123, tripId: 4 };
    for (const client of [staff, owner, admin]) {
      assert.deepEqual(await client.next(), booking);
      assert.deepEqual(await client.next(), { type: 'trip', tripId: 4 });
    }
    // Khách khác chỉ nhận thay đổi chỗ; không nhận ID booking của người khác.
    assert.deepEqual(await other.next(), { type: 'trip', tripId: 4 });
    rt.syncAll();
    for (const client of streams) assert.deepEqual(await client.next(), { type: 'sync' });
  } finally { streams.forEach(s => s.close()); }
});
test('Kết nối lại luôn nhận tín hiệu đồng bộ; inbox chỉ phát đúng nhân viên', async () => {
  const first = await open(10);
  first.close();
  const [staff, other] = await Promise.all([open(10), open(11)]);
  try {
    rt.inboxChanged(10);
    rt.syncAll();
    assert.deepEqual(await staff.next(), { type: 'inbox' });
    assert.deepEqual(await staff.next(), { type: 'sync' });
    assert.deepEqual(await other.next(), { type: 'sync' });
  } finally { staff.close(); other.close(); }
});
test('Hộp thư tồn tại khi đăng xuất; đọc riêng từng nhân viên, không đọc chéo', async () => {
  reset();
  assert.equal((await request(null, '/staff/inbox')).status, 401);
  assert.equal((await request(20, '/staff/inbox')).status, 403);
  assert.equal((await request(30, '/staff/inbox')).status, 403);
  assert.equal((await request(40, '/staff/inbox')).status, 403);
  const first = await (await request(10, '/staff/inbox?staffId=11')).json();
  assert.equal(first.unread, 1);
  assert.deepEqual(first.items.map(r => r.bookingId), [1]);
  assert.equal((await request(10, '/staff/inbox/2/read', 'POST')).status, 200);
  assert.equal((await (await request(11, '/staff/inbox')).json()).unread, 2);
  assert.equal((await request(10, '/staff/inbox/1/read', 'POST')).status, 200);
  assert.equal((await request(10, '/staff/inbox/1/read', 'POST')).status, 200);
  assert.equal((await (await request(10, '/staff/inbox')).json()).unread, 0);
  assert.equal((await request(11, '/staff/inbox/read-all', 'POST')).status, 200);
  assert.equal((await (await request(11, '/staff/inbox')).json()).unread, 0);
});
