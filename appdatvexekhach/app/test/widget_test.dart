import 'package:flutter_test/flutter_test.dart';
import 'package:xekhach_app/models/models.dart';
import 'package:xekhach_app/utils/format.dart';
import 'package:xekhach_app/utils/seat_layout.dart';

void main() {
  test('Định dạng tiền VND', () {
    expect(formatVnd(150000), '150.000đ');
    expect(formatVnd(1200000), '1.200.000đ');
  });

  test('Xe giường nằm 34 chỗ: tầng dưới A1..A17, tầng trên B1..B17', () {
    final spec = SeatLayoutSpec.of(SeatLayout.sleeper, 34);
    expect(spec.floors.length, 2);
    expect(spec.floors[0].first, 'A1');
    expect(spec.floors[0].last, 'A17');
    expect(spec.floors[1].last, 'B17');
  });

  test('Mô tả chỗ đã chọn', () {
    expect(describeSeats(['B3', 'A3'], SeatLayout.sleeper), 'Giường A3 (tầng dưới) · B3 (tầng trên)');
    expect(describeSeats(['A2', 'A10', 'A1'], SeatLayout.limousine), 'Ghế A1, A2, A10');
  });

  test('Đọc vé từ JSON của backend', () {
    final b = Booking.fromJson({
      'id': 1,
      'code': 'XK7K2QMA',
      'passengerName': 'Nguyễn Văn A',
      'passengerPhone': '0900000003',
      'seats': ['A3', 'B3'],
      'totalAmount': 300000,
      'status': 'PAID',
      'trip': {
        'departureTime': '2026-12-23T00:00:00.000Z',
        'price': 150000,
        'status': 'SCHEDULED',
        'origin': 'Hà Nội',
        'destination': 'Hải Phòng',
        'plateNumber': '29B-678.90',
        'coachType': 'Giường nằm 34 chỗ',
        'seatLayout': 'SLEEPER',
        'durationMinutes': 150,
      },
      'pickup': {'name': 'Bến xe Mỹ Đình', 'address': '20 Phạm Hùng', 'time': '2026-12-23T00:00:00.000Z'},
      'dropoff': {'name': 'Bến xe Niệm Nghĩa', 'time': '2026-12-23T02:30:00.000Z'},
    });
    expect(b.isPaid, isTrue);
    expect(b.seats, ['A3', 'B3']);
    expect(b.pickup?.name, 'Bến xe Mỹ Đình');
    expect(b.trip.seatLayout, SeatLayout.sleeper);
  });
}
