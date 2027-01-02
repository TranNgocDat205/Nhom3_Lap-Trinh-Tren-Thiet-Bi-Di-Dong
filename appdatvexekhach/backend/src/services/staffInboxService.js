const { sql, query } = require('../db');

// Ghi trong cùng transaction cấp vé. Khoá chính (StaffUserId, BookingId) chống trùng.
async function createPaidBookingNotices(bookingId, tx) {
  await query(`INSERT INTO dbo.StaffBookingNotices (StaffUserId, BookingId)
      SELECT u.Id, @bookingId FROM dbo.Users u
       WHERE u.Role = N'STAFF' AND u.IsActive = 1
         AND NOT EXISTS (SELECT 1 FROM dbo.StaffBookingNotices n
                         WHERE n.StaffUserId = u.Id AND n.BookingId = @bookingId)`,
    { bookingId: [sql.Int, bookingId] }, tx);
}

async function listNotices(staffId) {
  const rows = await query(`SELECT TOP (100) n.BookingId, n.CreatedAt, n.ReadAt,
       b.Code, b.TripId, b.SeatCount, r.Origin, r.Destination,
       SUM(CASE WHEN n.ReadAt IS NULL THEN 1 ELSE 0 END) OVER () AS UnreadCount
      FROM dbo.StaffBookingNotices n
      JOIN dbo.Bookings b ON b.Id = n.BookingId
      JOIN dbo.Trips t ON t.Id = b.TripId
      JOIN dbo.CoachRoutes r ON r.Id = t.RouteId
      WHERE n.StaffUserId = @staffId
      ORDER BY CASE WHEN n.ReadAt IS NULL THEN 0 ELSE 1 END, n.CreatedAt DESC, n.BookingId DESC`,
    { staffId: [sql.Int, staffId] });
  return {
    unread: rows[0]?.UnreadCount || 0,
    items: rows.map(r => ({
      bookingId: r.BookingId, tripId: r.TripId, code: r.Code,
      seatCount: r.SeatCount, route: r.Origin + ' → ' + r.Destination,
      createdAt: r.CreatedAt, readAt: r.ReadAt,
    })),
  };
}

async function markRead(staffId, bookingId) {
  const params = { staffId: [sql.Int, staffId] };
  if (bookingId != null) params.bookingId = [sql.Int, bookingId];
  await query(`UPDATE dbo.StaffBookingNotices SET ReadAt = SYSUTCDATETIME()
      WHERE StaffUserId = @staffId AND ReadAt IS NULL${bookingId == null ? '' : ' AND BookingId = @bookingId'}`, params);
}

module.exports = { createPaidBookingNotices, listNotices, markRead };
