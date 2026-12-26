const crypto = require('crypto');

// Bỏ các ký tự dễ nhầm (0/O, 1/I) để nhân viên đọc mã vé dễ hơn
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/** Mã vé dạng XK + 6 ký tự, ví dụ XK7K2QMA */
function generateBookingCode() {
  const bytes = crypto.randomBytes(6);
  let code = 'XK';
  for (const b of bytes) code += ALPHABET[b % ALPHABET.length];
  return code;
}

module.exports = { generateBookingCode };
