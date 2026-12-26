const test = require('node:test');
const assert = require('node:assert');
const vnpay = require('../src/utils/vnpay');

const SECRET = 'TESTSECRETTESTSECRETTESTSECRET12';

function makeUrl(extra = {}) {
  return vnpay.createPaymentUrl({
    tmnCode: 'DEMO1234',
    hashSecret: SECRET,
    vnpUrl: 'https://sandbox.vnpayment.vn/paymentv2/vpcpay.html',
    txnRef: 'BXABCDEF12345678',
    amount: 300000,
    orderInfo: 'Thanh toan ve xe BXABCDEF',
    returnUrl: 'http://10.0.2.2:3000/api/payments/vnpay/return',
    ipAddr: '127.0.0.1',
    createDate: new Date('2026-12-22T01:00:00Z'),
    expireDate: new Date('2026-12-22T01:15:00Z'),
    ...extra,
  });
}

test('URL thanh toán có đủ tham số và số tiền đã nhân 100', () => {
  const q = Object.fromEntries(new URL(makeUrl()).searchParams);
  assert.equal(q.vnp_Amount, '30000000');
  assert.equal(q.vnp_Version, '2.1.0');
  assert.equal(q.vnp_Command, 'pay');
  assert.equal(q.vnp_CreateDate, '20261222080000'); // 01:00 UTC = 08:00 giờ VN
  assert.equal(q.vnp_ExpireDate, '20261222081500');
  assert.ok(/^[0-9a-f]{128}$/.test(q.vnp_SecureHash));
});

test('Chữ ký do server tạo kiểm tra lại được', () => {
  const q = Object.fromEntries(new URL(makeUrl()).searchParams);
  assert.equal(vnpay.verifySignature(q, SECRET), true);
});

test('Sửa số tiền thì chữ ký không còn hợp lệ', () => {
  const q = Object.fromEntries(new URL(makeUrl()).searchParams);
  q.vnp_Amount = '100';
  assert.equal(vnpay.verifySignature(q, SECRET), false);
});

test('Sai Hash Secret thì không hợp lệ', () => {
  const q = Object.fromEntries(new URL(makeUrl()).searchParams);
  assert.equal(vnpay.verifySignature(q, 'WRONGSECRETWRONGSECRETWRONGSECR'), false);
});

test('Thiếu chữ ký thì không hợp lệ', () => {
  const q = Object.fromEntries(new URL(makeUrl()).searchParams);
  delete q.vnp_SecureHash;
  assert.equal(vnpay.verifySignature(q, SECRET), false);
});

test('Nội dung thanh toán được bỏ dấu tiếng Việt', () => {
  assert.equal(vnpay.toAsciiOrderInfo('Thanh toán vé xe Hà Nội - Đà Lạt #3'), 'Thanh toan ve xe Ha Noi Da Lat 3');
});
