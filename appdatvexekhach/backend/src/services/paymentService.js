const { sql, query, withTransaction, isUniqueViolation } = require('../db');
const config = require('../config');
const vnpay = require('../utils/vnpay');

/**
 * Xử lý kết quả VNPAY gửi về (dùng chung cho Return URL và IPN).
 * Idempotent: gọi nhiều lần với cùng một giao dịch chỉ cập nhật một lần.
 *
 * @returns {{rspCode:string, message:string, success:boolean, bookingId:number|null}}
 *   rspCode theo đặc tả IPN của VNPAY: 00 xác nhận thành công, 01 không tìm thấy đơn,
 *   02 đơn đã được xác nhận trước đó, 04 sai số tiền, 97 sai chữ ký, 99 lỗi khác.
 */
async function applyVnpayResult(q, source) {
  if (!vnpay.verifySignature(q, config.vnpay.hashSecret)) {
    return { rspCode: '97', message: 'Invalid signature', success: false, bookingId: null };
  }

  const txnRef = String(q.vnp_TxnRef || '');
  const rows = await query('SELECT * FROM dbo.Payments WHERE TxnRef = @txnRef', {
    txnRef: [sql.NVarChar(50), txnRef],
  });
  const payment = rows[0];
  if (!payment) {
    return { rspCode: '01', message: 'Order not found', success: false, bookingId: null };
  }

  const paidAmount = Number(q.vnp_Amount) / 100;
  if (paidAmount !== Number(payment.Amount)) {
    return { rspCode: '04', message: 'Invalid amount', success: false, bookingId: payment.BookingId };
  }

  if (payment.Status !== 'PENDING') {
    return {
      rspCode: '02',
      message: 'Order already confirmed',
      success: payment.Status === 'SUCCESS',
      bookingId: payment.BookingId,
    };
  }

  const success = q.vnp_ResponseCode === '00' && q.vnp_TransactionStatus === '00';

  return withTransaction(async (tx) => {
    // Chỉ cập nhật nếu vẫn PENDING -> an toàn khi Return và IPN đến cùng lúc
    const updated = await query(
      `UPDATE dbo.Payments
          SET Status = @status, ResponseCode = @responseCode, TransactionStatus = @transactionStatus,
              TransactionNo = @transactionNo, BankCode = @bankCode, PayDate = @payDate,
              Source = @source, UpdatedAt = SYSUTCDATETIME()
       OUTPUT INSERTED.Id
        WHERE Id = @id AND Status = N'PENDING'`,
      {
        id: [sql.Int, payment.Id],
        status: [sql.NVarChar(20), success ? 'SUCCESS' : 'FAILED'],
        responseCode: [sql.NVarChar(10), q.vnp_ResponseCode || null],
        transactionStatus: [sql.NVarChar(10), q.vnp_TransactionStatus || null],
        transactionNo: [sql.NVarChar(50), q.vnp_TransactionNo || null],
        bankCode: [sql.NVarChar(20), q.vnp_BankCode || null],
        payDate: [sql.NVarChar(20), q.vnp_PayDate || null],
        source: [sql.NVarChar(10), source],
      },
      tx,
    );
    if (updated.length === 0) {
      return { rspCode: '02', message: 'Order already confirmed', success, bookingId: payment.BookingId };
    }

    if (success) {
      const seatKept = await markBookingPaid(payment.BookingId, tx);
      if (!seatKept) {
        return {
          rspCode: '00',
          message: 'Confirm Success',
          success: false,
          needsRefund: true,
          bookingId: payment.BookingId,
        };
      }
    }
    return { rspCode: '00', message: 'Confirm Success', success, bookingId: payment.BookingId };
  });
}

/**
 * Chuyển đơn sang PAID. Nếu đơn vừa hết hạn, thử giữ lại đúng các ghế đó.
 * @returns {Promise<boolean>} false nếu ghế đã bị người khác đặt (cần hoàn tiền)
 */
async function markBookingPaid(bookingId, tx) {
  const rows = await query(
    'SELECT Id, TripId, Status, SeatCodes FROM dbo.Bookings WITH (UPDLOCK) WHERE Id = @id',
    { id: [sql.Int, bookingId] },
    tx,
  );
  const booking = rows[0];
  if (!booking) return false;

  if (booking.Status === 'EXPIRED') {
    const seats = String(booking.SeatCodes).split(',').filter(Boolean);
    try {
      for (const seat of seats) {
        await query(
          'INSERT INTO dbo.BookingSeats (BookingId, TripId, SeatCode) VALUES (@b, @t, @s)',
          { b: [sql.Int, booking.Id], t: [sql.Int, booking.TripId], s: [sql.NVarChar(5), seat] },
          tx,
        );
      }
    } catch (err) {
      if (isUniqueViolation(err)) {
        // Ghế đã có người khác đặt: tiền đã trừ nhưng không giữ được ghế -> cần hoàn tiền thủ công
        await query('DELETE FROM dbo.BookingSeats WHERE BookingId = @id', { id: [sql.Int, booking.Id] }, tx);
        console.warn(`[VNPAY] Đơn ${booking.Id} đã hết hạn và ghế bị người khác đặt, cần hoàn tiền.`);
        return false;
      }
      throw err;
    }
  }

  if (booking.Status === 'PENDING' || booking.Status === 'EXPIRED') {
    await query(
      `UPDATE dbo.Bookings SET Status = N'PAID', PaidAt = SYSUTCDATETIME() WHERE Id = @id`,
      { id: [sql.Int, booking.Id] },
      tx,
    );
  }
  return booking.Status === 'PENDING' || booking.Status === 'EXPIRED' || booking.Status === 'PAID';
}

module.exports = { applyVnpayResult };
