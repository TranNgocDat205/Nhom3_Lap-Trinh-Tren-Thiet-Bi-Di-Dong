const express = require('express');
const { sql, query, withTransaction } = require('../db');
const { authenticate, authorize, ROLES } = require('../middleware/auth');
const { getBookingByCode, listBookings } = require('../services/bookingService');
const { listTrips, vnDayRangeUtc } = require('../services/tripService');
const v = require('../utils/validate');
const { badRequest, notFound } = require('../utils/httpError');

const router = express.Router();
// Nhân viên và admin đều được soát vé
router.use(authenticate, authorize(ROLES.STAFF, ROLES.ADMIN));

// Tra cứu vé theo mã
router.get('/tickets/:code', async (req, res) => {
  const code = v.str(req.params.code, 'Mã vé', { min: 4, max: 20 });
  const booking = await getBookingByCode(code);
  if (!booking) throw notFound('Không tìm thấy vé với mã này');
  res.json(booking);
});

// Xác nhận khách lên xe
router.post('/tickets/:code/check-in', async (req, res) => {
  const code = v.str(req.params.code, 'Mã vé', { min: 4, max: 20 });
  const booking = await getBookingByCode(code);
  if (!booking) throw notFound('Không tìm thấy vé với mã này');
  if (booking.status !== 'PAID') throw badRequest('Vé chưa thanh toán hoặc đã bị huỷ, không thể soát vé');
  if (booking.trip.status === 'CANCELLED') throw badRequest('Chuyến xe của vé này đã bị huỷ');
  if (booking.checkedInAt) throw badRequest('Vé này đã được soát trước đó');

  const changed = await withTransaction(async (tx) => {
    const [trip] = await query('SELECT Status FROM dbo.Trips WITH (UPDLOCK) WHERE Id = @id',
      { id: [sql.Int, booking.tripId] }, tx);
    if (!trip || trip.Status === 'CANCELLED') return false;
    const rows = await query(
      `UPDATE dbo.Bookings SET CheckedInAt = SYSUTCDATETIME(), CheckedInBy = @staffId
       OUTPUT INSERTED.Id WHERE Id = @id AND CheckedInAt IS NULL AND Status = N'PAID'`,
      { id: [sql.Int, booking.id], staffId: [sql.Int, req.user.id] }, tx,
    );
    return rows.length > 0;
  });
  if (!changed) throw badRequest('Vé đã được soát hoặc trạng thái chuyến/vé vừa thay đổi');
  res.json(await getBookingByCode(code));
});

// Danh sách chuyến trong ngày (mặc định hôm nay)
router.get('/trips', async (req, res) => {
  const today = new Date(Date.now() + 7 * 3600 * 1000).toISOString().slice(0, 10);
  const range = vnDayRangeUtc(req.query.date || today);
  if (!range) throw badRequest('Ngày phải có dạng YYYY-MM-DD');
  res.json(
    await listTrips('t.DepartureTime >= @start AND t.DepartureTime < @end', {
      start: [sql.DateTime2, range.start],
      end: [sql.DateTime2, range.end],
    }),
  );
});

// Danh sách hành khách đã thanh toán của một chuyến
router.get('/trips/:id/passengers', async (req, res) => {
  const tripId = v.int(req.params.id, 'Mã chuyến', { min: 1 });
  res.json(
    await listBookings(`b.TripId = @tripId AND b.Status = N'PAID'`, { tripId: [sql.Int, tripId] }, 'b.SeatCodes'),
  );
});

module.exports = router;
