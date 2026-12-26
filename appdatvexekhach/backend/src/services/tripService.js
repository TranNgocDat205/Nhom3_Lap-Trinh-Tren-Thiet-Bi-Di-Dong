const { sql, query } = require('../db');

const TRIP_SELECT = `
  SELECT t.Id, t.DepartureTime, t.Price, t.Status,
         r.Id AS RouteId, r.Origin, r.Destination, r.DistanceKm, r.DurationMinutes,
         co.Id AS CoachId, co.PlateNumber, co.CoachType, co.SeatLayout, co.TotalSeats,
         (SELECT COUNT(*) FROM dbo.BookingSeats s WHERE s.TripId = t.Id) AS BookedSeats
    FROM dbo.Trips t
    JOIN dbo.CoachRoutes r ON r.Id = t.RouteId
    JOIN dbo.Coaches co    ON co.Id = t.CoachId`;

function toTripDto(t) {
  return {
    id: t.Id,
    departureTime: t.DepartureTime,
    price: Number(t.Price),
    status: t.Status,
    route: {
      id: t.RouteId,
      origin: t.Origin,
      destination: t.Destination,
      distanceKm: t.DistanceKm,
      durationMinutes: t.DurationMinutes,
    },
    coach: {
      id: t.CoachId,
      plateNumber: t.PlateNumber,
      coachType: t.CoachType,
      seatLayout: t.SeatLayout,
      totalSeats: t.TotalSeats,
    },
    totalSeats: t.TotalSeats,
    availableSeats: t.TotalSeats - t.BookedSeats,
  };
}

function toStopDto(s) {
  return {
    id: s.Id,
    routeId: s.RouteId,
    type: s.StopType,
    name: s.Name,
    address: s.Address,
    minutesFromDeparture: s.MinutesFromDeparture,
    sortOrder: s.SortOrder,
    isActive: s.IsActive,
  };
}

async function getTrip(id, executor) {
  const rows = await query(`${TRIP_SELECT} WHERE t.Id = @id`, { id: [sql.Int, id] }, executor);
  return rows[0] ? toTripDto(rows[0]) : null;
}

async function listTrips(where = '1=1', params = {}) {
  const rows = await query(`${TRIP_SELECT} WHERE ${where} ORDER BY t.DepartureTime`, params);
  return rows.map(toTripDto);
}

async function getBookedSeats(tripId, executor) {
  const rows = await query(
    'SELECT SeatCode FROM dbo.BookingSeats WHERE TripId = @tripId',
    { tripId: [sql.Int, tripId] },
    executor,
  );
  return rows.map((r) => r.SeatCode);
}

/** Điểm đón/trả của tuyến (mặc định chỉ lấy điểm đang hoạt động). */
async function getRouteStops(routeId, { activeOnly = true } = {}) {
  const rows = await query(
    `SELECT * FROM dbo.RouteStops
      WHERE RouteId = @routeId ${activeOnly ? 'AND IsActive = 1' : ''}
      ORDER BY StopType DESC, SortOrder, MinutesFromDeparture, Id`,
    { routeId: [sql.Int, routeId] },
  );
  return rows.map(toStopDto);
}

/** Khoảng [00:00, 24:00) của một ngày theo giờ Việt Nam, đổi ra UTC. */
function vnDayRangeUtc(yyyyMmDd) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(yyyyMmDd || ''));
  if (!m) return null;
  const start = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), 0, 0, 0) - 7 * 3600 * 1000);
  const end = new Date(start.getTime() + 24 * 3600 * 1000);
  return { start, end };
}

module.exports = { getTrip, listTrips, getBookedSeats, getRouteStops, vnDayRangeUtc, toTripDto, toStopDto };
