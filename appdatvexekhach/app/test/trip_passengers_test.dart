import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xekhach_app/models/models.dart';
import 'package:xekhach_app/screens/staff/trip_passengers_screen.dart';
import 'package:xekhach_app/services/staff_ticket_api.dart';

final _trip = Trip(
  id: 4,
  departureTime: DateTime(2026, 12, 31, 8),
  price: 100000,
  status: 'SCHEDULED',
  route: CoachRoute(id: 1, origin: 'Đà Lạt', destination: 'TP. Hồ Chí Minh'),
  coach: Coach(id: 1, plateNumber: 'TEST', coachType: 'Limousine', seatLayout: 'LIMOUSINE', totalSeats: 9),
  totalSeats: 9,
  availableSeats: 8,
);

Booking _ticket({bool checkedIn = false}) => Booking(
  id: 1,
  code: 'XK7K2QMA',
  passengerName: 'Khách Demo',
  passengerPhone: '0900000000',
  seats: ['A2'],
  totalAmount: 100000,
  status: 'PAID',
  checkedInAt: checkedIn ? DateTime(2026, 12, 31, 7, 30) : null,
  checkedInByName: checkedIn ? 'Nhân viên A' : null,
  trip: BookingTrip(
    departureTime: _trip.departureTime,
    price: _trip.price,
    status: _trip.status,
    origin: _trip.route.origin,
    destination: _trip.route.destination,
    plateNumber: _trip.coach.plateNumber,
    coachType: _trip.coach.coachType,
    seatLayout: _trip.coach.seatLayout,
  ),
);

class _FakeTicketApi extends StaffTicketApi {
  bool confirmed = false;
  int requests = 0;
  @override
  Future<CheckInResult> checkIn(String code) async {
    expect(code, 'XK7K2QMA');
    requests++;
    confirmed = true;
    return CheckInResult(_ticket(checkedIn: true), alreadyCheckedIn: false);
  }

  Future<List<Booking>> load() async => [_ticket(checkedIn: confirmed)];
}

void main() {
  testWidgets('Soát vé trong danh sách tăng số vé đã lên xe mà không lỗi setState', (tester) async {
    final api = _FakeTicketApi();
    await tester.pumpWidget(MaterialApp(home: TripPassengersScreen(
      trip: _trip,
      ticketApi: api,
      loadPassengers: api.load,
    )));
    await tester.pumpAndSettle();
    expect(find.text('Đã lên xe: 0/1 vé'), findsOneWidget);

    await tester.tap(find.text('Soát'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đồng ý'));
    await tester.pumpAndSettle();

    expect(api.requests, 1);
    expect(find.text('Đã lên xe: 1/1 vé'), findsOneWidget);
    expect(find.text('Soát'), findsNothing);
    expect(find.textContaining('setState() callback argument returned a Future'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tải lại danh sách hành khách bằng nút refresh không báo Future', (tester) async {
    final api = _FakeTicketApi();
    await tester.pumpWidget(MaterialApp(home: TripPassengersScreen(
      trip: _trip, ticketApi: api, loadPassengers: api.load,
    )));
    await tester.pumpAndSettle();
    api.confirmed = true;
    await tester.tap(find.byTooltip('Tải lại hành khách'));
    await tester.pumpAndSettle();

    expect(find.text('Đã lên xe: 1/1 vé'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
