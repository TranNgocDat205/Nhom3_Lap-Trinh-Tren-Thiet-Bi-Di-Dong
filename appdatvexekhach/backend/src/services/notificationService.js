/**
 * Chính sách chung: Firebase (FCM) luôn chạy trước; OneSignal chỉ là kênh dự phòng.
 * Chuyển kênh ở mức người dùng, không gửi OneSignal nếu ít nhất một token của họ đã được FCM chấp nhận.
 * Ghi riêng từng lần thử và giữ lỗi push độc lập với giao dịch đặt vé.
 */
const { sql, query } = require('../db');
const fcm = require('./push/fcm');
const onesignal = require('./push/onesignal');
const { getBookingById } = require('./bookingService');

const CHANNELS = Object.freeze({ FCM: 'FCM', ONESIGNAL: 'ONESIGNAL' });
function channelStatus() {
  return { fcm: fcm.status(), onesignal: onesignal.status() };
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

/** Tin cho nhân viên: không đưa tên, số điện thoại hành khách lên màn hình khoá. */
function staffBookingMessage(booking) {
  return {
    title: 'Có khách đặt vé thành công',
    body:
      `Vé ${booking.code}: ${booking.trip.origin} → ${booking.trip.destination}, ` +
      `đón lúc ${formatVnTime(booking.pickup.time)} tại ${booking.pickup.name}. Chỗ: ${booking.seats.join(', ')}.`,
    data: { type: 'STAFF_BOOKING_PAID', bookingId: booking.id, code: booking.code },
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
    `SELECT UserId, Token FROM dbo.DeviceTokens WHERE UserId IN (SELECT value FROM STRING_SPLIT(@ids, ','))`,
    { ids: [sql.NVarChar(sql.MAX), userIds.join(',')] },
  );
  return rows;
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
 * Kết quả tính theo người dùng, không theo số thiết bị.
 * Firebase/OneSignal chấp nhận yêu cầu không có nghĩa thiết bị chắc chắn hiển thị.
 * Nếu API mất kết nối khi gửi, không thể đảm bảo loại trừ trùng tuyệt đối.
 */
async function sendToUsers(userIds, message, { audience = 'USERS', createdBy } = {}) {
  const ids = [...new Set(userIds.map(Number).filter(id => Number.isSafeInteger(id) && id > 0))];
  if (!ids.length) return { channel: null, recipients: 0, sent: 0, failed: 0, fallbackUsed: false, error: 'Không có người nhận' };

  const attempts = [];
  const record = async (channel, recipients, result) => {
    const attempt = { channel, recipients, ...result };
    attempts.push(attempt);
    await writeLog({ channel, audience, ...message, recipients, result, createdBy });
    if (result.error) console.warn(`[PUSH] ${channel} (${audience}): ${result.error}`);
  };
  const accepted = new Set();
  let fcmResult;
  try {
    if (!fcm.isConfigured()) {
      fcmResult = { sent: 0, failed: ids.length, error: 'Firebase chưa được cấu hình' };
    } else {
      const rows = await getTokens(ids);
      const allowed = new Set(ids);
      const tokenOwners = new Map(rows
        .filter(row => row.Token && allowed.has(Number(row.UserId)))
        .map(row => [row.Token, Number(row.UserId)]));
      if (!tokenOwners.size) {
        fcmResult = { sent: 0, failed: ids.length, error: 'Không có token Firebase cho người nhận' };
      } else {
        const result = await fcm.sendToTokens([...tokenOwners.keys()], message);
        for (const token of result.successfulTokens || []) {
          const id = tokenOwners.get(token);
          if (id != null) accepted.add(id);
        }
        const failed = ids.length - accepted.size;
        fcmResult = {
          sent: accepted.size, failed,
          error: failed ? (result.error || 'Một số người nhận không có token Firebase hoặc chưa gửi được') : undefined,
        };
        // Lỗi dọn token không được làm mất kết quả gửi thành công trước đó.
        if (result.invalidTokens?.length) {
          try { await removeTokens(result.invalidTokens); }
          catch (_) { console.warn('[PUSH] Chưa dọn được token Firebase hết hạn'); }
        }
      }
    }
  } catch (err) {
    fcmResult = { sent: accepted.size, failed: ids.length - accepted.size, error: err.code || 'Không gửi được qua Firebase' };
  }
  await record(CHANNELS.FCM, ids.length, fcmResult);

  const fallbackIds = ids.filter(id => !accepted.has(id));
  let backupResult = null;
  let fallbackUsed = false;
  if (fallbackIds.length) {
    try {
      if (onesignal.isConfigured()) {
        fallbackUsed = true;
        const result = await onesignal.sendToUsers(fallbackIds, message);
        const sent = Math.max(0, Math.min(fallbackIds.length, Number(result.sent) || 0));
        backupResult = { ...result, sent, failed: fallbackIds.length - sent };
      } else {
        backupResult = { sent: 0, failed: fallbackIds.length, error: 'OneSignal dự phòng chưa được cấu hình' };
      }
    } catch (err) {
      backupResult = { sent: 0, failed: fallbackIds.length, error: err.code || 'Không gửi được qua OneSignal dự phòng' };
    }
    await record(CHANNELS.ONESIGNAL, fallbackIds.length, backupResult);
  }

  const sent = fcmResult.sent + (backupResult?.sent || 0);
  const failed = ids.length - sent;
  const channel = backupResult?.sent
    ? (fcmResult.sent ? 'FCM+ONESIGNAL' : CHANNELS.ONESIGNAL)
    : (fcmResult.sent ? CHANNELS.FCM : (fallbackUsed ? CHANNELS.ONESIGNAL : CHANNELS.FCM));
  return { channel, recipients: ids.length, sent, failed, fallbackUsed, attempts,
    error: failed ? (backupResult?.error || fcmResult.error || 'Một số người nhận chưa gửi được') : undefined };
}

/** Chạy nền, không chờ, không ném lỗi ra ngoài. */
function fireAndForget(promise, label) {
  Promise.resolve(promise).catch((err) => console.error(`[PUSH] ${label}:`, err.message));
}

/** Gọi sau khi đơn chuyển sang PAID lần đầu (Return URL hoặc IPN, chỉ một lần). */
async function notifyPaymentSuccess(bookingId) {
  const booking = await getBookingById(bookingId);
  if (!booking || booking.status !== 'PAID' || booking.trip.status === 'CANCELLED') return null;
  // Hai nhóm tách biệt; lỗi gửi cho khách không ngăn việc báo cho nhân viên.
  // Không có phân công nhân viên theo chuyến trong schema, nên báo cho mọi STAFF đang hoạt động.
  const customerPromise = sendToUsers([booking.userId], paymentSuccessMessage(booking), {
    audience: `BOOKING:${booking.code}`,
  });
  const staffPromise = (async () => {
    const rows = await query(
      `SELECT Id FROM dbo.Users WHERE Role = N'STAFF' AND IsActive = 1 AND Id <> @customerId`,
      { customerId: [sql.Int, booking.userId] },
    );
    if (!rows.length) return null;
    return sendToUsers(rows.map((r) => r.Id), staffBookingMessage(booking), {
      audience: `STAFF_BOOKING:${booking.code}`,
    });
  })();
  const [customer, staff] = await Promise.allSettled([customerPromise, staffPromise]);
  if (staff.status === 'rejected') console.error('[PUSH] Không gửi được thông báo nhân viên:', staff.reason?.message);
  if (customer.status === 'rejected') console.error('[PUSH] Không gửi được thông báo khách:', customer.reason?.message);
  return { customer: customer.status === 'fulfilled' ? customer.value : null,
    staff: staff.status === 'fulfilled' ? staff.value : null };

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
    { audience: `TRIP:${trip.id}` },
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
  sendToUsers,
  fireAndForget,
  notifyPaymentSuccess,
  notifyTripCancelled,
  resolveAudience,
  paymentSuccessMessage,
  staffBookingMessage,
  tripCancelledMessage,
  formatVnTime,
};
