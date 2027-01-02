const { sql, query, withTransaction } = require('../db');
const { getBookingById } = require('./bookingService');
const realtime = require('./realtimeService');
const { normalizeBookingCode } = require('../utils/bookingCode');
const { badRequest, notFound, conflict } = require('../utils/httpError');

/**
 * Soát vé đã thanh toán, ghi nhận đúng một lần. Trả vé mới nhất ngay cả khi
 * máy gửi lại do mạng chập chờn. Giữ thứ tự khoá chuyến -> vé như payment/huỷ chuyến.
 */
async function checkInTicket(input, staffId) {
  const code = normalizeBookingCode(input);
  const [target] = await query('SELECT Id, TripId FROM dbo.Bookings WHERE Code = @code',
    { code: [sql.NVarChar(20), code] });
  if (!target) throw notFound('Không tìm thấy vé với mã này');

  const result = await withTransaction(async tx => {
    const [trip] = await query('SELECT Status FROM dbo.Trips WITH (UPDLOCK) WHERE Id = @id',
      { id: [sql.Int, target.TripId] }, tx);
    if (!trip || trip.Status === 'CANCELLED') throw badRequest('Chuyến xe của vé này đã bị huỷ');

    const [booking] = await query(
      'SELECT Id, TripId, Status, CheckedInAt FROM dbo.Bookings WITH (UPDLOCK) WHERE Id = @id AND Code = @code',
      { id: [sql.Int, target.Id], code: [sql.NVarChar(20), code] }, tx,
    );
    if (!booking) throw notFound('Không tìm thấy vé với mã này');
    if (booking.TripId !== target.TripId) throw conflict('Thông tin chuyến xe vừa thay đổi, hãy tra cứu lại');
    if (booking.Status !== 'PAID') {
      throw badRequest('Vé chưa thanh toán, đã hết hạn hoặc đã bị huỷ; không thể soát vé');
    }

    const alreadyCheckedIn = booking.CheckedInAt != null;
    if (!alreadyCheckedIn) {
      const changed = await query(
        `DECLARE @checked TABLE (Id INT);
         UPDATE dbo.Bookings SET CheckedInAt = SYSUTCDATETIME(), CheckedInBy = @staffId
           OUTPUT INSERTED.Id INTO @checked
           WHERE Id = @id AND CheckedInAt IS NULL AND Status = N'PAID' AND TripId = @tripId;
         SELECT Id FROM @checked;`,
        {
          id: [sql.Int, target.Id],
          tripId: [sql.Int, target.TripId],
          staffId: [sql.Int, staffId],
        }, tx,
      );
      if (!changed.length) throw conflict('Trạng thái vé vừa thay đổi, hãy tra cứu lại');
    }

    const current = await getBookingById(target.Id, tx);
    if (!current || !current.checkedInAt) throw conflict('Chưa xác nhận được kết quả soát vé');
    return { ...current, alreadyCheckedIn };
  });
  if (!result.alreadyCheckedIn) realtime.bookingChanged({
    bookingId: result.id, tripId: result.tripId, userId: result.userId,
  });
  return result;
}

module.exports = { checkInTicket };
