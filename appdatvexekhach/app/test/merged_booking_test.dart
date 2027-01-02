import 'package:flutter_test/flutter_test.dart';
import 'package:xekhach_app/models/models.dart';

Map<String, dynamic> bookingJson({
  String tripStatus = 'SCHEDULED',
  int refundCount = 0,
}) => {
  'id': 1,
  'code': 'TEST',
  'passengerName': 'Khách',
  'passengerPhone': '0900000000',
  'seats': ['A1'],
  'totalAmount': 100000,
  'status': 'PENDING',
  'expiresAt': '2099-01-01T00:00:00.000Z',
  'refundCount': refundCount,
  'trip': {
    'departureTime': '2099-01-01T00:00:00.000Z',
    'price': 100000,
    'status': tripStatus,
    'origin': 'A',
    'destination': 'B',
    'plateNumber': 'TEST',
    'coachType': 'Xe',
    'seatLayout': 'SEATER',
  },
};

void main() {
  test('Đơn đang chờ của chuyến hoạt động vẫn thanh toán được', () {
    final b = Booking.fromJson(bookingJson());
    expect(b.canPay, isTrue);
    expect(b.isTripCancelled, isFalse);
  });
  test('Chuyến đã huỷ không thanh toán và đọc được số giao dịch đối soát', () {
    final b = Booking.fromJson(
      bookingJson(tripStatus: 'CANCELLED', refundCount: 2),
    );
    expect(b.isTripCancelled, isTrue);
    expect(b.canPay, isFalse);
    expect(b.refundCount, 2);
  });
  test('Backend cũ không có refundCount vẫn đọc được vé', () {
    final data = bookingJson()..remove('refundCount');
    expect(Booking.fromJson(data).refundCount, 0);
  });
}
