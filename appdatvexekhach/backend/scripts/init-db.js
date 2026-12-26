/**
 * Tạo database, bảng và dữ liệu mẫu.
 *   npm run db:init           -> tạo nếu chưa có, chỉ thêm dữ liệu mẫu khi bảng Users còn trống
 *   npm run db:init -- --trips -> thêm lịch chuyến cho 7 ngày tới (chạy lại khi dữ liệu mẫu đã cũ)
 */
const fs = require('fs');
const path = require('path');
const bcrypt = require('bcryptjs');
const sql = require('mssql');
const config = require('../src/config');
const { buildConfig } = require('../src/db');

const DB_NAME = config.db.database;

async function ensureDatabase() {
  if (!/^[A-Za-z0-9_]+$/.test(DB_NAME)) throw new Error('DB_NAME chỉ được gồm chữ, số, dấu _');
  const pool = await new sql.ConnectionPool(buildConfig('master')).connect();
  await pool.request().query(`IF DB_ID(N'${DB_NAME}') IS NULL CREATE DATABASE [${DB_NAME}];`);
  await pool.close();
  console.log(`[1/3] Database ${DB_NAME} đã sẵn sàng`);
}

async function runSchema(pool) {
  const text = fs.readFileSync(path.join(__dirname, '..', 'database', 'schema.sql'), 'utf-8');
  const batches = text
    .split(/^\s*GO\s*$/im)
    .map((b) => b.trim())
    .filter((b) => b.replace(/\/\*[\s\S]*?\*\//g, '').replace(/--.*$/gm, '').trim());
  for (const batch of batches) {
    await pool.request().batch(batch);
  }
  console.log(`[2/3] Đã tạo ${batches.length} khối lệnh (bảng, index)`);
}

const USERS = [
  { name: 'Quản trị viên', email: 'admin@xekhach.vn', phone: '0900000001', password: 'Admin@123', role: 'ADMIN' },
  { name: 'Nhân viên soát vé', email: 'staff@xekhach.vn', phone: '0900000002', password: 'Staff@123', role: 'STAFF' },
  { name: 'Nguyễn Văn Khách', email: 'khach@xekhach.vn', phone: '0900000003', password: 'Khach@123', role: 'CUSTOMER' },
];

const ROUTES = [
  ['Hà Nội', 'Hải Phòng', 120, 150, 150000],
  ['Hải Phòng', 'Hà Nội', 120, 150, 150000],
  ['Hà Nội', 'Ninh Bình', 95, 120, 120000],
  ['Ninh Bình', 'Hà Nội', 95, 120, 120000],
  ['Hà Nội', 'Sa Pa', 320, 330, 350000],
  ['Sa Pa', 'Hà Nội', 320, 330, 350000],
  ['TP. Hồ Chí Minh', 'Đà Lạt', 300, 420, 300000],
  ['Đà Lạt', 'TP. Hồ Chí Minh', 300, 420, 300000],
];

// [biển số, tên loại xe, kiểu sơ đồ, số chỗ]
const COACHES = [
  ['29B-123.45', 'Limousine 9 chỗ', 'LIMOUSINE', 9],
  ['29B-678.90', 'Giường nằm 34 chỗ', 'SLEEPER', 34],
  ['29B-246.80', 'Giường nằm 40 chỗ', 'SLEEPER', 40],
  ['51B-135.79', 'Limousine 9 chỗ', 'LIMOUSINE', 9],
  ['51B-864.20', 'Giường nằm 34 chỗ', 'SLEEPER', 34],
  ['24B-111.22', 'Ghế ngồi 29 chỗ', 'SEATER', 29],
];

// Điểm đón (đi) và điểm trả (đến) theo tỉnh/thành: [tên, địa chỉ, số phút cách giờ xuất bến]
const PICKUP_POINTS = {
  'Hà Nội': [
    ['Bến xe Mỹ Đình', '20 Phạm Hùng, Nam Từ Liêm', 0],
    ['Bến xe Giáp Bát', 'Giải Phóng, Hoàng Mai', 25],
    ['Bến xe Gia Lâm', 'Ngô Gia Khảm, Long Biên', 40],
  ],
  'Hải Phòng': [
    ['Bến xe Niệm Nghĩa', 'Trần Nguyên Hãn, Lê Chân', 0],
    ['Bến xe Cầu Rào', 'Phạm Văn Đồng, Dương Kinh', 20],
  ],
  'Ninh Bình': [['Bến xe khách Ninh Bình', 'Lê Đại Hành, TP. Ninh Bình', 0]],
  'Sa Pa': [['Bến xe Sa Pa', 'Điện Biên Phủ, Sa Pa', 0]],
  'TP. Hồ Chí Minh': [
    ['Bến xe Miền Đông mới', 'Xa lộ Hà Nội, TP. Thủ Đức', 0],
    ['Văn phòng Quận 1', 'Phạm Ngũ Lão, Quận 1', 30],
  ],
  'Đà Lạt': [['Bến xe liên tỉnh Đà Lạt', '1 Tô Hiến Thành, Phường 3', 0]],
};
const DROPOFF_POINTS = {
  'Hà Nội': [
    ['Bến xe Gia Lâm', 'Ngô Gia Khảm, Long Biên', -20],
    ['Bến xe Mỹ Đình', '20 Phạm Hùng, Nam Từ Liêm', 0],
    ['Bến xe Giáp Bát', 'Giải Phóng, Hoàng Mai', 0],
  ],
  'Hải Phòng': [
    ['Bến xe Cầu Rào', 'Phạm Văn Đồng, Dương Kinh', -15],
    ['Bến xe Niệm Nghĩa', 'Trần Nguyên Hãn, Lê Chân', 0],
  ],
  'Ninh Bình': [['Bến xe khách Ninh Bình', 'Lê Đại Hành, TP. Ninh Bình', 0]],
  'Sa Pa': [['Bến xe Sa Pa', 'Điện Biên Phủ, Sa Pa', 0]],
  'TP. Hồ Chí Minh': [
    ['Bến xe Miền Đông mới', 'Xa lộ Hà Nội, TP. Thủ Đức', -30],
    ['Văn phòng Quận 1', 'Phạm Ngũ Lão, Quận 1', 0],
  ],
  'Đà Lạt': [['Bến xe liên tỉnh Đà Lạt', '1 Tô Hiến Thành, Phường 3', 0]],
};

async function seedBase(pool) {
  const { recordset } = await pool.request().query('SELECT COUNT(*) AS n FROM dbo.Users');
  if (recordset[0].n > 0) {
    console.log('[3/3] Đã có dữ liệu, bỏ qua tạo dữ liệu mẫu (dùng --trips để thêm lịch chuyến mới)');
    return false;
  }
  for (const u of USERS) {
    await pool
      .request()
      .input('n', sql.NVarChar(100), u.name)
      .input('e', sql.NVarChar(150), u.email)
      .input('p', sql.NVarChar(20), u.phone)
      .input('h', sql.NVarChar(200), await bcrypt.hash(u.password, 10))
      .input('r', sql.NVarChar(20), u.role)
      .query('INSERT INTO dbo.Users (FullName, Email, Phone, PasswordHash, Role) VALUES (@n, @e, @p, @h, @r)');
  }
  for (const [o, d, km, min] of ROUTES) {
    const { recordset } = await pool
      .request()
      .input('o', sql.NVarChar(100), o)
      .input('d', sql.NVarChar(100), d)
      .input('km', sql.Int, km)
      .input('min', sql.Int, min)
      .query(
        'INSERT INTO dbo.CoachRoutes (Origin, Destination, DistanceKm, DurationMinutes) OUTPUT INSERTED.Id VALUES (@o, @d, @km, @min)',
      );
    const routeId = recordset[0].Id;
    const stops = [
      ...(PICKUP_POINTS[o] || [[`Bến xe ${o}`, null, 0]]).map(([name, addr, offset]) => ['PICKUP', name, addr, offset]),
      // Điểm trả: tính từ giờ đến dự kiến (thời gian chạy + độ lệch)
      ...(DROPOFF_POINTS[d] || [[`Bến xe ${d}`, null, 0]]).map(([name, addr, offset]) => ['DROPOFF', name, addr, min + offset]),
    ];
    for (const [type, name, addr, minutes] of stops) {
      await pool
        .request()
        .input('r', sql.Int, routeId)
        .input('type', sql.NVarChar(10), type)
        .input('name', sql.NVarChar(150), name)
        .input('addr', sql.NVarChar(255), addr)
        .input('min', sql.Int, minutes)
        .query(
          `INSERT INTO dbo.RouteStops (RouteId, StopType, Name, Address, MinutesFromDeparture, SortOrder)
           VALUES (@r, @type, @name, @addr, @min, @min)`,
        );
    }
  }
  for (const [plate, type, layout, seats] of COACHES) {
    await pool
      .request()
      .input('p', sql.NVarChar(20), plate)
      .input('t', sql.NVarChar(50), type)
      .input('l', sql.NVarChar(20), layout)
      .input('s', sql.Int, seats)
      .query('INSERT INTO dbo.Coaches (PlateNumber, CoachType, SeatLayout, TotalSeats) VALUES (@p, @t, @l, @s)');
  }
  console.log('[3/3] Đã tạo tài khoản mẫu, tuyến, điểm đón/trả và xe khách');
  return true;
}

/** Lịch chạy 7 ngày tới: mỗi tuyến 3 chuyến/ngày lúc 07:00, 13:00, 19:00 (giờ VN). */
async function seedTrips(pool) {
  const routes = (await pool.request().query('SELECT Id, Origin, Destination FROM dbo.CoachRoutes WHERE IsActive = 1 ORDER BY Id')).recordset;
  const coaches = (await pool.request().query('SELECT Id, SeatLayout FROM dbo.Coaches WHERE IsActive = 1 ORDER BY Id')).recordset;
  if (!routes.length || !coaches.length) return;

  const priceByRoute = new Map(ROUTES.map(([o, d, , , price]) => [`${o}|${d}`, price]));
  const nowVn = new Date(Date.now() + 7 * 3600 * 1000);
  let count = 0;
  for (let day = 0; day < 7; day++) {
    for (const [ri, route] of routes.entries()) {
      for (const [si, hour] of [7, 13, 19].entries()) {
        const departure = new Date(
          Date.UTC(nowVn.getUTCFullYear(), nowVn.getUTCMonth(), nowVn.getUTCDate() + day, hour - 7, 0, 0),
        );
        if (departure <= new Date()) continue;
        const coach = coaches[(ri * 3 + si) % coaches.length];
        const base = priceByRoute.get(`${route.Origin}|${route.Destination}`) || 150000;
        const price = coach.SeatLayout === 'LIMOUSINE' ? base + 50000 : base;
        const exists = await pool
          .request()
          .input('r', sql.Int, route.Id)
          .input('t', sql.DateTime2, departure)
          .query('SELECT 1 AS x FROM dbo.Trips WHERE RouteId = @r AND DepartureTime = @t');
        if (exists.recordset.length) continue;
        await pool
          .request()
          .input('r', sql.Int, route.Id)
          .input('c', sql.Int, coach.Id)
          .input('t', sql.DateTime2, departure)
          .input('p', sql.Decimal(12, 0), price)
          .query('INSERT INTO dbo.Trips (RouteId, CoachId, DepartureTime, Price) VALUES (@r, @c, @t, @p)');
        count++;
      }
    }
  }
  console.log(`      Đã thêm ${count} chuyến xe cho 7 ngày tới`);
}

async function main() {
  await ensureDatabase();
  const pool = await new sql.ConnectionPool(buildConfig()).connect();
  try {
    await runSchema(pool);
    const fresh = await seedBase(pool);
    if (fresh || process.argv.includes('--trips')) await seedTrips(pool);
    console.log('\nXong. Tài khoản mẫu:');
    for (const u of USERS) console.log(`  ${u.role.padEnd(8)} ${u.email.padEnd(22)} / ${u.password}`);
  } finally {
    await pool.close();
  }
}

main().catch((err) => {
  console.error('\n[LỖI] Không khởi tạo được CSDL:', err.message);
  console.error('Kiểm tra: SQL Server đang chạy, đã bật TCP/IP + SQL Server Authentication, thông tin DB_* trong .env đúng.');
  process.exit(1);
});
