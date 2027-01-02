// Exercise real routes/services with a mock transactional DB; never connect to live SQL.
process.env.JWT_SECRET = 'checkin-test-secret-only-not-a-real-credential';
const test = require('node:test');
const assert = require('node:assert/strict');
const { normalizeBookingCode } = require('../src/utils/bookingCode');
const dbPath = require.resolve('../src/db');
const type = () => {};
let state;
let queue = Promise.resolve();
const users = [
  { Id: 10, Role: 'STAFF', IsActive: true, FullName: 'Nhân viên A' },
  { Id: 11, Role: 'STAFF', IsActive: true, FullName: 'Nhân viên B' },
  { Id: 12, Role: 'CUSTOMER', IsActive: true, FullName: 'Khách' },
  { Id: 13, Role: 'ADMIN', IsActive: true, FullName: 'Admin' },
  { Id: 14, Role: 'STAFF', IsActive: false, FullName: 'Nhân viên khóa' },
].map(u => ({ ...u, Email: 'demo@example.test' }));
function reset(status = 'PAID', trip = 'SCHEDULED') {
  state = {
    booking: { Id: 1, Code: 'XK7K2QMA', UserId: 12, TripId: 4, PassengerName: 'Khách Demo',
      PassengerPhone: '0900000000', SeatCodes: 'A2,A3', SeatCount: 2, TotalAmount: 300000, Status: status,
      CreatedAt: new Date('2026-12-30T01:00:00Z'), ExpiresAt: new Date('2026-12-30T01:15:00Z'),
      PaidAt: status === 'PAID' ? new Date('2026-12-30T01:01:00Z') : null,
      CheckedInAt: null, CheckedInBy: null, DepartureTime: new Date('2026-12-30T08:00:00Z'),
      Price: 150000, TripStatus: trip, Origin: 'Hà Nội', Destination: 'Hải Phòng',
      DurationMinutes: 150, PlateNumber: '29B-000.00', CoachType: 'Limousine', SeatLayout: 'LIMOUSINE',
      PickupId: 1, PickupName: 'Bến xe', PickupAddress: 'Hà Nội', PickupMinutes: 0,
      DropoffId: 2, DropoffName: 'Bến xe đến', DropoffAddress: 'Hải Phòng', DropoffMinutes: 150,
      TxnRef: 'DEMO-VNPAY', TransactionNo: 'TEST123', BankCode: 'NCB', PayDate: '20261230080100',
      ResponseCode: '00', RefundCount: 0, UserName: 'Khách Demo', UserEmail: 'demo@example.test' },
    writes: 0, locks: [], failReadback: false,
  };
  queue = Promise.resolve();
}

require.cache[dbPath] = {
  id: dbPath, filename: dbPath, loaded: true, exports: {
    sql: { Int: type, NVarChar: type, DateTime2: type, MAX: -1 },
    withTransaction: async fn => {
      // Simulate mutually exclusive locks on the same trip/booking.
      const prior = queue;
      let release;
      queue = new Promise(resolve => { release = resolve; });
      await prior;
      const original = { ...state.booking };
      const writes = state.writes;
      try { return await fn({ transaction: true }); }
      catch (err) { state.booking = original; state.writes = writes; throw err; }
      finally { release(); }
    },
    query: async (statement, params = {}, tx) => {
      const b = state.booking;
      if (statement.startsWith('SELECT Id, FullName, Email, Role, IsActive')) {
        return users.filter(u => u.Id === params.id[1]);
      }
      if (statement.startsWith('SELECT Id, TripId FROM dbo.Bookings')) {
        return params.code[1] === b.Code ? [{ Id: b.Id, TripId: b.TripId }] : [];
      }
      if (statement.startsWith('SELECT Status FROM dbo.Trips WITH (UPDLOCK)')) {
        assert.ok(tx?.transaction);
        state.locks.push('trip');
        return [{ Status: b.TripStatus }];
      }
      if (statement.startsWith('SELECT Id, TripId, Status, CheckedInAt FROM dbo.Bookings WITH (UPDLOCK)')) {
        assert.ok(tx?.transaction);
        state.locks.push('booking');
        return params.id[1] === b.Id && params.code[1] === b.Code ? [b] : [];
      }
      if (statement.includes('UPDATE dbo.Bookings SET CheckedInAt')) {
        assert.ok(tx?.transaction);
        assert.match(statement, /OUTPUT INSERTED.Id INTO @checked/);
        assert.match(statement, /CheckedInAt IS NULL AND Status = N'PAID'/);
        assert.equal(params.tripId[1], b.TripId);
        if (b.CheckedInAt || b.Status !== 'PAID') return [];
        state.writes++;
        b.CheckedInAt = new Date('2026-12-30T07:50:00Z');
        b.CheckedInBy = params.staffId[1];
        return [{ Id: b.Id }];
      }
      if (statement.includes('FROM dbo.Bookings b') && statement.includes('b.Code = @code')) {
        if (params.code[1] !== b.Code) return [];
        return [{ ...b, CheckedInByName: users.find(u => u.Id === b.CheckedInBy)?.FullName }];
      }
      if (statement.includes('FROM dbo.Bookings b') && statement.includes('b.Id = @id')) {
        assert.ok(tx?.transaction, 'Read-back phải trong transaction');
        if (state.failReadback) return [];
        return [{ ...b, CheckedInByName: users.find(u => u.Id === b.CheckedInBy)?.FullName }];
      }
      if (statement.includes('b.TripId = @tripId') && statement.includes("b.Status = N'PAID'")) {
        return b.Status === 'PAID' ? [{ ...b, CheckedInByName: users.find(u => u.Id === b.CheckedInBy)?.FullName }] : [];
      }
      throw Error('Unmocked SQL: ' + statement);
    }
  }
};
const app = require('../src/app');
const { signToken } = require('../src/middleware/auth');
let server, base;
test.before(async () => {
  server = app.listen(0);
  await new Promise(resolve => server.once('listening', resolve));
  base = 'http://127.0.0.1:' + server.address().port + '/api/staff';
});
test.after(() => server.close());
function request(userId, path, method = 'GET') {
  const user = users.find(u => u.Id === userId);
  return fetch(base + path, { method, headers: user ? { Authorization: 'Bearer ' + signToken(user) } : {} });
}
const ticket = '/tickets/XK7K2QMA';
const check = ticket + '/check-in';
test('Mã vé chấp nhận chữ thường, khoảng trắng và tiền tố; không nhận URL', () => {
  assert.equal(normalizeBookingCode('  Mã vé: xk7k-2qma  '), 'XK7K2QMA');
  assert.throws(() => normalizeBookingCode('https://sandbox.vnpayment.vn/'), /Nhập mã vé/);
});
test('Tra cứu mã đã chuẩn hoá và soát vé trả DTO mới đầy đủ, đúng nhân viên', async () => {
  reset();
  const before = await request(10, '/tickets/' + encodeURIComponent(' Mã vé: xk7k 2qma '));
  assert.equal(before.status, 200);
  assert.equal((await before.json()).checkedInAt, null);
  const res = await request(10, check, 'POST');
  assert.equal(res.status, 200);
  const data = await res.json();
  assert.equal(data.status, 'PAID');
  assert.equal(data.code, 'XK7K2QMA');
  assert.equal(data.checkedInAt, '2026-12-30T07:50:00.000Z');
  assert.equal(data.checkedInByName, 'Nhân viên A');
  assert.equal(data.alreadyCheckedIn, false);
  assert.equal(state.writes, 1);
  assert.deepEqual(state.locks, ['trip', 'booking']);
  const passengers = await (await request(10, '/trips/4/passengers')).json();
  assert.equal(passengers[0].checkedInAt, data.checkedInAt);
});
test('Bấm lại và hai nhân viên gửi cùng lúc chỉ cập nhật một lần', async () => {
  reset();
  const [r1, r2] = await Promise.all([request(10, check, 'POST'), request(11, check, 'POST')]);
  const results = await Promise.all([r1.json(), r2.json()]);
  assert.equal(r1.status, 200);
  assert.equal(r2.status, 200);
  assert.equal(state.writes, 1);
  assert.equal(results.filter(x => x.alreadyCheckedIn).length, 1);
  assert.equal(results[0].checkedInByName, results[1].checkedInByName);
  const third = await request(11, check, 'POST');
  assert.equal((await third.json()).alreadyCheckedIn, true);
  assert.equal(state.writes, 1);
});
test('Vé PENDING, EXPIRED hoặc CANCELLED không được lên xe', async () => {
  for (const status of ['PENDING', 'EXPIRED', 'CANCELLED']) {
    reset(status);
    const r = await request(10, check, 'POST');
    assert.equal(r.status, 400);
    assert.equal(state.writes, 0);
  }
});
test('Vé đã thanh toán nhưng chuyến hủy không được soát', async () => {
  reset('PAID', 'CANCELLED');
  const r = await request(10, check, 'POST');
  assert.equal(r.status, 400);
  assert.match((await r.json()).message, /Chuyến xe/);
  assert.equal(state.writes, 0);
});
test('Mã sai nhận 404, mã không hợp lệ nhận 400', async () => {
  reset();
  assert.equal((await request(10, '/tickets/XKAAAAAA/check-in', 'POST')).status, 404);
  assert.equal((await request(10, '/tickets/??/check-in', 'POST')).status, 404); // chuỗi query không phải mã
  assert.equal((await request(10, '/tickets/' + encodeURIComponent('A@B') + '/check-in', 'POST')).status, 400);
  assert.equal(state.writes, 0);
});
test('Khách, nhân viên bị khóa hoặc chưa đăng nhập không được soát vé; admin được phép', async () => {
  reset();
  assert.equal((await request(12, check, 'POST')).status, 403);
  assert.equal((await request(14, check, 'POST')).status, 403);
  assert.equal((await request(null, check, 'POST')).status, 401);
  assert.equal(state.writes, 0);
  assert.equal((await request(13, check, 'POST')).status, 200);
  assert.equal(state.booking.CheckedInBy, 13);
});
test('Không đọc được kết quả xác nhận thì rollback để lần sau thử lại an toàn', async () => {
  reset();
  state.failReadback = true;
  const first = await request(10, check, 'POST');
  assert.equal(first.status, 409);
  assert.equal(state.writes, 0);
  assert.equal(state.booking.CheckedInAt, null);
  state.failReadback = false;
  assert.equal((await request(10, check, 'POST')).status, 200);
  assert.equal(state.writes, 1);
});
