const express = require('express');
const { sql, query } = require('../db');
const config = require('../config');
const vnpay = require('../utils/vnpay');
const { authenticate, authorize, ROLES } = require('../middleware/auth');
const { getBookingById, expireStaleBookings } = require('../services/bookingService');
const { applyVnpayResult } = require('../services/paymentService');
const v = require('../utils/validate');
const { badRequest, notFound, forbidden, HttpError } = require('../utils/httpError');

const router = express.Router();

function clientIp(req) {
  const ip = req.ip || req.socket.remoteAddress || '127.0.0.1';
  return ip.replace(/^::ffff:/, '').replace(/^::1$/, '127.0.0.1');
}

/**
 * B1. App gửi bookingId -> server tạo URL thanh toán VNPAY (ký bằng Hash Secret ở server).
 * POST /api/payments/vnpay/create  { bookingId, bankCode? }
 */
router.post('/vnpay/create', authenticate, authorize(ROLES.CUSTOMER), async (req, res) => {
  if (!config.vnpay.tmnCode || !config.vnpay.hashSecret) {
    throw new HttpError(500, 'Server chưa cấu hình VNPAY_TMN_CODE / VNPAY_HASH_SECRET trong .env', 'VNPAY_NOT_CONFIGURED');
  }
  const bookingId = v.int(req.body.bookingId, 'Mã đơn', { min: 1 });
  const bankCode = ['VNBANK', 'INTCARD', 'VNPAYQR'].includes(req.body.bankCode) ? req.body.bankCode : undefined;

  await expireStaleBookings();
  const booking = await getBookingById(bookingId);
  if (!booking) throw notFound('Không tìm thấy đơn đặt vé');
  if (booking.userId !== req.user.id) throw forbidden();
  if (booking.status !== 'PENDING') {
    throw badRequest(booking.status === 'PAID' ? 'Đơn này đã được thanh toán' : 'Đơn đã hết hạn hoặc đã bị huỷ, vui lòng đặt lại');
  }
  if (booking.trip.status !== 'SCHEDULED') throw badRequest('Chuyến xe không còn nhận thanh toán');
  const expiresAt = new Date(booking.expiresAt);
  if (expiresAt.getTime() - Date.now() < 60 * 1000) {
    throw badRequest('Đơn sắp hết hạn giữ ghế, vui lòng đặt lại');
  }

  // Mã giao dịch duy nhất cho mỗi lần thanh toán (một đơn có thể thanh toán lại nhiều lần)
  const txnRef = `${booking.code}${String(Date.now()).slice(-8)}`;
  await query(
    `INSERT INTO dbo.Payments (BookingId, TxnRef, Amount, Status) VALUES (@bookingId, @txnRef, @amount, N'PENDING')`,
    {
      bookingId: [sql.Int, booking.id],
      txnRef: [sql.NVarChar(50), txnRef],
      amount: [sql.Decimal(12, 0), booking.totalAmount],
    },
  );

  const paymentUrl = vnpay.createPaymentUrl({
    tmnCode: config.vnpay.tmnCode,
    hashSecret: config.vnpay.hashSecret,
    vnpUrl: config.vnpay.url,
    txnRef,
    amount: booking.totalAmount,
    orderInfo: vnpay.toAsciiOrderInfo(`Thanh toan ve xe ${booking.code}`),
    returnUrl: `${config.publicBaseUrl}/api/payments/vnpay/return`,
    ipAddr: clientIp(req),
    createDate: new Date(),
    expireDate: expiresAt, // link VNPAY hết hạn cùng lúc với thời gian giữ ghế
    bankCode,
  });

  res.json({ paymentUrl, txnRef, expiresAt });
});

/**
 * B2a. VNPAY chuyển trình duyệt của khách về đây sau khi thanh toán.
 * Server kiểm tra chữ ký, cập nhật đơn, rồi hiển thị trang kết quả có nút quay về app.
 */
router.get('/vnpay/return', async (req, res) => {
  let result;
  try {
    result = await applyVnpayResult(req.query, 'RETURN');
  } catch (err) {
    console.error('[VNPAY RETURN]', err);
    result = { rspCode: '99', success: false, bookingId: null };
  }

  const booking = result.bookingId ? await getBookingById(result.bookingId).catch(() => null) : null;
  const paid = booking && booking.status === 'PAID';
  let status = paid ? 'success' : 'failed';
  let title = paid ? 'Thanh toán thành công' : 'Thanh toán không thành công';
  let detail = paid
    ? `Mã vé: ${booking.code}`
    : vnpay.describeResponseCode(String(req.query.vnp_ResponseCode || '99'));
  if (result.rspCode === '97') detail = 'Chữ ký không hợp lệ, dữ liệu có thể đã bị sửa';
  if (result.needsRefund) {
    status = 'refund';
    title = 'Thanh toán cần đối soát';
    detail = 'Giao dịch cần được đối soát (chuyến/ghế không còn khả dụng hoặc thanh toán trùng). Vui lòng liên hệ nhà xe để được hoàn tiền.';
  }

  const params = new URLSearchParams({
    status,
    bookingId: booking ? String(booking.id) : '',
    code: String(req.query.vnp_ResponseCode || ''),
  });
  const deeplink = `${config.appDeeplink}?${params.toString()}`;
  res.type('html').send(renderReturnPage({ title, detail, deeplink, success: status === 'success' }));
});

/**
 * B2b. IPN: VNPAY gọi server-to-server để báo kết quả (nguồn tin cậy nhất).
 * Phải là URL public, cấu hình trên trang quản trị merchant sandbox.
 */
router.get('/vnpay/ipn', async (req, res) => {
  try {
    const result = await applyVnpayResult(req.query, 'IPN');
    res.json({ RspCode: result.rspCode, Message: result.message });
  } catch (err) {
    console.error('[VNPAY IPN]', err);
    res.json({ RspCode: '99', Message: 'Unknown error' });
  }
});

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

function renderReturnPage({ title, detail, deeplink, success }) {
  const color = success ? '#16a34a' : '#dc2626';
  const icon = success ? '&#10004;' : '&#10008;';
  const link = escapeHtml(deeplink);
  return `<!DOCTYPE html>
<html lang="vi"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)}</title>
<style>
  body{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#f3f4f6;margin:0;
       display:flex;min-height:100vh;align-items:center;justify-content:center}
  .card{background:#fff;border-radius:16px;padding:32px 24px;max-width:360px;width:90%;text-align:center;
        box-shadow:0 4px 20px rgba(0,0,0,.08)}
  .icon{width:72px;height:72px;border-radius:50%;margin:0 auto 16px;display:flex;align-items:center;
        justify-content:center;font-size:36px;color:#fff;background:${color}}
  h1{font-size:20px;margin:0 0 8px;color:${color}} p{color:#4b5563;margin:0 0 24px}
  a.btn{display:block;background:#005baa;color:#fff;text-decoration:none;padding:14px;border-radius:10px;font-weight:600}
</style></head>
<body><div class="card">
  <div class="icon">${icon}</div>
  <h1>${escapeHtml(title)}</h1>
  <p>${escapeHtml(detail)}</p>
  <a class="btn" href="${link}">Quay lại ứng dụng</a>
</div>
<script>setTimeout(function(){ window.location.href = ${JSON.stringify(deeplink)}; }, 800);</script>
</body></html>`;
}

module.exports = router;
