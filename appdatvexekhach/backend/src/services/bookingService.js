const { sql, query } = require('../db');
const realtime = require('./realtimeService');
const { normalizeBookingCode } = require('../utils/bookingCode');

/** Huỷ các đơn PENDING đã quá hạn giữ ghế và trả ghế lại. */
async function expireStaleBookings(executor) {
  const rows = await query(
    `DECLARE @expired TABLE (Id INT);
     UPDATE dbo.Bookings
        SET Status = N'EXPIRED'
     OUTPUT INSERTED.Id INTO @expired
      WHERE Status = N'PENDING' AND ExpiresAt < SYSUTCDATETIME();
     DELETE s FROM dbo.BookingSeats s JOIN @expired e ON s.BookingId = e.Id;
     SELECT COUNT(*) AS n FROM @expired;`,
    {},
    executor,
  );
  const count = rows[0] ? rows[0].n : 0;
  if (count > 0 && !executor) realtime.syncAll();
  return count;
}

const BOOKING_SELECT = `
  SELECT b.Id, b.Code, b.UserId, b.TripId, b.PassengerName, b.PassengerPhone,
         b.SeatCodes, b.SeatCount, b.TotalAmount, b.Status, b.ExpiresAt,
         b.PaidAt, b.CheckedInAt, b.CreatedAt,
         ci.FullName AS CheckedInByName,
         u.FullName AS UserName, u.Email AS UserEmail,
         t.DepartureTime, t.Price, t.Status AS TripStatus,
         r.Origin, r.Destination, r.DurationMinutes,
         co.PlateNumber, co.CoachType, co.SeatLayout,
         ps.Id AS PickupId, ps.Name AS PickupName, ps.Address AS PickupAddress,
         ps.MinutesFromDeparture AS PickupMinutes,
         ds.Id AS DropoffId, ds.Name AS DropoffName, ds.Address AS DropoffAddress,
         ds.MinutesFromDeparture AS DropoffMinutes,
         p.TxnRef, p.TransactionNo, p.BankCode, p.PayDate, p.ResponseCode,
         (SELECT COUNT(*) FROM dbo.Payments pr WHERE pr.BookingId=b.Id AND pr.RefundReason IS NOT NULL) AS RefundCount
    FROM dbo.Bookings b
    JOIN dbo.Users u        ON u.Id = b.UserId
    JOIN dbo.Trips t        ON t.Id = b.TripId
    JOIN dbo.CoachRoutes r  ON r.Id = t.RouteId
    JOIN dbo.Coaches co     ON co.Id = t.CoachId
    JOIN dbo.RouteStops ps  ON ps.Id = b.PickupStopId
    JOIN dbo.RouteStops ds  ON ds.Id = b.DropoffStopId
    LEFT JOIN dbo.Users ci  ON ci.Id = b.CheckedInBy
    OUTER APPLY (
      SELECT TOP 1 * FROM dbo.Payments px
       WHERE px.BookingId = b.Id
       ORDER BY CASE WHEN px.Status = N'SUCCESS' THEN 0 ELSE 1 END, px.Id DESC
    ) p`;

function addMinutes(date, minutes) {
  return new Date(new Date(date).getTime() + (minutes || 0) * 60 * 1000);
}

function toBookingDto(b) {
  if (!b) return null;
  return {
    id: b.Id,
    code: b.Code,
    userId: b.UserId,
    refundCount: b.RefundCount || 0,
    userName: b.UserName,
    userEmail: b.UserEmail,
    tripId: b.TripId,
    passengerName: b.PassengerName,
    passengerPhone: b.PassengerPhone,
    seats: String(b.SeatCodes || '')
      .split(',')
      .filter(Boolean),
    seatCount: b.SeatCount,
    totalAmount: Number(b.TotalAmount),
    status: b.Status,
    expiresAt: b.ExpiresAt,
    paidAt: b.PaidAt,
    checkedInAt: b.CheckedInAt,
    checkedInByName: b.CheckedInByName || null,
    createdAt: b.CreatedAt,
    trip: {
      id: b.TripId,
      departureTime: b.DepartureTime,
      price: Number(b.Price),
      status: b.TripStatus,
      origin: b.Origin,
      destination: b.Destination,
      durationMinutes: b.DurationMinutes,
      plateNumber: b.PlateNumber,
      coachType: b.CoachType,
      seatLayout: b.SeatLayout,
    },
    pickup: {
      id: b.PickupId,
      name: b.PickupName,
      address: b.PickupAddress,
      time: addMinutes(b.DepartureTime, b.PickupMinutes),
    },
    dropoff: {
      id: b.DropoffId,
      name: b.DropoffName,
      address: b.DropoffAddress,
      time: addMinutes(b.DepartureTime, b.DropoffMinutes),
    },
    payment: b.TxnRef
      ? {
          txnRef: b.TxnRef,
          transactionNo: b.TransactionNo,
          bankCode: b.BankCode,
          payDate: b.PayDate,
          responseCode: b.ResponseCode,
        }
      : null,
  };
}

async function getBookingById(id, executor) {
  const rows = await query(`${BOOKING_SELECT} WHERE b.Id = @id`, { id: [sql.Int, id] }, executor);
  return toBookingDto(rows[0]);
}

async function getBookingByCode(code, executor) {
  const rows = await query(`${BOOKING_SELECT} WHERE b.Code = @code`, {
    code: [sql.NVarChar(20), normalizeBookingCode(code)],
  }, executor);
  return toBookingDto(rows[0]);
}

async function listBookings(where = '1=1', params = {}, orderBy = 'b.CreatedAt DESC') {
  const rows = await query(`${BOOKING_SELECT} WHERE ${where} ORDER BY ${orderBy}`, params);
  return rows.map(toBookingDto);
}

module.exports = { expireStaleBookings, getBookingById, getBookingByCode, listBookings, toBookingDto };
