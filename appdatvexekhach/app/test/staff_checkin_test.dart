import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xekhach_app/models/models.dart';
import 'package:xekhach_app/screens/staff/check_in_screen.dart';
import 'package:xekhach_app/services/api_client.dart';
import 'package:xekhach_app/services/staff_ticket_api.dart';

Booking _booking({bool checkedIn = false, bool paid = true}) => Booking.fromJson({
      'id': 1,
      'code': 'XK7K2QMA',
      'passengerName': 'Khách Demo',
      'passengerPhone': '0900000000',
      'seats': ['A2'],
      'totalAmount': 100000,
      'status': paid ? 'PAID' : 'PENDING',
      'checkedInAt': checkedIn ? '2026-12-30T07:50:00Z' : null,
      'checkedInByName': checkedIn ? 'Nhân viên A' : null,
      'trip': {
        'departureTime': '2026-12-30T08:00:00Z',
        'price': 100000,
        'status': 'SCHEDULED',
        'origin': 'Hà Nội',
        'destination': 'Hải Phòng',
        'plateNumber': 'TEST',
        'coachType': 'Limousine',
        'seatLayout': 'LIMOUSINE',
      },
    });

class _FakeApi extends StaffTicketApi {
  _FakeApi({this.timeoutAfterCommit = false, this.paid = true});
  final bool timeoutAfterCommit;
  final bool paid;
  bool checkedIn = false;
  int calls = 0;
  @override
  Future<Booking> lookup(String code) async {
    expect(code, 'XK7K2QMA');
    return _booking(checkedIn: checkedIn, paid: paid);
  }

  @override
  Future<CheckInResult> checkIn(String code) async {
    expect(code, 'XK7K2QMA');
    calls++;
    checkedIn = true;
    if (timeoutAfterCommit) throw ApiException(0, 'Timeout');
    return CheckInResult(_booking(checkedIn: true), alreadyCheckedIn: false);
  }
}

Future<void> _open(WidgetTester tester, StaffTicketApi api) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: CheckInScreen(initialCode: 'xk7k2qma', ticketApi: api)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('Chuẩn hóa mã vé từ bản sao', () {
    expect(normalizeTicketCode(' Mã vé: xk7k-2qma '), 'XK7K2QMA');
    expect(() => normalizeTicketCode('https://example.test/'), throwsFormatException);
  });

  testWidgets('Nút xác nhận cập nhật Đã lên xe và không soát lần hai', (tester) async {
    final api = _FakeApi();
    await _open(tester, api);
    final button = find.text('Xác nhận khách lên xe');
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(api.calls, 1);
    expect(button, findsNothing);
    expect(find.textContaining('Đã lên xe'), findsWidgets);
  });

  testWidgets('Mất phản hồi sau khi commit: tra cứu lại và hiển thị kết quả thật', (tester) async {
    final api = _FakeApi(timeoutAfterCommit: true);
    await _open(tester, api);
    await tester.tap(find.text('Xác nhận khách lên xe'));
    await tester.pumpAndSettle();
    expect(api.calls, 1);
    expect(find.text('Vé đã được xác nhận lên xe trên máy chủ'), findsOneWidget);
    expect(find.text('Xác nhận khách lên xe'), findsNothing);
  });

  testWidgets('Sửa mã đang nhập xóa kết quả cũ; không thể soát nhầm vé', (tester) async {
    final api = _FakeApi();
    await _open(tester, api);
    expect(find.text('Xác nhận khách lên xe'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'XKAAAAAA');
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận khách lên xe'), findsNothing);
    expect(api.calls, 0);
  });

  testWidgets('Vé chưa thanh toán không có nút xác nhận', (tester) async {
    final api = _FakeApi(paid: false);
    await _open(tester, api);
    expect(find.text('Xác nhận khách lên xe'), findsNothing);
    expect(find.textContaining('Vé chưa thanh toán'), findsOneWidget);
    expect(api.calls, 0);
  });
}
