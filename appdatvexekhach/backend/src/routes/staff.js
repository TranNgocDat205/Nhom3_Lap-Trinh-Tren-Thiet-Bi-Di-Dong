const express = require('express');
const { sql } = require('../db');
const { authenticate, authorize, ROLES } = require('../middleware/auth');
const { getBookingByCode, listBookings } = require('../services/bookingService');
const { checkInTicket } = require('../services/checkInService');
const { normalizeBookingCode } = require('../utils/bookingCode');
const { listTrips, vnDayRangeUtc } = require('../services/tripService');
const v = require('../utils/validate');
const { badRequest, notFound } = require('../utils/httpError');

const inbox = require('../services/staffInboxService');
const realtime = require('../services/realtimeService');
const router = express.Router();
// Nhân viên và admin đều được soát vé
router.use(authenticate, authorize(ROLES.STAFF, ROLES.ADMIN));

// Hộp thư riêng, tuyệt đối không nhận staffId từ client.
router.get('/inbox', authorize(ROLES.STAFF), async (req, res) => {
  res.json(await inbox.listNotices(req.user.id));
});
router.post('/inbox/read-all', authorize(ROLES.STAFF), async (req, res) => {
  await inbox.markRead(req.user.id);
  realtime.inboxChanged(req.user.id);
  res.json({ ok: true });
});
router.post('/inbox/:bookingId/read', authorize(ROLES.STAFF), async (req, res) => {
  const id = v.int(req.params.bookingId, 'Mã vé', { min: 1 });
  await inbox.markRead(req.user.id, id);
  realtime.inboxChanged(req.user.id);
  res.json({ ok: true });
});

// Tra cứu vé theo mã
router.get('/tickets/:code', async (req, res) => {
  const code = normalizeBookingCode(req.params.code);
  const booking = await getBookingByCode(code);
  if (!booking) throw notFound('Không tìm thấy vé với mã này');
  res.json(booking);
});

// Xác nhận khách lên xe. Gửi lại cùng một mã không tạo lần soát mới.
router.post('/tickets/:code/check-in', async (req, res) => {
  const code = normalizeBookingCode(req.params.code);
  res.json(await checkInTicket(code, req.user.id));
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
