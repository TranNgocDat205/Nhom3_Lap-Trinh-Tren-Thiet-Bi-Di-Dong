import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';

/// Thanh toán VNPAY phía app: chỉ xin URL từ backend rồi mở trình duyệt.
/// Việc ký (HMAC-SHA512 bằng Hash Secret) và kiểm tra chữ ký nằm ở backend.
class PaymentService {
  PaymentService._();

  static const holdNotice =
      'Ghế được giữ 15 phút. Sau khi bấm, trang thanh toán VNPAY sẽ mở ra; '
      'thanh toán xong bạn sẽ được đưa về app và nhận vé điện tử.';

  /// Xin URL thanh toán cho đơn [bookingId].
  static Future<String> createPaymentUrl(int bookingId) async {
    final data = await ApiClient.instance.post('/payments/vnpay/create', {'bookingId': bookingId});
    return (data as Map<String, dynamic>)['paymentUrl'] as String;
  }

  /// Mở cổng thanh toán VNPAY bằng trình duyệt ngoài app
  /// (để trình duyệt có thể mở lại app qua deep link xekhach://).
  static Future<void> openGateway(int bookingId) async {
    final url = await createPaymentUrl(bookingId);
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) throw ApiException(0, 'Không mở được trình duyệt');
  }
}
