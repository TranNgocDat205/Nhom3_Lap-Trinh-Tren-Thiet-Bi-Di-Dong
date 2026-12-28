// Kiểm tra phần thông báo đẩy mà không cần Firebase/OneSignal thật
process.env.ONESIGNAL_APP_ID = 'test-app-id';
process.env.ONESIGNAL_REST_API_KEY = 'test-rest-key';
process.env.FIREBASE_SERVICE_ACCOUNT = './khong-ton-tai.json';

const test = require('node:test');
const assert = require('node:assert');
const fcm = require('../src/services/push/fcm');
const onesignal = require('../src/services/push/onesignal');
const notifications = require('../src/services/notificationService');
const config = require('../src/config');

test('FCM chưa có file service account thì coi như chưa cấu hình, không ném lỗi', async () => {
  assert.equal(fcm.isConfigured(), false);
  const r = await fcm.sendToTokens(['abc'], { title: 't', body: 'b' });
  assert.equal(r.sent, 0);
  assert.match(r.error, /chưa được cấu hình/);
});

test('Tin FCM: data được đổi hết sang chuỗi, bỏ giá trị rỗng', () => {
  const m = fcm.buildMessage(['tok'], { title: 'T', body: 'B', data: { bookingId: 12, x: null } });
  assert.deepEqual(m.data, { bookingId: '12' });
  assert.equal(m.notification.title, 'T');
  assert.equal(m.android.priority, 'high');
});

test('Payload OneSignal nhắm theo external_id, có bản tiếng Anh bắt buộc', () => {
  const p = onesignal.buildPayload([5, 7], { title: 'Xin chào', body: 'Nội dung', data: { a: 1 } });
  assert.equal(p.app_id, 'test-app-id');
  assert.equal(p.target_channel, 'push');
  assert.deepEqual(p.include_aliases, { external_id: ['5', '7'] });
  assert.equal(p.contents.en, 'Nội dung');
  assert.equal(p.headings.vi, 'Xin chào');
});

test('Gửi OneSignal: header Key, đếm người nhận không hợp lệ', async () => {
  let captured;
  const fakeFetch = async (url, init) => {
    captured = { url, init };
    return {
      ok: true,
      status: 200,
      json: async () => ({ id: 'notif-1', errors: { invalid_aliases: { external_id: ['7'] } } }),
    };
  };
  const r = await onesignal.sendToUsers([5, 7], { title: 't', body: 'b' }, { fetchImpl: fakeFetch });
  assert.equal(captured.init.headers.Authorization, 'Key test-rest-key');
  assert.equal(captured.url, config.onesignal.apiUrl);
  assert.deepEqual(r, { sent: 1, failed: 1, providerId: 'notif-1', error: '1 người dùng chưa mở app/đăng nhập trên thiết bị nào' });
});

test('Gửi OneSignal: id rỗng nghĩa là không ai nhận được', async () => {
  const fakeFetch = async () => ({ ok: true, status: 200, json: async () => ({ id: '', errors: ['All included players are not subscribed'] }) });
  const r = await onesignal.sendToUsers([1], { title: 't', body: 'b' }, { fetchImpl: fakeFetch });
  assert.equal(r.sent, 0);
  assert.match(r.error, /not subscribed/);
});

test('Chọn kênh: FCM chưa cấu hình thì chuyển sang OneSignal, trừ khi cấm chuyển', () => {
  assert.equal(notifications.pickChannel('FCM'), 'ONESIGNAL');
  assert.equal(notifications.pickChannel('FCM', { fallback: false }), null);
  assert.equal(notifications.pickChannel('ONESIGNAL'), 'ONESIGNAL');
});

test('Nội dung thông báo thanh toán hiển thị giờ Việt Nam', () => {
  const msg = notifications.paymentSuccessMessage({
    id: 9,
    code: 'XK7K2QMA',
    seats: ['A3', 'B3'],
    trip: { origin: 'Hà Nội', destination: 'Hải Phòng' },
    pickup: { name: 'Bến xe Giáp Bát', time: '2026-12-26T00:25:00.000Z' },
  });
  assert.equal(msg.title, 'Thanh toán thành công');
  assert.match(msg.body, /07:25 26\/12\/2026 tại Bến xe Giáp Bát/);
  assert.deepEqual(msg.data, { type: 'PAYMENT_SUCCESS', bookingId: 9, code: 'XK7K2QMA' });
});

test('PUBLIC_BASE_URL gõ nhầm bị phát hiện khi khởi động', () => {
  assert.throws(() => config.parsePublicBaseUrl('PUBLIC_BASE_URL=http://192.168.1.146:3000'), /không hợp lệ/);
  assert.throws(() => config.parsePublicBaseUrl('192.168.1.146:3000'), /không hợp lệ/);
  assert.equal(config.parsePublicBaseUrl('http://192.168.1.146:3000/'), 'http://192.168.1.146:3000');
});
