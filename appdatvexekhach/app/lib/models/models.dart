// Các model dữ liệu nhận từ backend.

DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();
int _int(dynamic v) => v == null ? 0 : (v as num).toInt();

class Role {
  static const admin = 'ADMIN';
  static const staff = 'STAFF';
  static const customer = 'CUSTOMER';

  static String label(String role) => switch (role) {
        admin => 'Quản trị viên',
        staff => 'Nhân viên',
        _ => 'Khách hàng',
      };
}

class AppUser {
  AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    this.phone,
    this.isActive = true,
  });

  final int id;
  final String fullName;
  final String email;
  final String? phone;
  final String role;
  final bool isActive;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: _int(j['id']),
        fullName: j['fullName'] as String,
        email: j['email'] as String,
        phone: j['phone'] as String?,
        role: j['role'] as String,
        isActive: j['isActive'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'fullName': fullName, 'email': email, 'phone': phone, 'role': role};
}

class CoachRoute {
  CoachRoute({
    required this.id,
    required this.origin,
    required this.destination,
    this.distanceKm,
    this.durationMinutes,
    this.isActive = true,
  });

  final int id;
  final String origin;
  final String destination;
  final int? distanceKm;
  final int? durationMinutes;
  final bool isActive;

  String get name => '$origin → $destination';

  factory CoachRoute.fromJson(Map<String, dynamic> j) => CoachRoute(
        id: _int(j['id']),
        origin: j['origin'] as String,
        destination: j['destination'] as String,
        distanceKm: (j['distanceKm'] as num?)?.toInt(),
        durationMinutes: (j['durationMinutes'] as num?)?.toInt(),
        isActive: j['isActive'] as bool? ?? true,
      );
}

class SeatLayout {
  static const sleeper = 'SLEEPER';
  static const limousine = 'LIMOUSINE';
  static const seater = 'SEATER';

  static String label(String layout) => switch (layout) {
        sleeper => 'Giường nằm 2 tầng',
        limousine => 'Limousine',
        _ => 'Ghế ngồi',
      };

  /// "Giường" cho xe giường nằm, "Ghế" cho các loại khác.
  static String unit(String? layout) => layout == sleeper ? 'Giường' : 'Ghế';
}

class Coach {
  Coach({
    required this.id,
    required this.plateNumber,
    required this.coachType,
    required this.seatLayout,
    required this.totalSeats,
    this.isActive = true,
  });

  final int id;
  final String plateNumber;
  final String coachType;
  final String seatLayout;
  final int totalSeats;
  final bool isActive;

  factory Coach.fromJson(Map<String, dynamic> j) => Coach(
        id: _int(j['id']),
        plateNumber: j['plateNumber'] as String,
        coachType: j['coachType'] as String,
        seatLayout: j['seatLayout'] as String? ?? SeatLayout.sleeper,
        totalSeats: _int(j['totalSeats']),
        isActive: j['isActive'] as bool? ?? true,
      );
}

/// Điểm đón / điểm trả của tuyến.
class RouteStop {
  RouteStop({
    required this.id,
    required this.type,
    required this.name,
    required this.minutesFromDeparture,
    this.address,
    this.isActive = true,
  });

  static const pickup = 'PICKUP';
  static const dropoff = 'DROPOFF';

  final int id;
  final String type;
  final String name;
  final String? address;
  final int minutesFromDeparture;
  final bool isActive;

  /// Giờ đón/trả dự kiến của một chuyến.
  DateTime timeFor(DateTime departure) => departure.add(Duration(minutes: minutesFromDeparture));

  factory RouteStop.fromJson(Map<String, dynamic> j) => RouteStop(
        id: _int(j['id']),
        type: j['type'] as String,
        name: j['name'] as String,
        address: j['address'] as String?,
        minutesFromDeparture: _int(j['minutesFromDeparture']),
        isActive: j['isActive'] as bool? ?? true,
      );
}

class Trip {
  Trip({
    required this.id,
    required this.departureTime,
    required this.price,
    required this.status,
    required this.route,
    required this.coach,
    required this.totalSeats,
    required this.availableSeats,
    this.bookedSeats = const [],
    this.pickups = const [],
    this.dropoffs = const [],
  });

  final int id;
  final DateTime departureTime;
  final int price;
  final String status;
  final CoachRoute route;
  final Coach coach;
  final int totalSeats;
  final int availableSeats;

  /// Mã chỗ đã có người đặt: "A3", "B10"...
  final List<String> bookedSeats;
  final List<RouteStop> pickups;
  final List<RouteStop> dropoffs;

  DateTime? get arrivalTime => route.durationMinutes == null
      ? null
      : departureTime.add(Duration(minutes: route.durationMinutes!));

  static List<RouteStop> _stops(dynamic v) =>
      ((v as List?) ?? const []).map((e) => RouteStop.fromJson(e as Map<String, dynamic>)).toList();

  factory Trip.fromJson(Map<String, dynamic> j) => Trip(
        id: _int(j['id']),
        departureTime: _date(j['departureTime'])!,
        price: _int(j['price']),
        status: j['status'] as String,
        route: CoachRoute.fromJson(j['route'] as Map<String, dynamic>),
        coach: Coach.fromJson(j['coach'] as Map<String, dynamic>),
        totalSeats: _int(j['totalSeats']),
        availableSeats: _int(j['availableSeats']),
        bookedSeats: ((j['bookedSeats'] as List?) ?? const []).map((e) => e.toString()).toList(),
        pickups: _stops(j['pickups']),
        dropoffs: _stops(j['dropoffs']),
      );
}

class BookingTrip {
  BookingTrip({
    required this.departureTime,
    required this.price,
    required this.status,
    required this.origin,
    required this.destination,
    required this.plateNumber,
    required this.coachType,
    this.seatLayout,
    this.durationMinutes,
  });

  final DateTime departureTime;
  final int price;
  final String status;
  final String origin;
  final String destination;
  final String plateNumber;
  final String coachType;
  final String? seatLayout;
  final int? durationMinutes;

  factory BookingTrip.fromJson(Map<String, dynamic> j) => BookingTrip(
        departureTime: _date(j['departureTime'])!,
        price: _int(j['price']),
        status: j['status'] as String,
        origin: j['origin'] as String,
        destination: j['destination'] as String,
        plateNumber: j['plateNumber'] as String,
        coachType: j['coachType'] as String,
        seatLayout: j['seatLayout'] as String?,
        durationMinutes: (j['durationMinutes'] as num?)?.toInt(),
      );
}

class PaymentInfo {
  PaymentInfo({this.txnRef, this.transactionNo, this.bankCode, this.payDate, this.responseCode});

  final String? txnRef;
  final String? transactionNo;
  final String? bankCode;
  final String? payDate;
  final String? responseCode;

  factory PaymentInfo.fromJson(Map<String, dynamic> j) => PaymentInfo(
        txnRef: j['txnRef'] as String?,
        transactionNo: j['transactionNo'] as String?,
        bankCode: j['bankCode'] as String?,
        payDate: j['payDate'] as String?,
        responseCode: j['responseCode'] as String?,
      );
}

/// Điểm đón/trả đã chọn trên vé, kèm giờ dự kiến.
class StopInfo {
  StopInfo({required this.name, this.address, this.time});

  final String name;
  final String? address;
  final DateTime? time;

  static StopInfo? fromJson(dynamic j) {
    if (j is! Map<String, dynamic>) return null;
    return StopInfo(name: j['name'] as String, address: j['address'] as String?, time: _date(j['time']));
  }
}

class BookingStatus {
  static const pending = 'PENDING';
  static const paid = 'PAID';
  static const cancelled = 'CANCELLED';
  static const expired = 'EXPIRED';
}

class Booking {
  Booking({
    required this.id,
    required this.code,
    required this.passengerName,
    required this.passengerPhone,
    required this.seats,
    required this.totalAmount,
    required this.status,
    required this.trip,
    this.pickup,
    this.dropoff,
    this.expiresAt,
    this.paidAt,
    this.checkedInAt,
    this.checkedInByName,
    this.createdAt,
    this.payment,
    this.userName,
    this.userEmail,
    this.refundCount = 0,
  });

  final int id;
  final String code;
  final String passengerName;
  final String passengerPhone;
  /// Mã chỗ: "A3", "B3"...
  final List<String> seats;
  final int totalAmount;
  final String status;
  final BookingTrip trip;
  final StopInfo? pickup;
  final StopInfo? dropoff;
  final DateTime? expiresAt;
  final DateTime? paidAt;
  final DateTime? checkedInAt;
  final String? checkedInByName;
  final DateTime? createdAt;
  final PaymentInfo? payment;
  final String? userName;
  final String? userEmail;
  final int refundCount;

  bool get isPaid => status == BookingStatus.paid;
  bool get isPending => status == BookingStatus.pending;
  bool get isTripCancelled => trip.status == 'CANCELLED';
  bool get canPay => !isTripCancelled && isPending && (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: _int(j['id']),
        code: j['code'] as String,
        passengerName: j['passengerName'] as String,
        passengerPhone: j['passengerPhone'] as String,
        seats: ((j['seats'] as List?) ?? const []).map((e) => e.toString()).toList(),
        totalAmount: _int(j['totalAmount']),
        status: j['status'] as String,
        trip: BookingTrip.fromJson(j['trip'] as Map<String, dynamic>),
        pickup: StopInfo.fromJson(j['pickup']),
        dropoff: StopInfo.fromJson(j['dropoff']),
        expiresAt: _date(j['expiresAt']),
        paidAt: _date(j['paidAt']),
        checkedInAt: _date(j['checkedInAt']),
        checkedInByName: j['checkedInByName'] as String?,
        createdAt: _date(j['createdAt']),
        payment: j['payment'] == null ? null : PaymentInfo.fromJson(j['payment'] as Map<String, dynamic>),
        userName: j['userName'] as String?,
        userEmail: j['userEmail'] as String?,
        refundCount: _int(j['refundCount']),
      );
}
