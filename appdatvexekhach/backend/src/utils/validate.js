const { badRequest } = require('./httpError');

function str(value, name, { min = 1, max = 200, optional = false } = {}) {
  if (value === undefined || value === null || value === '') {
    if (optional) return null;
    throw badRequest(`Thiếu ${name}`);
  }
  const s = String(value).trim();
  if (s.length < min) throw badRequest(`${name} phải có ít nhất ${min} ký tự`);
  if (s.length > max) throw badRequest(`${name} tối đa ${max} ký tự`);
  return s;
}

function int(value, name, { min = -Infinity, max = Infinity, optional = false } = {}) {
  if (value === undefined || value === null || value === '') {
    if (optional) return null;
    throw badRequest(`Thiếu ${name}`);
  }
  const n = Number(value);
  if (!Number.isInteger(n)) throw badRequest(`${name} phải là số nguyên`);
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

function date(value, name) {
  const d = new Date(value);
  if (!value || Number.isNaN(d.getTime())) throw badRequest(`${name} không hợp lệ`);
  return d;
}

module.exports = { str, int, email, phone, date };
