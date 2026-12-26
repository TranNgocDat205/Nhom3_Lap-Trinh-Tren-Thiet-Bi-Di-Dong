/**
 * Tiện ích VNPAY 2.1.0 chạy trên SERVER: tạo URL thanh toán có chữ ký và
 * kiểm tra chữ ký dữ liệu VNPAY trả về (Return URL / IPN).
 * Hash Secret chỉ nằm ở backend, app Flutter không bao giờ biết.
 */
const crypto = require('crypto');

const VERSION = '2.1.0';

/** Định dạng yyyyMMddHHmmss theo giờ Việt Nam (GMT+7), không phụ thuộc múi giờ máy chủ. */
function formatVnpDate(date) {
  const d = new Date(date.getTime() + 7 * 60 * 60 * 1000);
  const p = (n) => String(n).padStart(2, '0');
  return (
    d.getUTCFullYear() +
    p(d.getUTCMonth() + 1) +
    p(d.getUTCDate()) +
    p(d.getUTCHours()) +
    p(d.getUTCMinutes()) +
    p(d.getUTCSeconds())
  );
}

/** Sắp xếp tham số theo tên (A-Z) rồi ghép key=value&... (giá trị encode, khoảng trắng là "+"). */
function buildQuery(params) {
  return Object.keys(params)
    .filter((k) => params[k] !== undefined && params[k] !== null && params[k] !== '')
    .sort()
    .map((k) => `${encodeURIComponent(k)}=${encodeURIComponent(String(params[k])).replace(/%20/g, '+')}`)
    .join('&');
}

function hmacSha512(secret, data) {
  return crypto.createHmac('sha512', secret).update(Buffer.from(data, 'utf-8')).digest('hex');
}

/**
 * Tạo URL thanh toán.
 * @param {object} o
 * @param {string} o.tmnCode
 * @param {string} o.hashSecret
 * @param {string} o.vnpUrl
 * @param {string} o.txnRef      mã giao dịch phía merchant (duy nhất)
 * @param {number} o.amount      số tiền VND (chưa nhân 100)
 * @param {string} o.orderInfo   nội dung, tiếng Việt không dấu
 * @param {string} o.returnUrl
 * @param {string} o.ipAddr
 * @param {Date}   o.createDate
 * @param {Date}   o.expireDate
 * @param {string} [o.bankCode]  VNBANK | INTCARD | VNPAYQR (bỏ trống để khách tự chọn)
 */
function createPaymentUrl(o) {
  const params = {
    vnp_Version: VERSION,
    vnp_Command: 'pay',
    vnp_TmnCode: o.tmnCode,
    vnp_Locale: 'vn',
    vnp_CurrCode: 'VND',
    vnp_TxnRef: o.txnRef,
    vnp_OrderInfo: o.orderInfo,
    vnp_OrderType: 'other',
    vnp_Amount: Math.round(Number(o.amount) * 100),
    vnp_ReturnUrl: o.returnUrl,
    vnp_IpAddr: o.ipAddr || '127.0.0.1',
    vnp_CreateDate: formatVnpDate(o.createDate),
    vnp_ExpireDate: formatVnpDate(o.expireDate),
    vnp_BankCode: o.bankCode,
  };
  const signData = buildQuery(params);
  const secureHash = hmacSha512(o.hashSecret, signData);
  return `${o.vnpUrl}?${signData}&vnp_SecureHash=${secureHash}`;
}

/**
 * Kiểm tra chữ ký của tham số VNPAY gửi về.
 * @param {Record<string,string>} query  req.query của Return URL / IPN
 * @returns {boolean}
 */
function verifySignature(query, hashSecret) {
  const received = String(query.vnp_SecureHash || '').toLowerCase();
  if (!received) return false;
  const params = {};
  for (const [k, v] of Object.entries(query)) {
    if (k.startsWith('vnp_') && k !== 'vnp_SecureHash' && k !== 'vnp_SecureHashType') {
      params[k] = Array.isArray(v) ? v[0] : v;
    }
  }
  const expected = hmacSha512(hashSecret, buildQuery(params));
  const a = Buffer.from(expected, 'utf-8');
  const b = Buffer.from(received, 'utf-8');
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

/** Bỏ dấu tiếng Việt và ký tự đặc biệt (VNPAY yêu cầu vnp_OrderInfo không dấu). */
function toAsciiOrderInfo(text) {
  return String(text)
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .replace(/[^A-Za-z0-9 ]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 255);
}

/** Ý nghĩa vnp_ResponseCode thường gặp (Return URL / IPN). */
const RESPONSE_CODES = {
  '00': 'Giao dịch thành công',
  '07': 'Trừ tiền thành công, giao dịch bị nghi ngờ (gian lận, bất thường)',
  '09': 'Thẻ/Tài khoản chưa đăng ký Internet Banking',
  '10': 'Xác thực thông tin thẻ/tài khoản không đúng quá 3 lần',
  '11': 'Hết hạn chờ thanh toán',
  '12': 'Thẻ/Tài khoản bị khóa',
  '13': 'Nhập sai mật khẩu xác thực giao dịch (OTP)',
  '24': 'Khách hàng hủy giao dịch',
  '51': 'Tài khoản không đủ số dư',
  '65': 'Tài khoản vượt quá hạn mức giao dịch trong ngày',
  '75': 'Ngân hàng thanh toán đang bảo trì',
  '79': 'Nhập sai mật khẩu thanh toán quá số lần quy định',
  '99': 'Lỗi khác',
};

function describeResponseCode(code) {
  return RESPONSE_CODES[code] || `Mã lỗi ${code}`;
}

module.exports = {
  formatVnpDate,
  buildQuery,
  hmacSha512,
  createPaymentUrl,
  verifySignature,
  toAsciiOrderInfo,
  describeResponseCode,
};
