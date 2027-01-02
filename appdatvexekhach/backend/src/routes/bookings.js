const express = require('express');
const { sql, query, withTransaction, isUniqueViolation } = require('../db');
const config = require('../config');
const { authenticate, authorize, ROLES } = require('../middleware/auth');
const { expireStaleBookings, getBookingById, listBookings } = require('../services/bookingService');
const { getTrip, getRouteStops } = require('../services/tripService');
const { seatCodes, normalizeSeatCode, compareSeatCodes } = require('../utils/seatLayout');
const { generateBookingCode } = require('../utils/bookingCode');
const v = require('../utils/validate');
const { badRequest, conflict, notFound, forbidden } = require('../utils/httpError');

const realtime = require('../services/realtimeService');
const router = express.Router();
router.use(authenticate);

const MAX_SEATS_PER_BOOKING = 6;

// Khách hàng đặt vé: giữ chỗ ở trạng thái PENDING trong BOOKING_HOLD_MINUTES phút
// body: { tripId, seats: ["A3","B3"], pickupStopId, dropoffStopId, passengerName, passengerPhone }
router.post('/', authorize(ROLES.CUSTOMER), async (req, res) => {
  const tripId = v.int(req.body.tripId, 'Mã chuyến', { min: 1 });
  const pickupStopId = v.int(req.body.pickupStopId, 'Điểm đón', { min: 1 });
  const dropoffStopId = v.int(req.body.dropoffStopId, 'Điểm trả', { min: 1 });
  const passengerName = v.str(req.body.passengerName, 'Tên hành khách', { min: 2, max: 100 });
  const passengerPhone = v.phone(req.body.passengerPhone);
  if (!Array.isArray(req.body.seats) || req.body.seats.length === 0) {
    throw badRequest('Vui lòng chọn ít nhất 1 chỗ');
  }
  const seats = [...new Set(req.body.seats.map(normalizeSeatCode))].sort(compareSeatCodes);
  if (seats.length > MAX_SEATS_PER_BOOKING) {
    throw badRequest(`Mỗi lần chỉ được đặt tối đa ${MAX_SEATS_PER_BOOKING} chỗ`);
  }

  await expireStaleBookings();
  const trip = await getTrip(tripId);
  if (!trip) throw notFound('Không tìm thấy chuyến xe');
  if (trip.status !== 'SCHEDULED') throw badRequest('Chuyến xe không còn nhận đặt vé');
  if (new Date(trip.departureTime) <= new Date()) throw badRequest('Chuyến xe đã khởi hành');

  const validCodes = new Set(seatCodes(trip.coach.seatLayout, trip.coach.totalSeats));
  const invalid = seats.filter((s) => !validCodes.has(s));
  if (invalid.length) throw badRequest(`Chỗ không tồn tại trên xe này: ${invalid.join(', ')}`);

  // Điểm đón/trả phải thuộc tuyến của chuyến và đúng loại
  const stops = await getRouteStops(trip.route.id);
  const pickup = stops.find((x) => x.id === pickupStopId && x.type === 'PICKUP');
  const dropoff = stops.find((x) => x.id === dropoffStopId && x.type === 'DROPOFF');
  if (!pickup) throw badRequest('Điểm đón không thuộc tuyến này');
  if (!dropoff) throw badRequest('Điểm trả không thuộc tuyến này');

  const total = trip.price * seats.length;
  const expiresAt = new Date(Date.now() + config.bookingHoldMinutes * 60 * 1000);

  let bookingId;
  for (let attempt = 0; attempt < 3 && !bookingId; attempt++) {
    const code = generateBookingCode();
    try {
      bookingId = await withTransaction(async (tx) => {
        // Cùng thứ tự khoá với admin huỷ chuyến.
        const [available] = await query(
          "SELECT Id FROM dbo.Trips WITH (UPDLOCK) WHERE Id=@id AND Status=N'SCHEDULED' AND DepartureTime>SYSUTCDATETIME()",
          { id: [sql.Int, tripId] }, tx);
        if (!available) throw badRequest('Chuyến xe không còn nhận đặt vé');
        const inserted = await query(
          `INSERT INTO dbo.Bookings
             (Code, UserId, TripId, PickupStopId, DropoffStopId, PassengerName, PassengerPhone,
              SeatCodes, SeatCount, TotalAmount, Status, ExpiresAt)
           OUTPUT INSERTED.Id
           VALUES (@code, @userId, @tripId, @pickup, @dropoff, @name, @phone,
                   @seatCodes, @seatCount, @total, N'PENDING', @expiresAt)`,
          {
            code: [sql.NVarChar(20), code],
            userId: [sql.Int, req.user.id],
            tripId: [sql.Int, tripId],
            pickup: [sql.Int, pickupStopId],
            dropoff: [sql.Int, dropoffStopId],
            name: [sql.NVarChar(100), passengerName],
            phone: [sql.NVarChar(20), passengerPhone],
            seatCodes: [sql.NVarChar(200), seats.join(',')],
            seatCount: [sql.Int, seats.length],
            total: [sql.Decimal(12, 0), total],
            expiresAt: [sql.DateTime2, expiresAt],
          },
          tx,
        );
        const id = inserted[0].Id;
        for (const seat of seats) {
          await query(
            'INSERT INTO dbo.BookingSeats (BookingId, TripId, SeatCode) VALUES (@b, @t, @s)',
            { b: [sql.Int, id], t: [sql.Int, tripId], s: [sql.NVarChar(5), seat] },
            tx,
          );
        }
        return id;
      });
    } catch (err) {
      if (!isUniqueViolation(err)) throw err;
      const msg = String(err.message || '');
      if (msg.includes('UQ_BookingSeats_TripSeat')) {
        throw conflict('Một hoặc nhiều chỗ bạn chọn vừa có người đặt, vui lòng chọn chỗ khác');
      }
      // trùng mã vé (rất hiếm) -> thử lại với mã khác
    }
  }
  if (!bookingId) throw conflict('Không tạo được mã vé, vui lòng thử lại');

  realtime.tripChanged(tripId);
  realtime.bookingChanged({ bookingId, tripId, userId: req.user.id });
  res.status(201).json(await getBookingById(bookingId));
});

// Vé của tôi
router.get('/my', authorize(ROLES.CUSTOMER), async (req, res) => {
  await expireStaleBookings();
  res.json(await listBookings('b.UserId = @userId', { userId: [sql.Int, req.user.id] }));
});

// Chi tiết một vé: chủ vé, nhân viên hoặc admin
router.get('/:id', async (req, res) => {
  const id = v.int(req.params.id, 'Mã đơn', { min: 1 });
  await expireStaleBookings();
  const booking = await getBookingById(id);
  if (!booking) throw notFound('Không tìm thấy vé');
  if (req.user.role === ROLES.CUSTOMER && booking.userId !== req.user.id) throw forbidden();
  res.json(booking);
});

// Khách huỷ đơn chưa thanh toán
router.post('/:id/cancel', authorize(ROLES.CUSTOMER), async (req, res) => {
  const id = v.int(req.params.id, 'Mã đơn', { min: 1 });
  const booking = await getBookingById(id);
  if (!booking) throw notFound('Không tìm thấy vé');
  if (booking.userId !== req.user.id) throw forbidden();
  if (booking.status !== 'PENDING') throw badRequest('Chỉ huỷ được đơn đang chờ thanh toán');

  await withTransaction(async (tx) => {
    const changed = await query(`UPDATE dbo.Bookings SET Status = N'CANCELLED' OUTPUT INSERTED.Id WHERE Id = @id AND Status = N'PENDING'`,
      { id: [sql.Int, id] }, tx);
    if (!changed.length) throw badRequest('Trạng thái vé vừa thay đổi, không thể huỷ');
    await query('DELETE FROM dbo.BookingSeats WHERE BookingId = @id', { id: [sql.Int, id] }, tx);
  });
  realtime.tripChanged(booking.tripId);
  realtime.bookingChanged({ bookingId: id, tripId: booking.tripId, userId: req.user.id });
  res.json(await getBookingById(id));
});

module.exports = router;
