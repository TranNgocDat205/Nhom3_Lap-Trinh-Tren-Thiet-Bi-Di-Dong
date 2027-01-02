import '../models/models.dart';
import 'api_client.dart';

/// Mã in trên vé điện tử cũng chính là chuỗi trong QR, khác mã giao dịch VNPay.
String normalizeTicketCode(String input) {
  final code = input
      .trim()
      .replaceFirst(
        RegExp(r'^(?:mã vé|ma ve|mã đặt vé|booking code|code)\s*[:：]\s*',
            caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'[\s\u200B-\u200D\uFEFF-]'), '')
      .toUpperCase();
  if (!RegExp(r'^[A-Z0-9]{4,20}$').hasMatch(code)) {
    throw const FormatException('Nhập mã vé trên vé điện tử, ví dụ XK7K2QMA');
  }
  return code;
}

class CheckInResult {
  const CheckInResult(this.booking, {required this.alreadyCheckedIn});
  final Booking booking;
  final bool alreadyCheckedIn;
}

/// Cả màn hình soát vé và danh sách hành khách dùng chung API.
class StaffTicketApi {
  const StaffTicketApi();

  Future<Booking> lookup(String input) async {
    final code = normalizeTicketCode(input);
    final data = await ApiClient.instance.get('/staff/tickets/${Uri.encodeComponent(code)}');
    return Booking.fromJson(data as Map<String, dynamic>);
  }

  Future<CheckInResult> checkIn(String input) async {
    final code = normalizeTicketCode(input);
    final data = await ApiClient.instance.post('/staff/tickets/${Uri.encodeComponent(code)}/check-in')
        as Map<String, dynamic>;
    final booking = Booking.fromJson(data);
    if (booking.checkedInAt == null) {
      throw const FormatException('Máy chủ chưa xác nhận soát vé; hãy tra cứu lại');
    }
    return CheckInResult(booking, alreadyCheckedIn: data['alreadyCheckedIn'] == true);
  }
}
