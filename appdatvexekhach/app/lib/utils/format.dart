/// Định dạng tiền và ngày giờ kiểu Việt Nam (không cần package intl).

String formatVnd(int amount) {
  final digits = amount.abs().toString();
  final buf = StringBuffer(amount < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  buf.write('đ');
  return buf.toString();
}

String _two(int n) => n.toString().padLeft(2, '0');

const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// 22/12/2026
String formatDate(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

/// T3, 22/12/2026
String formatDateWithWeekday(DateTime d) => '${_weekdays[d.weekday - 1]}, ${formatDate(d)}';

/// 07:30
String formatTime(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

/// 07:30 22/12/2026
String formatDateTime(DateTime d) => '${formatTime(d)} ${formatDate(d)}';

/// 2026-12-22 (gửi lên API)
String toApiDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// 2 giờ 30 phút
String formatDuration(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m phút';
  if (m == 0) return '$h giờ';
  return '$h giờ $m phút';
}

