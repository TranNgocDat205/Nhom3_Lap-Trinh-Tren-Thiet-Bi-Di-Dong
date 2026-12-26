const express = require('express');
const bcrypt = require('bcryptjs');
const { sql, query, withTransaction, isUniqueViolation } = require('../db');
const { authenticate, authorize, ROLES } = require('../middleware/auth');
const { listTrips, getTrip, getRouteStops, toStopDto } = require('../services/tripService');
const { isValidLayout } = require('../utils/seatLayout');
const { listBookings, expireStaleBookings } = require('../services/bookingService');
const { toUserDto } = require('./auth');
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
     WHERE Status = N'PAID' AND PaidAt >= DATEADD(DAY, -7, SYSUTCDATETIME())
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
  const isActive = req.body.isActive === undefined ? null : Boolean(req.body.isActive);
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
        IsActive = COALESCE(@active, IsActive)
     OUTPUT INSERTED.* WHERE Id = @id`,
    {
      id: [sql.Int, id],
      name: [sql.NVarChar(150), v.str(req.body.name, 'Tên điểm', { max: 150, optional: true })],
      addr: [sql.NVarChar(255), v.str(req.body.address, 'Địa chỉ', { max: 255, optional: true })],
      min: [sql.Int, v.int(req.body.minutesFromDeparture, 'Số phút', { min: 0, max: 3000, optional: true })],
      active: [sql.Bit, req.body.isActive === undefined ? null : Boolean(req.body.isActive)],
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
      active: [sql.Bit, req.body.isActive === undefined ? null : Boolean(req.body.isActive)],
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

  const [route] = await query('SELECT Id FROM dbo.CoachRoutes WHERE Id = @id AND IsActive = 1', { id: [sql.Int, routeId] });
  if (!route) throw badRequest('Tuyến không tồn tại hoặc đã ngừng hoạt động');
  const [coach] = await query('SELECT Id FROM dbo.Coaches WHERE Id = @id AND IsActive = 1', { id: [sql.Int, coachId] });
  if (!coach) throw badRequest('Xe không tồn tại hoặc đã ngừng hoạt động');

  // Một xe không chạy 2 chuyến cách nhau dưới 2 tiếng
  const [clash] = await query(
    `SELECT TOP 1 Id FROM dbo.Trips
      WHERE CoachId = @coachId AND Status = N'SCHEDULED'
        AND ABS(DATEDIFF(MINUTE, DepartureTime, @time)) < 120`,
    { coachId: [sql.Int, coachId], time: [sql.DateTime2, departureTime] },
  );
  if (clash) throw conflict('Xe này đã có chuyến khác gần giờ khởi hành này');

  const [row] = await query(
    `INSERT INTO dbo.Trips (RouteId, CoachId, DepartureTime, Price) OUTPUT INSERTED.Id
     VALUES (@routeId, @coachId, @time, @price)`,
    {
      routeId: [sql.Int, routeId],
      coachId: [sql.Int, coachId],
      time: [sql.DateTime2, departureTime],
      price: [sql.Decimal(12, 0), price],
    },
  );
  res.status(201).json(await getTrip(row.Id));
});

// Huỷ chuyến (không xoá để giữ lịch sử vé)
router.post('/trips/:id/cancel', async (req, res) => {
  const id = v.int(req.params.id, 'Mã chuyến', { min: 1 });
  const [paid] = await query(
    `SELECT COUNT(*) AS n FROM dbo.Bookings WHERE TripId = @id AND Status = N'PAID'`,
    { id: [sql.Int, id] },
  );
  const rows = await query(
    `UPDATE dbo.Trips SET Status = N'CANCELLED' OUTPUT INSERTED.Id WHERE Id = @id AND Status = N'SCHEDULED'`,
    { id: [sql.Int, id] },
  );
  if (!rows[0]) throw notFound('Không tìm thấy chuyến đang mở bán');
  res.json({ ...(await getTrip(id)), paidBookingsToRefund: paid.n });
});

/* ---------------------------- Đơn đặt vé ---------------------------- */
router.get('/bookings', async (req, res) => {
  await expireStaleBookings();
  const status = ['PENDING', 'PAID', 'CANCELLED', 'EXPIRED'].includes(req.query.status) ? req.query.status : null;
  res.json(
    status
      ? await listBookings('b.Status = @status', { status: [sql.NVarChar(20), status] })
      : await listBookings(),
  );
});

/* ---------------------------- Người dùng ---------------------------- */
router.get('/users', async (_req, res) => {
  const rows = await query('SELECT * FROM dbo.Users ORDER BY Role, FullName');
  res.json(rows.map((u) => ({ ...toUserDto(u), isActive: u.IsActive, createdAt: u.CreatedAt })));
});

// Admin tạo tài khoản nhân viên hoặc admin khác
router.post('/users', async (req, res) => {
  const role = [ROLES.ADMIN, ROLES.STAFF, ROLES.CUSTOMER].includes(req.body.role) ? req.body.role : ROLES.STAFF;
  const hash = await bcrypt.hash(v.str(req.body.password, 'Mật khẩu', { min: 6, max: 100 }), 10);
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
      active: [sql.Bit, req.body.isActive === undefined ? null : Boolean(req.body.isActive)],
    },
  );
  if (!rows[0]) throw notFound('Không tìm thấy người dùng');
  res.json({ ...toUserDto(rows[0]), isActive: rows[0].IsActive });
});

module.exports = router;
