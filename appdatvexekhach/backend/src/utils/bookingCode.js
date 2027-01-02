const crypto = require('crypto');
const { badRequest } = require('./httpError');

// Bỏ các ký tự dễ nhầm (0/O, 1/I) để nhân viên đọc mã vé dễ hơn
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/** Mã vé dạng XK + 6 ký tự, ví dụ XK7K2QMA */
function generateBookingCode() {
  const bytes = crypto.randomBytes(6);
  let code = 'XK';
  for (const b of bytes) code += ALPHABET[b % ALPHABET.length];
  return code;
}

/** Mã in trên vé là nội dung QR; cho phép dán mã có khoảng trắng, tiền tố Mã vé. */
function normalizeBookingCode(value) {
  if (typeof value !== 'string' || value.length > 100) throw badRequest('Mã vé không hợp lệ');
  const code = value.trim().replace(/^(?:mã vé|ma ve|mã đặt vé|booking code|code)\s*[:：]\s*/iu, '')
    .replace(/[\s\u200B-\u200D\uFEFF-]/gu, '').toUpperCase();
  if (!/^[A-Z0-9]{4,20}$/.test(code)) {
    throw badRequest('Nhập mã vé trên vé điện tử, ví dụ XK7K2QMA (không dùng mã giao dịch VNPay)');
  }
  return code;
}

module.exports = { generateBookingCode, normalizeBookingCode };
