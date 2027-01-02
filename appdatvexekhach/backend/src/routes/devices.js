const express = require('express');
const { sql, query } = require('../db');
const { authenticate } = require('../middleware/auth');
const v = require('../utils/validate');
const config = require('../config');

const router = express.Router();
router.use(authenticate);

// App ID là mã công khai; REST API Key luôn nằm ở backend.
router.get('/push-config', (_req, res) => {
  res.json({ oneSignalAppId: config.onesignal.appId || null });
});

/**
 * App gửi token FCM sau khi đăng nhập (và mỗi khi Firebase cấp token mới).
 * POST /api/devices { token, platform }
 * Một token chỉ thuộc về một tài khoản: đăng nhập tài khoản khác trên cùng máy thì token chuyển sang tài khoản đó.
 */
router.post('/', async (req, res) => {
  const token = v.str(req.body.token, 'Token thiết bị', { min: 20, max: 300 });
  const platform = ['android', 'ios'].includes(req.body.platform) ? req.body.platform : 'android';
  await query(
    `MERGE dbo.DeviceTokens WITH (HOLDLOCK) AS t
     USING (SELECT @token AS Token) AS s ON t.Token = s.Token
     WHEN MATCHED THEN UPDATE SET UserId = @userId, Platform = @platform, UpdatedAt = SYSUTCDATETIME()
     WHEN NOT MATCHED THEN INSERT (UserId, Token, Platform) VALUES (@userId, @token, @platform);`,
    {
      token: [sql.NVarChar(300), token],
      userId: [sql.Int, req.user.id],
      platform: [sql.NVarChar(20), platform],
    },
  );
  res.json({ ok: true });
});

/** Đăng xuất: gỡ token khỏi tài khoản để máy này không nhận thông báo của tài khoản cũ. */
router.delete('/', async (req, res) => {
  const token = v.str(req.body.token, 'Token thiết bị', { min: 20, max: 300 });
  await query('DELETE FROM dbo.DeviceTokens WHERE Token = @token AND UserId = @userId', {
    token: [sql.NVarChar(300), token],
    userId: [sql.Int, req.user.id],
  });
  res.json({ ok: true });
});

module.exports = router;
