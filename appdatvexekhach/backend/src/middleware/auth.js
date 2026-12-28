const jwt = require('jsonwebtoken');
const config = require('../config');
const { sql, query } = require('../db');
const { unauthorized, forbidden, HttpError } = require('../utils/httpError');

const ROLES = Object.freeze({ ADMIN: 'ADMIN', STAFF: 'STAFF', CUSTOMER: 'CUSTOMER' });

function signToken(user) {
  return jwt.sign(
    { sub: user.Id, role: user.Role, name: user.FullName, email: user.Email },
    config.jwt.secret,
    { expiresIn: config.jwt.expiresIn, algorithm: 'HS256' },
  );
}

/**
 * Bắt buộc đăng nhập: đọc header "Authorization: Bearer <token>".
 * Vai trò được đọc lại từ CSDL ở mỗi request, nên khi admin đổi quyền hoặc khoá
 * tài khoản thì có hiệu lực ngay, không phải chờ token hết hạn.
 */
async function authenticate(req, _res, next) {
  const header = req.headers.authorization || '';
  const [scheme, token] = header.split(' ');
  if (scheme !== 'Bearer' || !token) return next(unauthorized());
  let payload;
  try {
    payload = jwt.verify(token, config.jwt.secret, { algorithms: ['HS256'] });
    if (!Number.isInteger(payload.sub) || payload.sub < 1 || payload.sub > 2147483647) throw new Error('Invalid subject');
  } catch (_) {
    return next(unauthorized('Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại'));
  }
  const rows = await query('SELECT Id, FullName, Email, Role, IsActive FROM dbo.Users WHERE Id = @id', {
    id: [sql.Int, Number(payload.sub)],
  });
  const user = rows[0];
  if (!user) return next(unauthorized('Tài khoản không tồn tại'));
  if (!user.IsActive) return next(new HttpError(403, 'Tài khoản đã bị khóa', 'ACCOUNT_LOCKED'));
  req.user = { id: user.Id, role: user.Role, name: user.FullName, email: user.Email };
  return next();
}

/** Phân quyền: chỉ cho phép các vai trò được liệt kê. */
function authorize(...roles) {
  return (req, _res, next) => {
    if (!req.user) return next(unauthorized());
    if (!roles.includes(req.user.role)) return next(forbidden());
    return next();
  };
}

module.exports = { ROLES, signToken, authenticate, authorize };
