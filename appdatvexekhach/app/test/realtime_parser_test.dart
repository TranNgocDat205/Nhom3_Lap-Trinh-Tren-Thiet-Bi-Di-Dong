import 'package:flutter_test/flutter_test.dart';
import 'package:xekhach_app/services/realtime_service.dart';
import 'package:xekhach_app/services/staff_inbox.dart';

void main() {
  test('SSE sync làm mới mọi màn hình', () {
    final event = RealtimeEvent.parse('data: {"type":"sync"}')!;
    expect(event.changesBookings, isTrue);
    expect(event.changesTrips, isTrue);
    expect(event.changesInbox, isTrue);
    expect(event.affectsTrip(4), isTrue);
    expect(event.affectsBooking(99), isTrue);
  });

  test('Chỉ tải lại vé và chuyến đúng ID', () {
    final event = RealtimeEvent.parse(
      'data: {"type":"booking","tripId":4,"bookingId":7}',
    )!;
    expect(event.affectsTrip(4), isTrue);
    expect(event.affectsTrip(5), isFalse);
    expect(event.affectsBooking(7), isTrue);
    expect(event.affectsBooking(8), isFalse);
    expect(event.changesInbox, isTrue);
  });

  test('Bỏ qua heartbeat, dữ liệu lỗi và sự kiện không hỗ trợ', () {
    expect(RealtimeEvent.parse(': heartbeat'), isNull);
    expect(RealtimeEvent.parse('data: not json'), isNull);
    expect(RealtimeEvent.parse('data: {"type":"invalid"}'), isNull);
    expect(RealtimeEvent.parse('data: {"type":"trip","tripId":"bad"}'), isNull);
  });

  test('Hộp thư đọc đúng trạng thái chưa đọc và đã đọc', () {
    final json = <String, dynamic>{
      'bookingId': 5,
      'code': 'XKDEMO5',
      'route': 'Đà Lạt → TP. Hồ Chí Minh',
      'seatCount': 2,
      'createdAt': '2027-01-02T07:00:00Z',
      'readAt': null,
    };
    final notice = StaffNotice.fromJson(json);
    expect(notice.read, isFalse);
    expect(notice.bookingId, 5);
    expect(notice.seatCount, 2);
    expect(StaffNotice.fromJson({...json, 'readAt': '2027-01-02T07:05:00Z'}).read, isTrue);
  });
}
