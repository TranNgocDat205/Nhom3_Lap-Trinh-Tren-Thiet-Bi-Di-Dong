const express = require('express');
const bcrypt = require('bcryptjs');
const { sql, query, isUniqueViolation } = require('../db');
const { signToken, authenticate, ROLES } = require('../middleware/auth');
const v = require('../utils/validate');
const { unauthorized, conflict, notFound, forbidden } = require('../utils/httpError');

const router = express.Router();

function toUserDto(u) {
  return { id: u.Id, fullName: u.FullName, email: u.Email, phone: u.Phone, role: u.Role };
}

// Khách hàng tự đăng ký (luôn là CUSTOMER; ADMIN tạo tài khoản nhân viên)
router.post('/register', async (req, res) => {
  const fullName = v.str(req.body.fullName, 'Họ tên', { min: 2, max: 100 });
  const email = v.email(req.body.email);
  const phone = v.phone(req.body.phone, { optional: true });
  const password = v.str(req.body.password, 'Mật khẩu', { min: 6, max: 100 });

  const hash = await bcrypt.hash(password, 10);
  try {
    const rows = await query(
      `INSERT INTO dbo.Users (FullName, Email, Phone, PasswordHash, Role)
       OUTPUT INSERTED.*
       VALUES (@fullName, @email, @phone, @hash, @role)`,
      {
        fullName: [sql.NVarChar(100), fullName],
        email: [sql.NVarChar(150), email],
        phone: [sql.NVarChar(20), phone],
        hash: [sql.NVarChar(200), hash],
        role: [sql.NVarChar(20), ROLES.CUSTOMER],
      },
    );
    const user = rows[0];
    res.status(201).json({ token: signToken(user), user: toUserDto(user) });
  } catch (err) {
    if (isUniqueViolation(err)) throw conflict('Email đã được sử dụng');
    throw err;
  }
});

router.post('/login', async (req, res) => {
  const email = v.email(req.body.email);
  const password = v.str(req.body.password, 'Mật khẩu', { max: 100 });

  const rows = await query('SELECT * FROM dbo.Users WHERE Email = @email', {
    email: [sql.NVarChar(150), email],
  });
  const user = rows[0];
  if (!user || !(await bcrypt.compare(password, user.PasswordHash))) {
    throw unauthorized('Email hoặc mật khẩu không đúng');
  }
  if (!user.IsActive) throw forbidden('Tài khoản đã bị khóa');
  res.json({ token: signToken(user), user: toUserDto(user) });
});

router.get('/me', authenticate, async (req, res) => {
  const rows = await query('SELECT * FROM dbo.Users WHERE Id = @id', { id: [sql.Int, req.user.id] });
  if (!rows[0]) throw notFound('Tài khoản không tồn tại');
  if (!rows[0].IsActive) throw forbidden('Tài khoản đã bị khóa');
  res.json(toUserDto(rows[0]));
});

module.exports = router;
module.exports.toUserDto = toUserDto;
