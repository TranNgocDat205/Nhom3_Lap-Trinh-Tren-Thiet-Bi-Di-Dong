// Kiểm thử ranh giới VNPAY/push bằng mock DB + provider, không kết nối dịch vụ thật.
const test = require('node:test');
const assert = require('node:assert/strict');
process.env.VNPAY_HASH_SECRET = 'mock-test-secret-not-credential';
const vnpay = require('../src/utils/vnpay');
const dbPath = require.resolve('../src/db');
const notificationsPath = require.resolve('../src/services/notificationService');
const realtimePath = require.resolve('../src/services/realtimeService');
let state;
const type = () => {};
require.cache[dbPath] = {
  id: dbPath, filename: dbPath, loaded: true,
  exports: {
    sql: { Int: type, NVarChar: type },
    isUniqueViolation: () => false,
    withTransaction: async (fn) => {
      const r = await fn({});
      state.committed = true;
      return r;
    },
    query: async (sql, values, tx) => {
      if (sql.startsWith('SELECT * FROM dbo.Payments')) return [{ ...state.payment }];
      if (sql.startsWith('SELECT t.Status FROM dbo.Trips')) return [{ Status: state.trip }];
      if (sql.includes('UPDATE dbo.Payments') && sql.includes('ResponseCode')) {
        if (state.payment.Status !== 'PENDING') return [];
        state.payment.Status = values.status[1]; return [{ Id: 1 }];
      }
      if (sql.startsWith('SELECT Status, RefundReason')) return [{ ...state.payment }];
      if (sql.startsWith('SELECT Id, TripId, Status')) return [{ ...state.booking }];
      if (sql.startsWith('UPDATE dbo.Payments SET RefundReason')) {
        state.payment.RefundReason = values.reason[1]; return [];
      }
      if (sql.includes('UPDATE dbo.Bookings SET Status')) {
        state.booking.Status = 'PAID'; return [];
      }
      if (sql.includes('INSERT INTO dbo.StaffBookingNotices')) {
        assert.ok(tx);
        assert.equal(state.committed, false);
        assert.equal(state.booking.Status, 'PAID');
        assert.equal(values.bookingId[1], 2);
        assert.match(sql, /u.Role = N'STAFF' AND u.IsActive = 1/);
        state.noticeWrites++;
        return [];
      }
      throw new Error('Truy vấn chưa được mock: ' + sql);
    }
  }
};
require.cache[notificationsPath] = {
  id: notificationsPath, filename: notificationsPath, loaded: true,
  exports: {
    fireAndForget: (promise) => { state.pushPromise = promise; },
    notifyPaymentSuccess: async (id) => {
      assert.equal(state.committed, true, 'không gửi trước COMMIT');
      assert.equal(id, 2);
      state.pushed++;
    }
  }
};
require.cache[realtimePath] = {
  id: realtimePath, filename: realtimePath, loaded: true,
  exports: {
    bookingChanged: (event) => {
      assert.ok(state.committed, 'Realtime chỉ phát sau COMMIT');
      assert.equal(event.bookingId, 2);
      assert.equal(event.tripId, 3);
      assert.equal(event.userId, 99);
      state.realtime++;
    },
    tripChanged: (id) => { assert.ok(state.committed); assert.equal(id, 3); }
  }
};
const { applyVnpayResult } = require('../src/services/paymentService');
function setup(booking = 'PENDING', trip = 'SCHEDULED') {
  state = { payment: { Id: 1, BookingId: 2, Amount: 150000, Status: 'PENDING' },
    booking: { Id: 2, TripId: 3, UserId: 99, SeatCodes: 'A1', Status: booking },
    trip, committed: false, pushed: 0, noticeWrites: 0, realtime: 0, pushPromise: null };
}
function result(code = '00', amount = '15000000') {
  const q = { vnp_TxnRef: 'TEST', vnp_Amount: amount, vnp_ResponseCode: code, vnp_TransactionStatus: code };
  q.vnp_SecureHash = vnpay.hmacSha512(process.env.VNPAY_HASH_SECRET, vnpay.buildQuery(q));
  return q;
}
test('Thông báo đúng một lần sau COMMIT, Return và IPN lặp không gửi lại', async () => {
  setup();
  const first = await applyVnpayResult(result(), 'RETURN');
  await state.pushPromise;
  assert.equal(first.success, true);
  assert.equal(state.booking.Status, 'PAID');
  assert.equal(state.pushed, 1);
  const second = await applyVnpayResult(result(), 'IPN');
  assert.equal(second.rspCode, '02');
  assert.equal(state.pushed, 1);
  assert.equal(state.realtime, 1);
  assert.equal(state.noticeWrites, 1);
});
test('Thanh toán lại vé PAID chỉ đánh dấu đối soát, không gửi push thành công', async () => {
  setup('PAID');
  const r = await applyVnpayResult(result(), 'IPN');
  assert.equal(r.needsRefund, true);
  assert.equal(state.payment.RefundReason, 'DUPLICATE_PAYMENT');
  assert.equal(state.pushed, 0);
  assert.equal(state.realtime, 0);
  assert.equal(state.noticeWrites, 0);
});
test('Chuyến bị huỷ nhận giao dịch thành công nhưng không cấp vé hay push', async () => {
  setup('CANCELLED','CANCELLED');
  const r = await applyVnpayResult(result(), 'RETURN');
  assert.equal(r.needsRefund, true);
  assert.equal(state.payment.RefundReason, 'TRIP_UNAVAILABLE');
  assert.equal(state.booking.Status, 'CANCELLED');
  assert.equal(state.pushed, 0);
  assert.equal(state.realtime, 0);
  assert.equal(state.noticeWrites, 0);
});
test('Giao dịch thất bại hoặc sai số tiền không cấp vé và không gửi push', async () => {
  setup();
  assert.equal((await applyVnpayResult(result('00','1'),'IPN')).rspCode, '04');
  assert.equal(state.payment.Status, 'PENDING');
  const r = await applyVnpayResult(result('24'), 'RETURN');
  assert.equal(r.success, false);
  assert.equal(state.booking.Status, 'PENDING');
  assert.equal(state.pushed, 0);
  assert.equal(state.realtime, 0);
  assert.equal(state.noticeWrites, 0);
});
