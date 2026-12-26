const express = require('express');
const { sql, query } = require('../db');
const { getTrip, listTrips, getBookedSeats, getRouteStops, vnDayRangeUtc } = require('../services/tripService');
const { expireStaleBookings } = require('../services/bookingService');
const v = require('../utils/validate');
const { notFound, badRequest } = require('../utils/httpError');

const router = express.Router();

// Danh sách điểm đi / điểm đến để khách chọn
router.get('/locations', async (_req, res) => {
  const rows = await query(
    `SELECT DISTINCT Origin AS Name FROM dbo.CoachRoutes WHERE IsActive = 1
     UNION
     SELECT DISTINCT Destination FROM dbo.CoachRoutes WHERE IsActive = 1
     ORDER BY Name`,
  );
  res.json(rows.map((r) => r.Name));
});

// Tìm chuyến: /api/trips/search?from=Hà Nội&to=Hải Phòng&date=2026-12-25
router.get('/search', async (req, res) => {
  const from = v.str(req.query.from, 'Điểm đi', { max: 100 });
  const to = v.str(req.query.to, 'Điểm đến', { max: 100 });
  const range = vnDayRangeUtc(req.query.date);
  if (!range) throw badRequest('Ngày đi phải có dạng YYYY-MM-DD');

  await expireStaleBookings();
  const trips = await listTrips(
    `r.Origin = @from AND r.Destination = @to
     AND t.Status = N'SCHEDULED'
     AND t.DepartureTime >= @start AND t.DepartureTime < @end
     AND t.DepartureTime > SYSUTCDATETIME()`,
    {
      from: [sql.NVarChar(100), from],
      to: [sql.NVarChar(100), to],
      start: [sql.DateTime2, range.start],
      end: [sql.DateTime2, range.end],
    },
  );
  res.json(trips);
});

// Chi tiết chuyến: sơ đồ chỗ đã đặt + điểm đón / điểm trả
router.get('/:id', async (req, res) => {
  const id = v.int(req.params.id, 'Mã chuyến', { min: 1 });
  await expireStaleBookings();
  const trip = await getTrip(id);
  if (!trip) throw notFound('Không tìm thấy chuyến xe');
  trip.bookedSeats = await getBookedSeats(id);
  const stops = await getRouteStops(trip.route.id);
  trip.pickups = stops.filter((s) => s.type === 'PICKUP');
  trip.dropoffs = stops.filter((s) => s.type === 'DROPOFF');
  res.json(trip);
});

module.exports = router;
