const express = require('express');
const bcrypt = require('bcryptjs');
const { sql, query, withTransaction, isUniqueViolation } = require('../db');
const { authenticate, authorize, ROLES } = require('../middleware/auth');
const { listTrips, getTrip, getRouteStops, toStopDto } = require('../services/tripService');
const { isValidLayout } = require('../utils/seatLayout');
const { listBookings, expireStaleBookings } = require('../services/bookingService');
const { toUserDto } = require('./auth');
const notifications = require('../services/notificationService');
const v = require('../utils/validate');
const { badRequest, conflict, notFound } = require('../utils/httpError');

const router = express.Router();
router.use(authenticate, authorize(ROLES.ADMIN));

/* ---------------------------- Thống kê ---------------------------- */
router.get('/stats', async (_req, res) => {
  await expireStaleBookings();
  const [summary] = await query(`
    SELECT
      (SELECT ISNULL(SUM(TotalAmount), 0) FROM dbo.Bookings WHERE Status = N'PAID') AS Revenue,
      (SELECT COUNT(*) FROM dbo.Bookings WHERE Status = N'PAID') AS PaidBookings,
      (SELECT ISNULL(SUM(SeatCount), 0) FROM dbo.Bookings WHERE Status = N'PAID') AS SoldSeats,
      (SELECT COUNT(*) FROM dbo.Bookings WHERE Status = N'PENDING') AS PendingBookings,
      (SELECT COUNT(*) FROM dbo.Trips WHERE Status = N'SCHEDULED' AND DepartureTime > SYSUTCDATETIME()) AS UpcomingTrips,
      (SELECT COUNT(*) FROM dbo.Users WHERE Role = N'CUSTOMER') AS Customers`);
  const daily = await query(`
    SELECT CONVERT(date, DATEADD(HOUR, 7, PaidAt)) AS Day, SUM(TotalAmount) AS Revenue, COUNT(*) AS Bookings
      FROM dbo.Bookings
     WHERE Status = N'PAID' AND PaidAt >= DATEADD(HOUR, -7, CONVERT(datetime2, DATEADD(DAY, -6, CONVERT(date, DATEADD(HOUR, 7, SYSUTCDATETIME())))))
     GROUP BY CONVERT(date, DATEADD(HOUR, 7, PaidAt))
     ORDER BY Day`);
  res.json({
    revenue: Number(summary.Revenue),
    paidBookings: summary.PaidBookings,
    soldSeats: summary.SoldSeats,
    pendingBookings: summary.PendingBookings,
    upcomingTrips: summary.UpcomingTrips,
    customers: summary.Customers,
    last7Days: daily.map((d) => ({
      day: new Date(d.Day).toISOString().slice(0, 10),
      revenue: Number(d.Revenue),
      bookings: d.Bookings,
    })),
  });
});

/* ---------------------------- Tuyến xe ---------------------------- */
function toRouteDto(r) {
  return {
    id: r.Id,
    origin: r.Origin,
    destination: r.Destination,
    distanceKm: r.DistanceKm,
    durationMinutes: r.DurationMinutes,
    isActive: r.IsActive,
  };
}

router.get('/routes', async (_req, res) => {
  const rows = await query('SELECT * FROM dbo.CoachRoutes ORDER BY IsActive DESC, Origin, Destination');
  res.json(rows.map(toRouteDto));
});

router.post('/routes', async (req, res) => {
  const origin = v.str(req.body.origin, 'Điểm đi', { max: 100 });
  const destination = v.str(req.body.destination, 'Điểm đến', { max: 100 });
  if (origin.toLowerCase() === destination.toLowerCase()) throw badRequest('Điểm đi và điểm đến phải khác nhau');
  const durationMinutes = v.int(req.body.durationMinutes, 'Thời gian', { min: 1, max: 5000, optional: true });
  const route = await withTransaction(async (tx) => {
    const rows = await query(
      `INSERT INTO dbo.CoachRoutes (Origin, Destination, DistanceKm, DurationMinutes)
       OUTPUT INSERTED.* VALUES (@o, @d, @km, @min)`,
      {
        o: [sql.NVarChar(100), origin],
        d: [sql.NVarChar(100), destination],
        km: [sql.Int, v.int(req.body.distanceKm, 'Quãng đường', { min: 1, max: 5000, optional: true })],
        min: [sql.Int, durationMinutes],
      },
      tx,
    );
    // Tạo sẵn 1 điểm đón (bến đi) và 1 điểm trả (bến đến); admin thêm điểm khác sau
    await query(
      `INSERT INTO dbo.RouteStops (RouteId, StopType, Name, MinutesFromDeparture, SortOrder) VALUES
         (@r, N'PICKUP', @pName, 0, 0),
         (@r, N'DROPOFF', @dName, @min, @min)`,
      {
        r: [sql.Int, rows[0].Id],
        pName: [sql.NVarChar(150), `Bến xe ${origin}`],
        dName: [sql.NVarChar(150), `Bến xe ${destination}`],
        min: [sql.Int, durationMinutes || 0],
      },
      tx,
    );
    return rows[0];
  });
  res.status(201).json(toRouteDto(route));
});

router.patch('/routes/:id', async (req, res) => {
  const id = v.int(req.params.id, 'Mã tuyến', { min: 1 });
  const isActive = v.bool(req.body.isActive, 'Trạng thái hoạt động', { optional: true });
  const rows = await query(
    `UPDATE dbo.CoachRoutes SET
        Origin = COALESCE(@o, Origin), Destination = COALESCE(@d, Destination),
        DistanceKm = COALESCE(@km, DistanceKm), DurationMinutes = COALESCE(@min, DurationMinutes),
        IsActive = COALESCE(@active, IsActive)
     OUTPUT INSERTED.* WHERE Id = @id`,
    {
      id: [sql.Int, id],
      o: [sql.NVarChar(100), v.str(req.body.origin, 'Điểm đi', { max: 100, optional: true })],
      d: [sql.NVarChar(100), v.str(req.body.destination, 'Điểm đến', { max: 100, optional: true })],
      km: [sql.Int, v.int(req.body.distanceKm, 'Quãng đường', { min: 1, max: 5000, optional: true })],
      min: [sql.Int, v.int(req.body.durationMinutes, 'Thời gian', { min: 1, max: 5000, optional: true })],
      active: [sql.Bit, isActive],
    },
  );
  if (!rows[0]) throw notFound('Không tìm thấy tuyến');
  res.json(toRouteDto(rows[0]));
});

/* -------------------------- Điểm đón / trả -------------------------- */
router.get('/routes/:id/stops', async (req, res) => {
  const routeId = v.int(req.params.id, 'Mã tuyến', { min: 1 });
  res.json(await getRouteStops(routeId, { activeOnly: false }));
});

router.post('/routes/:id/stops', async (req, res) => {
  const routeId = v.int(req.params.id, 'Mã tuyến', { min: 1 });
  const type = req.body.type === 'DROPOFF' ? 'DROPOFF' : req.body.type === 'PICKUP' ? 'PICKUP' : null;
  if (!type) throw badRequest('Loại điểm phải là PICKUP (đón) hoặc DROPOFF (trả)');
  const [route] = await query('SELECT Id FROM dbo.CoachRoutes WHERE Id = @id', { id: [sql.Int, routeId] });
  if (!route) throw notFound('Không tìm thấy tuyến');
  const minutes = v.int(req.body.minutesFromDeparture, 'Số phút từ giờ xuất bến', { min: 0, max: 3000, optional: true }) ?? 0;
  const rows = await query(
    `INSERT INTO dbo.RouteStops (RouteId, StopType, Name, Address, MinutesFromDeparture, SortOrder)
     OUTPUT INSERTED.* VALUES (@r, @type, @name, @addr, @min, @sort)`,
    {
      r: [sql.Int, routeId],
      type: [sql.NVarChar(10), type],
      name: [sql.NVarChar(150), v.str(req.body.name, 'Tên điểm', { max: 150 })],
      addr: [sql.NVarChar(255), v.str(req.body.address, 'Địa chỉ', { max: 255, optional: true })],
      min: [sql.Int, minutes],
      sort: [sql.Int, minutes],
    },
  );
  res.status(201).json(toStopDto(rows[0]));
});

router.patch('/stops/:id', async (req, res) => {
  const id = v.int(req.params.id, 'Mã điểm', { min: 1 });
  const rows = await query(
    `UPDATE dbo.RouteStops SET
        Name = COALESCE(@name, Name), Address = COALESCE(@addr, Address),
        MinutesFromDeparture = COALESCE(@min, MinutesFromDeparture),
        SortOrder = COALESCE(@min, SortOrder),
        IsActive = COALESCE(@active, IsActive)
     OUTPUT INSERTED.* WHERE Id = @id`,
    {
      id: [sql.Int, id],
      name: [sql.NVarChar(150), v.str(req.body.name, 'Tên điểm', { max: 150, optional: true })],
      addr: [sql.NVarChar(255), v.str(req.body.address, 'Địa chỉ', { max: 255, optional: true })],
      min: [sql.Int, v.int(req.body.minutesFromDeparture, 'Số phút', { min: 0, max: 3000, optional: true })],
      active: [sql.Bit, v.bool(req.body.isActive, 'Trạng thái hoạt động', { optional: true })],
    },
  );
  if (!rows[0]) throw notFound('Không tìm thấy điểm đón/trả');
  res.json(toStopDto(rows[0]));
});

/* ---------------------------- Xe khách ---------------------------- */
function toCoachDto(c) {
  return {
    id: c.Id,
    plateNumber: c.PlateNumber,
    coachType: c.CoachType,
    seatLayout: c.SeatLayout,
    totalSeats: c.TotalSeats,
    isActive: c.IsActive,
  };
}

router.get('/coaches', async (_req, res) => {
  const rows = await query('SELECT * FROM dbo.Coaches ORDER BY IsActive DESC, PlateNumber');
  res.json(rows.map(toCoachDto));
});

router.post('/coaches', async (req, res) => {
  const seatLayout = String(req.body.seatLayout || '');
  if (!isValidLayout(seatLayout)) throw badRequest('Kiểu xe phải là SLEEPER, LIMOUSINE hoặc SEATER');
  const totalSeats = v.int(req.body.totalSeats, 'Số chỗ', { min: 1, max: 60 });
  if (seatLayout === 'SLEEPER' && totalSeats % 2 !== 0) {
    throw badRequest('Xe giường nằm 2 tầng phải có số giường chẵn (mỗi tầng bằng nhau)');
  }
  try {
    const rows = await query(
      `INSERT INTO dbo.Coaches (PlateNumber, CoachType, SeatLayout, TotalSeats)
       OUTPUT INSERTED.* VALUES (@p, @t, @l, @s)`,
      {
        p: [sql.NVarChar(20), v.str(req.body.plateNumber, 'Biển số', { min: 5, max: 20 }).toUpperCase()],
        t: [sql.NVarChar(50), v.str(req.body.coachType, 'Tên loại xe', { max: 50 })],
        l: [sql.NVarChar(20), seatLayout],
        s: [sql.Int, totalSeats],
      },
    );
    res.status(201).json(toCoachDto(rows[0]));
  } catch (err) {
    if (isUniqueViolation(err)) throw conflict('Biển số xe đã tồn tại');
    throw err;
  }
});

router.patch('/coaches/:id', async (req, res) => {
  const id = v.int(req.params.id, 'Mã xe', { min: 1 });
  const rows = await query(
    `UPDATE dbo.Coaches SET
        CoachType = COALESCE(@t, CoachType), IsActive = COALESCE(@active, IsActive)
     OUTPUT INSERTED.* WHERE Id = @id`,
    {
      id: [sql.Int, id],
      t: [sql.NVarChar(50), v.str(req.body.coachType, 'Tên loại xe', { max: 50, optional: true })],
      active: [sql.Bit, v.bool(req.body.isActive, 'Trạng thái hoạt động', { optional: true })],
    },
  );
  if (!rows[0]) throw notFound('Không tìm thấy xe');
  res.json(toCoachDto(rows[0]));
});

/* ---------------------------- Chuyến xe ---------------------------- */
router.get('/trips', async (req, res) => {
  const upcomingOnly = req.query.upcoming !== 'false';
  res.json(await listTrips(upcomingOnly ? 't.DepartureTime > DATEADD(DAY, -1, SYSUTCDATETIME())' : '1=1'));
});

router.post('/trips', async (req, res) => {
  const routeId = v.int(req.body.routeId, 'Tuyến', { min: 1 });
  const coachId = v.int(req.body.coachId, 'Xe', { min: 1 });
  const departureTime = v.date(req.body.departureTime, 'Giờ khởi hành');
  const price = v.int(req.body.price, 'Giá vé', { min: 10000, max: 10000000 });
  if (departureTime <= new Date()) throw badRequest('Giờ khởi hành phải ở tương lai');

  const row = await withTransaction(async (tx) => {
    // Khoá xe để hai admin không tạo chuyến trùng giờ đồng thời.
    const [coach] = await query('SELECT Id FROM dbo.Coaches WITH (UPDLOCK) WHERE Id = @id AND IsActive = 1',
      { id: [sql.Int, coachId] }, tx);
    if (!coach) throw badRequest('Xe không tồn tại hoặc đã ngừng hoạt động');
    const [route] = await query('SELECT Id, DurationMinutes FROM dbo.CoachRoutes WHERE Id = @id AND IsActive = 1',
      { id: [sql.Int, routeId] }, tx);
    if (!route) throw badRequest('Tuyến không tồn tại hoặc đã ngừng hoạt động');
    const duration = Math.max(120, route.DurationMinutes || 0);
    if (departureTime <= new Date()) throw badRequest('Giờ khởi hành phải ở tương lai');

    // So khoảng thời gian chiếm dụng xe, ít nhất 120 phút nếu tuyến ngắn/chưa khai báo.
    const [clash] = await query(
      `SELECT TOP 1 t.Id FROM dbo.Trips t JOIN dbo.CoachRoutes r ON r.Id = t.RouteId
        WHERE t.CoachId = @coachId AND t.Status = N'SCHEDULED'
          AND t.DepartureTime < DATEADD(MINUTE, @duration, @time)
          AND DATEADD(MINUTE, CASE WHEN r.DurationMinutes > 120 THEN r.DurationMinutes ELSE 120 END, t.DepartureTime) > @time`,
      { coachId: [sql.Int, coachId], time: [sql.DateTime2, departureTime], duration: [sql.Int, duration] }, tx);
    if (clash) throw conflict('Xe này đã có chuyến khác trùng thời gian hoạt động');

    const [inserted] = await query(
      `INSERT INTO dbo.Trips (RouteId, CoachId, DepartureTime, Price) OUTPUT INSERTED.Id
       VALUES (@routeId, @coachId, @time, @price)`,
      {
        routeId: [sql.Int, routeId], coachId: [sql.Int, coachId],
        time: [sql.DateTime2, departureTime], price: [sql.Decimal(12, 0), price],
      }, tx);
    return inserted;
  });
  res.status(201).json(await getTrip(row.Id));
});

// Huỷ chuyến (không xoá để giữ lịch sử vé).
// Đơn đang chờ thanh toán bị huỷ luôn (để không ai trả tiền cho chuyến đã huỷ),
// khách đã thanh toán nhận thông báo đẩy và được đánh dấu cần hoàn tiền.
router.post('/trips/:id/cancel', async (req, res) => {
  const id = v.int(req.params.id, 'Mã chuyến', { min: 1 });
  const outcome = await withTransaction(async (tx) => {
    const rows = await query(
      `UPDATE dbo.Trips SET Status = N'CANCELLED' OUTPUT INSERTED.Id WHERE Id = @id AND Status = N'SCHEDULED'`,
      { id: [sql.Int, id] },
      tx,
    );
    if (!rows[0]) return null;
    const pending = await query(
      `DECLARE @c TABLE (Id INT);
       UPDATE dbo.Bookings SET Status = N'CANCELLED' OUTPUT INSERTED.Id INTO @c
        WHERE TripId = @id AND Status = N'PENDING';
       DELETE s FROM dbo.BookingSeats s JOIN @c c ON s.BookingId = c.Id;
       SELECT COUNT(*) AS n FROM @c;`,
      { id: [sql.Int, id] },
      tx,
    );
    const [paid] = await query(
      `SELECT COUNT(*) AS n FROM dbo.Bookings WHERE TripId = @id AND Status = N'PAID'`,
      { id: [sql.Int, id] },
      tx,
    );
    await query(`UPDATE p SET RefundReason = N'TRIP_UNAVAILABLE'
      FROM dbo.Payments p JOIN dbo.Bookings b ON b.Id = p.BookingId
      WHERE b.TripId = @id AND p.Status = N'SUCCESS' AND p.RefundReason IS NULL`,
      { id: [sql.Int, id] }, tx);
    return { cancelledPending: pending[0].n, paidBookingsToRefund: paid.n };
  });
  if (!outcome) throw notFound('Không tìm thấy chuyến đang mở bán');
  const trip = await getTrip(id);
  // Chờ gửi xong để admin thấy kết quả ngay; lỗi gửi không làm hỏng việc huỷ chuyến
  const push = await notifications.notifyTripCancelled(trip).catch((err) => ({ error: err.message }));
  res.json({ ...trip, ...outcome, push });
});

/* ---------------------------- Thông báo đẩy ---------------------------- */
function toLogDto(r) {
  return {
    id: r.Id,
    channel: r.Channel,
    audience: r.Audience,
    title: r.Title,
    body: r.Body,
    recipients: r.Recipients,
    sent: r.SentCount,
    failed: r.FailedCount,
    error: r.Error,
    createdByName: r.CreatedByName || null,
    createdAt: r.CreatedAt,
  };
}

// Trạng thái cấu hình 2 kênh + 30 thông báo gần nhất
router.get('/notifications', async (_req, res) => {
  const status = notifications.channelStatus();
  const rows = await query(
    `SELECT TOP 30 n.*, u.FullName AS CreatedByName
       FROM dbo.NotificationLogs n LEFT JOIN dbo.Users u ON u.Id = n.CreatedBy
      ORDER BY n.Id DESC`,
  );
  res.json({
    channels: { fcm: status.fcm.configured, onesignal: status.onesignal.configured },
    logs: rows.map(toLogDto),
  });
});

// Admin gửi thông báo: { channel: FCM|ONESIGNAL, audience: ALL_CUSTOMERS|TRIP_PASSENGERS, tripId?, title, body }
router.post('/notifications', async (req, res) => {
  const channel = Object.values(notifications.CHANNELS).includes(req.body.channel) ? req.body.channel : null;
  if (!channel) throw badRequest('Kênh gửi phải là FCM hoặc ONESIGNAL');
  const audience = ['ALL_CUSTOMERS', 'TRIP_PASSENGERS'].includes(req.body.audience) ? req.body.audience : null;
  if (!audience) throw badRequest('Người nhận phải là ALL_CUSTOMERS hoặc TRIP_PASSENGERS');
  const tripId = audience === 'TRIP_PASSENGERS' ? v.int(req.body.tripId, 'Chuyến xe', { min: 1 }) : null;
  const title = v.str(req.body.title, 'Tiêu đề', { min: 2, max: 100 });
  const body = v.str(req.body.body, 'Nội dung', { min: 2, max: 500 });

  const target = await notifications.resolveAudience(audience, tripId);
  if (!target.userIds.length) {
    throw badRequest(audience === 'TRIP_PASSENGERS' ? 'Chuyến này chưa có hành khách đã thanh toán' : 'Chưa có khách hàng nào');
  }
  // Admin chọn kênh nào thì gửi đúng kênh đó (không tự chuyển kênh) để thấy rõ từng thư viện hoạt động
  const result = await notifications.sendToUsers(
    target.userIds,
    { title, body, data: { type: 'ADMIN_MESSAGE', ...(tripId ? { tripId } : {}) } },
    { channel, fallback: false, audience: target.label, createdBy: req.user.id },
  );
  res.status(result.sent > 0 ? 201 : 200).json(result);
});

/* ---------------------------- Đơn đặt vé ---------------------------- */
router.get('/bookings', async (req, res) => {
  await expireStaleBookings();
  if (req.query.status === 'REFUND') {
    return res.json(await listBookings('EXISTS (SELECT 1 FROM dbo.Payments pr WHERE pr.BookingId = b.Id AND pr.RefundReason IS NOT NULL)'));
  }
  const status = ['PENDING', 'PAID', 'CANCELLED', 'EXPIRED'].includes(req.query.status) ? req.query.status : null;
  res.json(
    status
      ? await listBookings('b.Status = @status', { status: [sql.NVarChar(20), status] })
      : await listBookings(),
  );
});

// Liệt kê từng giao dịch cần đối soát/hoàn tiền thủ công (kể cả thanh toán trùng).
router.get('/refunds', async (req, res) => {
  const bookingId = v.int(req.query.bookingId, 'Mã đơn', { min: 1, optional: true });
  const rows = await query(`SELECT p.Id AS id, p.BookingId AS bookingId, b.Code AS bookingCode,
    p.TxnRef AS txnRef, p.TransactionNo AS transactionNo, p.Amount AS amount, p.RefundReason AS reason,
    p.UpdatedAt AS updatedAt FROM dbo.Payments p JOIN dbo.Bookings b ON b.Id = p.BookingId
    WHERE p.RefundReason IS NOT NULL AND (@bookingId IS NULL OR p.BookingId = @bookingId) ORDER BY p.Id DESC`,
    { bookingId: [sql.Int, bookingId] });
  res.json(rows);
});

/* ---------------------------- Người dùng ---------------------------- */
router.get('/users', async (_req, res) => {
  const rows = await query('SELECT * FROM dbo.Users ORDER BY Role, FullName');
  res.json(rows.map((u) => ({ ...toUserDto(u), isActive: u.IsActive, createdAt: u.CreatedAt })));
});

// Admin tạo tài khoản nhân viên hoặc admin khác
router.post('/users', async (req, res) => {
  const role = [ROLES.ADMIN, ROLES.STAFF, ROLES.CUSTOMER].includes(req.body.role) ? req.body.role : ROLES.STAFF;
  const hash = await bcrypt.hash(v.password(req.body.password, { min: 6 }), 10);
  try {
    const rows = await query(
      `INSERT INTO dbo.Users (FullName, Email, Phone, PasswordHash, Role) OUTPUT INSERTED.*
       VALUES (@n, @e, @p, @h, @r)`,
      {
        n: [sql.NVarChar(100), v.str(req.body.fullName, 'Họ tên', { min: 2, max: 100 })],
        e: [sql.NVarChar(150), v.email(req.body.email)],
        p: [sql.NVarChar(20), v.phone(req.body.phone, { optional: true })],
        h: [sql.NVarChar(200), hash],
        r: [sql.NVarChar(20), role],
      },
    );
    res.status(201).json({ ...toUserDto(rows[0]), isActive: rows[0].IsActive });
  } catch (err) {
    if (isUniqueViolation(err)) throw conflict('Email đã được sử dụng');
    throw err;
  }
});

// Đổi vai trò / khoá tài khoản
router.patch('/users/:id', async (req, res) => {
  const id = v.int(req.params.id, 'Mã người dùng', { min: 1 });
  if (id === req.user.id) throw badRequest('Không thể tự đổi quyền hoặc tự khoá tài khoản của mình');
  const role = req.body.role === undefined ? null : req.body.role;
  if (role !== null && !Object.values(ROLES).includes(role)) throw badRequest('Vai trò không hợp lệ');
  const rows = await query(
    `UPDATE dbo.Users SET Role = COALESCE(@role, Role), IsActive = COALESCE(@active, IsActive)
     OUTPUT INSERTED.* WHERE Id = @id`,
    {
      id: [sql.Int, id],
      role: [sql.NVarChar(20), role],
      active: [sql.Bit, v.bool(req.body.isActive, 'Trạng thái hoạt động', { optional: true })],
    },
  );
  if (!rows[0]) throw notFound('Không tìm thấy người dùng');
  res.json({ ...toUserDto(rows[0]), isActive: rows[0].IsActive });
});

module.exports = router;
