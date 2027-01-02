// Đọc .env trước: cấu hình sai (ví dụ PUBLIC_BASE_URL gõ nhầm) thì báo rõ rồi dừng
let config;
try {
  config = require('./config');
} catch (err) {
  console.error(`[CONFIG] ${err.message}`);
  process.exit(1);
}
const app = require('./app');
const { channelStatus } = require('./services/notificationService');
const { getPool, query } = require('./db');
const { expireStaleBookings } = require('./services/bookingService');

async function main() {
  if (!config.jwt.secret || ['dev-secret-change-me', 'doi-chuoi-nay-thanh-chuoi-ngau-nhien-dai'].includes(config.jwt.secret) || config.jwt.secret.length < 32) {
    console.error('[CONFIG] JWT_SECRET phải là chuỗi ngẫu nhiên riêng, tối thiểu 32 ký tự.');
    process.exit(1);
  }
  if (!Number.isInteger(config.bookingHoldMinutes) || config.bookingHoldMinutes < 1 || config.bookingHoldMinutes > 60) {
    console.error('[CONFIG] BOOKING_HOLD_MINUTES phải là số nguyên từ 1 đến 60.');
    process.exit(1);
  }
  try {
    await getPool();
    const [schema] = await query("SELECT OBJECT_ID(N'dbo.StaffBookingNotices', N'U') AS Id");
    if (!schema?.Id) throw new Error('Thiếu bảng realtime. Chạy npm.cmd run db:init để cập nhật CSDL.');
    console.log(`[DB] Đã kết nối SQL Server ${config.db.server}/${config.db.database}`);
  } catch (err) {
    console.error('[DB] Không kết nối được SQL Server:', err.message);
    console.error('     Kiểm tra DB_* trong file .env và chạy "npm run db:init" trước.');
    process.exit(1);
  }

  if (!config.vnpay.tmnCode || !config.vnpay.hashSecret) {
    console.warn('[VNPAY] Chưa điền VNPAY_TMN_CODE / VNPAY_HASH_SECRET trong .env -> chưa thanh toán được.');
  }

  const push = channelStatus();
  console.log(
    `[PUSH] Firebase FCM (chính): ${push.fcm.configured ? 'đã cấu hình' : 'chưa cấu hình (FIREBASE_SERVICE_ACCOUNT)'}` +
      ` · OneSignal (dự phòng): ${push.onesignal.configured ? 'đã cấu hình' : 'chưa cấu hình (ONESIGNAL_APP_ID / ONESIGNAL_REST_API_KEY)'}`,
  );

  // Mỗi 30 giây trả lại ghế của các đơn quá hạn thanh toán
  setInterval(() => {
    expireStaleBookings()
      .then((n) => n && console.log(`[JOB] Đã huỷ ${n} đơn quá hạn thanh toán`))
      .catch((err) => console.error('[JOB] expireStaleBookings:', err.message));
  }, 30 * 1000);

  app.listen(config.port, '0.0.0.0', () => {
    console.log('[REALTIME] SSE đã sẵn sàng tại /api/realtime/events');
    console.log(`[API] Đang chạy tại http://localhost:${config.port}`);
    console.log(`[API] Điện thoại/máy ảo gọi tới: ${config.publicBaseUrl}`);
    console.log(`[VNPAY] Return URL: ${config.publicBaseUrl}/api/payments/vnpay/return`);
  });
}

main();
