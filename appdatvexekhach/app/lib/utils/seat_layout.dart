import '../models/models.dart';

/// Quy tắc mã chỗ, giống backend (backend/src/utils/seatLayout.js):
///  - SLEEPER   : tầng dưới A1..An, tầng trên B1..Bn (n = tổng / 2), mỗi tầng 3 dãy
///  - LIMOUSINE : A1..An, mỗi hàng 2 ghế + lối đi + 1 ghế
///  - SEATER    : A1..An, mỗi hàng 2 ghế + lối đi + 2 ghế
class SeatLayoutSpec {
  SeatLayoutSpec._(this.floors, this.columns, this.aisleAfter);

  /// Danh sách tầng, mỗi tầng là danh sách mã chỗ theo thứ tự.
  final List<List<String>> floors;

  /// Số chỗ trên một hàng.
  final int columns;

  /// Lối đi nằm sau cột thứ mấy (0 = không có lối đi kiểu ghế ngồi).
  final int aisleAfter;

  factory SeatLayoutSpec.of(String layout, int totalSeats) {
    if (layout == SeatLayout.sleeper) {
      final perFloor = totalSeats ~/ 2;
      return SeatLayoutSpec._(
        [
          [for (var i = 1; i <= perFloor; i++) 'A$i'],
          [for (var i = 1; i <= perFloor; i++) 'B$i'],
        ],
        3, // 3 dãy giường, giữa các dãy có lối đi hẹp
        0,
      );
    }
    final codes = [for (var i = 1; i <= totalSeats; i++) 'A$i'];
    if (layout == SeatLayout.limousine) return SeatLayoutSpec._([codes], 3, 2);
    return SeatLayoutSpec._([codes], 4, 2);
  }
}

/// Sắp xếp A1, A2, ..., A10, B1, ...
int compareSeatCodes(String a, String b) {
  if (a[0] != b[0]) return a.compareTo(b);
  return (int.tryParse(a.substring(1)) ?? 0).compareTo(int.tryParse(b.substring(1)) ?? 0);
}

List<String> sortedSeats(Iterable<String> seats) => seats.toList()..sort(compareSeatCodes);

/// "Giường A3 (tầng dưới), B3 (tầng trên)" hoặc "Ghế A1, A2"
String describeSeats(List<String> seats, String? layout) {
  final sorted = sortedSeats(seats);
  if (layout != SeatLayout.sleeper) return 'Ghế ${sorted.join(', ')}';
  final lower = sorted.where((s) => s.startsWith('A')).toList();
  final upper = sorted.where((s) => s.startsWith('B')).toList();
  final parts = <String>[
    if (lower.isNotEmpty) '${lower.join(', ')} (tầng dưới)',
    if (upper.isNotEmpty) '${upper.join(', ')} (tầng trên)',
  ];
  return 'Giường ${parts.join(' · ')}';
}
