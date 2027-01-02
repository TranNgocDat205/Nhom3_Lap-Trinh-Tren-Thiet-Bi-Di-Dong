// Kiểm tra các đường đi không cần CSDL: phân quyền và chống giả mạo kết quả VNPAY
process.env.VNPAY_TMN_CODE = 'DEMO1234';
process.env.VNPAY_HASH_SECRET = 'TESTSECRETTESTSECRETTESTSECRET12';
process.env.JWT_SECRET = 'test-jwt-secret';

const test = require('node:test');
const assert = require('node:assert');
const app = require('../src/app');

let server;
let base;

test.before(async () => {
  server = app.listen(0);
  await new Promise((r) => server.once('listening', r));
  base = `http://127.0.0.1:${server.address().port}`;
});
test.after(() => server.close());

test('Chưa đăng nhập thì không xem được vé', async () => {
  const res = await fetch(`${base}/api/bookings/my`);
  assert.equal(res.status, 401);
});

test('Chưa đăng nhập thì không vào được trang admin', async () => {
  const res = await fetch(`${base}/api/admin/stats`);
  assert.equal(res.status, 401);
});

test('Token giả bị từ chối', async () => {
  const res = await fetch(`${base}/api/staff/trips`, { headers: { Authorization: 'Bearer abc.def.ghi' } });
  assert.equal(res.status, 401);
});

test('IPN với chữ ký sai trả RspCode 97', async () => {
  const res = await fetch(`${base}/api/payments/vnpay/ipn?vnp_TxnRef=X&vnp_Amount=100&vnp_ResponseCode=00&vnp_SecureHash=deadbeef`);
  assert.deepEqual(await res.json(), { RspCode: '97', Message: 'Invalid signature' });
});

test('Return URL giả mạo hiển thị trang thất bại', async () => {
  const res = await fetch(`${base}/api/payments/vnpay/return?vnp_TxnRef=X&vnp_ResponseCode=00&vnp_SecureHash=deadbeef`);
  const html = await res.text();
  assert.equal(res.status, 200);
  assert.match(html, /Chữ ký không hợp lệ/);
  assert.match(html, /xekhach:\/\/payment-result\?status=failed/);
});

test('API không tồn tại trả 404', async () => {
  const res = await fetch(`${base}/api/khong-co`);
  assert.equal(res.status, 404);
});

test('Chưa đăng nhập thì không thể đăng ký hoặc xoá FCM token', async () => {
  for (const method of ['POST', 'DELETE']) {
    const res = await fetch(`${base}/api/devices`, {
      method, headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ token: 'fake-device-token-not-a-real-token' })
    });
    assert.equal(res.status, 401);
  }
});
test('Chưa đăng nhập thì không thể xem cấu hình push hoặc gửi thông báo', async () => {
  assert.equal((await fetch(`${base}/api/devices/push-config`)).status, 401);
  assert.equal((await fetch(`${base}/api/admin/notifications`)).status, 401);
  assert.equal((await fetch(`${base}/api/admin/notifications`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}'
  })).status, 401);
});
