const { badRequest } = require('./httpError');

function str(value, name, { min = 1, max = 200, optional = false } = {}) {
  if (value === undefined || value === null || value === '') {
    if (optional) return null;
    throw badRequest(`Thiếu ${name}`);
  }
  if (typeof value !== 'string') throw badRequest(`${name} phải là chuỗi`);
  const s = value.trim();
  if (s.length < min) throw badRequest(`${name} phải có ít nhất ${min} ký tự`);
  if (s.length > max) throw badRequest(`${name} tối đa ${max} ký tự`);
  return s;
}

function int(value, name, { min = -Infinity, max = Infinity, optional = false } = {}) {
  if (value === undefined || value === null || value === '') {
    if (optional) return null;
    throw badRequest(`Thiếu ${name}`);
  }
  if (typeof value !== 'number' && (typeof value !== 'string' || !/^-?\d+$/.test(value.trim()))) {
    throw badRequest(`${name} phải là số nguyên`);
  }
  const n = Number(value);
  if (!Number.isSafeInteger(n) || n < -2147483648 || n > 2147483647) throw badRequest(`${name} phải là số nguyên`);
  if (n < min || n > max) throw badRequest(`${name} phải nằm trong khoảng ${min} - ${max}`);
  return n;
}

function email(value) {
  const s = str(value, 'Email', { max: 150 }).toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s)) throw badRequest('Email không hợp lệ');
  return s;
}

function phone(value, { optional = false } = {}) {
  const s = str(value, 'Số điện thoại', { min: 9, max: 15, optional });
  if (s === null) return null;
  if (!/^\+?\d{9,14}$/.test(s)) throw badRequest('Số điện thoại không hợp lệ');
  return s;
}

function bool(value, name, { optional = false } = {}) {
  if (value === undefined && optional) return null;
  if (typeof value !== 'boolean') throw badRequest(`${name} phải là true hoặc false`);
  return value;
}

function password(value, { min = 1 } = {}) {
  // bcrypt chỉ phân biệt 72 byte đầu; không tự ý trim mật khẩu.
  if (typeof value !== 'string' || value.length < min || Buffer.byteLength(value, 'utf8') > 72) {
    throw badRequest(`Mật khẩu phải có ít nhất ${min} ký tự và tối đa 72 byte`);
  }
  return value;
}

function date(value, name) {
  if (typeof value !== 'string') throw badRequest(`${name} không hợp lệ`);
  const d = new Date(value);
  if (!value || Number.isNaN(d.getTime())) throw badRequest(`${name} không hợp lệ`);
  return d;
}

module.exports = { str, int, bool, password, email, phone, date };
