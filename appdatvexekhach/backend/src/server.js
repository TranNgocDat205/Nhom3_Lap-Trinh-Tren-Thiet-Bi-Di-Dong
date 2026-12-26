const app = require('./app');
const config = require('./config');
const { getPool } = require('./db');
const { expireStaleBookings } = require('./services/bookingService');

async function main() {
  try {
    await getPool();
    console.log(`[DB] Đã kết nối SQL Server ${config.db.server}/${config.db.database}`);
  } catch (err) {
    console.error('[DB] Không kết nối được SQL Server:', err.message);
    console.error('     Kiểm tra DB_* trong file .env và chạy "npm run db:init" trước.');
    process.exit(1);
  }

  if (!config.vnpay.tmnCode || !config.vnpay.hashSecret) {
    console.warn('[VNPAY] Chưa điền VNPAY_TMN_CODE / VNPAY_HASH_SECRET trong .env -> chưa thanh toán được.');
  }

  // Mỗi 30 giây trả lại ghế của các đơn quá hạn thanh toán
  setInterval(() => {
    expireStaleBookings()
      .then((n) => n && console.log(`[JOB] Đã huỷ ${n} đơn quá hạn thanh toán`))
      .catch((err) => console.error('[JOB] expireStaleBookings:', err.message));
  }, 30 * 1000);

  app.listen(config.port, '0.0.0.0', () => {
    console.log(`[API] Đang chạy tại http://localhost:${config.port}`);
    console.log(`[API] Điện thoại/máy ảo gọi tới: ${config.publicBaseUrl}`);
    console.log(`[VNPAY] Return URL: ${config.publicBaseUrl}/api/payments/vnpay/return`);
  });
}

main();
