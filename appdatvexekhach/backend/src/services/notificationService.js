/**
 * Gửi thông báo đẩy cho khách bằng 2 kênh:
 *  - FCM (firebase_messaging trong app): backend tự gửi tới token của từng máy
 *    -> dùng cho thông báo giao dịch, ví dụ "Thanh toán thành công".
 *  - OneSignal (onesignal_flutter trong app): gửi qua REST API của OneSignal theo external_id
 *    -> dùng cho thông báo vận hành / chiến dịch, ví dụ "Chuyến xe bị huỷ", thông báo của admin.
 * Kênh ưu tiên chưa cấu hình thì tự chuyển sang kênh còn lại.
 * Mọi lỗi gửi chỉ ghi log, KHÔNG làm hỏng luồng đặt vé / thanh toán.
 */
const { sql, query } = require('../db');
const fcm = require('./push/fcm');
const onesignal = require('./push/onesignal');
const { getBookingById } = require('./bookingService');

const CHANNELS = Object.freeze({ FCM: 'FCM', ONESIGNAL: 'ONESIGNAL' });
const providers = { [CHANNELS.FCM]: fcm, [CHANNELS.ONESIGNAL]: onesignal };

function channelStatus() {
  return { fcm: fcm.status(), onesignal: onesignal.status() };
}

/** Chọn kênh: ưu tiên kênh được yêu cầu, nếu chưa cấu hình thì dùng kênh còn lại (khi cho phép). */
function pickChannel(preferred, { fallback = true } = {}) {
  if (providers[preferred].isConfigured()) return preferred;
  if (!fallback) return null;
  const other = preferred === CHANNELS.FCM ? CHANNELS.ONESIGNAL : CHANNELS.FCM;
  return providers[other].isConfigured() ? other : null;
}

/** Giờ Việt Nam dạng "07:00 25/12/2026" (backend lưu UTC). */
function formatVnTime(date) {
  const d = new Date(new Date(date).getTime() + 7 * 3600 * 1000);
  const p = (n) => String(n).padStart(2, '0');
  return `${p(d.getUTCHours())}:${p(d.getUTCMinutes())} ${p(d.getUTCDate())}/${p(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;
}

/** Nội dung thông báo thanh toán thành công (tách riêng để kiểm thử). */
function paymentSuccessMessage(booking) {
  const seats = booking.seats.join(', ');
  return {
    title: 'Thanh toán thành công',
    body:
      `Vé ${booking.code}: ${booking.trip.origin} → ${booking.trip.destination}, ` +
      `đón lúc ${formatVnTime(booking.pickup.time)} tại ${booking.pickup.name}. Chỗ: ${seats}.`,
    data: { type: 'PAYMENT_SUCCESS', bookingId: booking.id, code: booking.code },
  };
}

function tripCancelledMessage(trip) {
  return {
    title: 'Chuyến xe đã bị huỷ',
    body:
      `Chuyến ${trip.route.origin} → ${trip.route.destination} lúc ${formatVnTime(trip.departureTime)} ` +
      'đã bị huỷ. Nhà xe sẽ liên hệ để hoàn tiền hoặc đổi chuyến.',
    data: { type: 'TRIP_CANCELLED', tripId: trip.id },
  };
}

async function getTokens(userIds) {
  if (!userIds.length) return [];
  const rows = await query(
    `SELECT Token FROM dbo.DeviceTokens WHERE UserId IN (SELECT value FROM STRING_SPLIT(@ids, ','))`,
    { ids: [sql.NVarChar(sql.MAX), userIds.join(',')] },
  );
  return rows.map((r) => r.Token);
}

async function removeTokens(tokens) {
  for (const token of tokens) {
    await query('DELETE FROM dbo.DeviceTokens WHERE Token = @t', { t: [sql.NVarChar(300), token] });
  }
}

async function writeLog({ channel, audience, title, body, recipients, result, createdBy }) {
  try {
    await query(
      `INSERT INTO dbo.NotificationLogs
         (Channel, Audience, Title, Body, Recipients, SentCount, FailedCount, ProviderId, Error, CreatedBy)
       VALUES (@channel, @audience, @title, @body, @recipients, @sent, @failed, @providerId, @error, @createdBy)`,
      {
        channel: [sql.NVarChar(20), channel || 'NONE'],
        audience: [sql.NVarChar(100), audience],
        title: [sql.NVarChar(150), title],
        body: [sql.NVarChar(1000), body],
        recipients: [sql.Int, recipients],
        sent: [sql.Int, result.sent || 0],
        failed: [sql.Int, result.failed || 0],
        providerId: [sql.NVarChar(100), result.providerId || null],
        error: [sql.NVarChar(1000), result.error ? String(result.error).slice(0, 1000) : null],
        createdBy: [sql.Int, createdBy || null],
      },
    );
  } catch (err) {
    console.error('[PUSH] Không ghi được NotificationLogs:', err.message);
  }
}

/**
 * Gửi cho danh sách người dùng qua một kênh.
 * @returns {Promise<{channel:string|null, recipients:number, sent:number, failed:number, error?:string}>}
 */
async function sendToUsers(userIds, message, { channel, fallback = true, audience = 'USERS', createdBy } = {}) {
  const ids = [...new Set(userIds.filter(Boolean).map(Number))];
  const used = pickChannel(channel, { fallback });
  let result;
  try {
    if (!ids.length) {
      result = { sent: 0, failed: 0, error: 'Không có người nhận' };
    } else if (!used) {
      result = { sent: 0, failed: 0, error: `Kênh ${channel} chưa được cấu hình trong .env` };
    } else if (used === CHANNELS.FCM) {
      const tokens = await getTokens(ids);
      result = tokens.length
        ? await fcm.sendToTokens(tokens, message)
        : { sent: 0, failed: 0, error: 'Người nhận chưa đăng nhập app trên thiết bị nào (chưa có token FCM)' };
      if (result.invalidTokens && result.invalidTokens.length) await removeTokens(result.invalidTokens);
    } else {
      result = await onesignal.sendToUsers(ids, message);
    }
  } catch (err) {
    // Mất mạng, sai khoá, OneSignal/Firebase trả lỗi... -> ghi lại, không ném ra ngoài
    result = { sent: 0, failed: ids.length, error: err.message };
  }
  await writeLog({ channel: used, audience, ...message, recipients: ids.length, result, createdBy });
  if (result.error) console.warn(`[PUSH] ${used || channel} (${audience}): ${result.error}`);
  return { channel: used, recipients: ids.length, sent: result.sent || 0, failed: result.failed || 0, error: result.error };
}

/** Chạy nền, không chờ, không ném lỗi ra ngoài. */
function fireAndForget(promise, label) {
  Promise.resolve(promise).catch((err) => console.error(`[PUSH] ${label}:`, err.message));
}

/** Gọi sau khi đơn chuyển sang PAID lần đầu (Return URL hoặc IPN, chỉ một lần). */
async function notifyPaymentSuccess(bookingId) {
  const booking = await getBookingById(bookingId);
  if (!booking || booking.status !== 'PAID') return null;
  return sendToUsers([booking.userId], paymentSuccessMessage(booking), {
    channel: CHANNELS.FCM,
    audience: `BOOKING:${booking.code}`,
  });
}

/** Báo cho hành khách đã thanh toán khi admin huỷ chuyến. */
async function notifyTripCancelled(trip) {
  const rows = await query(
    `SELECT DISTINCT UserId FROM dbo.Bookings WHERE TripId = @id AND Status = N'PAID'`,
    { id: [sql.Int, trip.id] },
  );
  if (!rows.length) return null;
  return sendToUsers(
    rows.map((r) => r.UserId),
    tripCancelledMessage(trip),
    { channel: CHANNELS.ONESIGNAL, audience: `TRIP:${trip.id}` },
  );
}

/** Danh sách người nhận cho màn hình "Gửi thông báo" của admin. */
async function resolveAudience(audience, tripId) {
  if (audience === 'ALL_CUSTOMERS') {
    const rows = await query(`SELECT Id FROM dbo.Users WHERE Role = N'CUSTOMER' AND IsActive = 1`);
    return { userIds: rows.map((r) => r.Id), label: 'ALL_CUSTOMERS' };
  }
  if (audience === 'TRIP_PASSENGERS') {
    const rows = await query(
      `SELECT DISTINCT UserId FROM dbo.Bookings WHERE TripId = @id AND Status = N'PAID'`,
      { id: [sql.Int, tripId] },
    );
    return { userIds: rows.map((r) => r.UserId), label: `TRIP:${tripId}` };
  }
  return null;
}

module.exports = {
  CHANNELS,
  channelStatus,
  pickChannel,
  sendToUsers,
  fireAndForget,
  notifyPaymentSuccess,
  notifyTripCancelled,
  resolveAudience,
  paymentSuccessMessage,
  tripCancelledMessage,
  formatVnTime,
};
