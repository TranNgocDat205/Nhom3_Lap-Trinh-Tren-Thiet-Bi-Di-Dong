require('dotenv').config({ quiet: true });

function required(name) {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Thiếu biến môi trường ${name} trong file .env`);
  }
  return value;
}

/**
 * PUBLIC_BASE_URL là địa chỉ điện thoại mở được tới backend, dùng làm vnp_ReturnUrl.
 * Kiểm tra ngay khi khởi động để bắt lỗi gõ nhầm (ví dụ "PUBLIC_BASE_URL=PUBLIC_BASE_URL=http://...")
 * thay vì để VNPAY trả về một địa chỉ hỏng.
 */
function parsePublicBaseUrl(raw) {
  const value = String(raw || 'http://10.0.2.2:3000').trim().replace(/\/+$/, '');
  let url;
  try {
    url = new URL(value);
  } catch (_) {
    url = null;
  }
  if (!url || !/^https?:$/.test(url.protocol) || url.username || url.password || url.search || url.hash || url.pathname !== '/' || value.includes('=')) {
    throw new Error(
      `PUBLIC_BASE_URL không hợp lệ: "${value}". Ví dụ đúng: PUBLIC_BASE_URL=http://10.0.2.2:3000 ` +
        '(máy ảo) hoặc PUBLIC_BASE_URL=http://192.168.1.146:3000 (điện thoại thật).',
    );
  }
  if (['localhost', '127.0.0.1'].includes(url.hostname)) {
    console.warn('[CONFIG] PUBLIC_BASE_URL đang là localhost: điện thoại/máy ảo sẽ không mở được trang kết quả VNPAY.');
  }
  return value;
}

const config = {
  port: Number(process.env.PORT || 3000),
  publicBaseUrl: parsePublicBaseUrl(process.env.PUBLIC_BASE_URL),
  appDeeplink: process.env.APP_DEEPLINK || 'xekhach://payment-result',
  jwt: {
    secret: process.env.JWT_SECRET || '',
    expiresIn: process.env.JWT_EXPIRES_IN || '7d',
  },
  db: {
    server: process.env.DB_SERVER || 'localhost',
    port: Number(process.env.DB_PORT || 1433),
    instanceName: process.env.DB_INSTANCE || undefined,
    database: process.env.DB_NAME || 'XeKhachDB',
    user: process.env.DB_USER || 'sa',
    password: process.env.DB_PASSWORD || '',
    encrypt: process.env.DB_ENCRYPT === 'true',
    trustServerCertificate: process.env.DB_TRUST_SERVER_CERT !== 'false',
  },
  vnpay: {
    tmnCode: process.env.VNPAY_TMN_CODE || '',
    hashSecret: process.env.VNPAY_HASH_SECRET || '',
    url: process.env.VNPAY_URL || 'https://sandbox.vnpayment.vn/paymentv2/vpcpay.html',
  },
  // Thông báo đẩy: thiếu cấu hình thì backend vẫn chạy, chỉ bỏ qua việc gửi
  firebase: {
    // Đường dẫn file khoá service account (tải ở Firebase Console), tính từ thư mục backend
    serviceAccountPath: process.env.FIREBASE_SERVICE_ACCOUNT || '',
  },
  onesignal: {
    appId: process.env.ONESIGNAL_APP_ID || '',
    restApiKey: process.env.ONESIGNAL_REST_API_KEY || '',
    apiUrl: process.env.ONESIGNAL_API_URL || 'https://api.onesignal.com/notifications?c=push',
  },
  bookingHoldMinutes: Number(process.env.BOOKING_HOLD_MINUTES || 15),
  required,
  parsePublicBaseUrl,
};

module.exports = config;
