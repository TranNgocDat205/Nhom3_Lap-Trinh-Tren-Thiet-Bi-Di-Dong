import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../screens/customer/payment_result_screen.dart';
import 'session.dart';

/// Lắng nghe deep link xekhach://payment-result?status=...&bookingId=...&code=...
/// mà trang kết quả của backend mở ra sau khi VNPAY trả về.
class PaymentLinks {
  PaymentLinks._();

  static final PaymentLinks instance = PaymentLinks._();

  StreamSubscription<Uri>? _sub;
  GlobalKey<NavigatorState>? _navigatorKey;
  int? _lastShownBookingId;
  DateTime? _lastShownAt;

  void start(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
    _sub ??= AppLinks().uriLinkStream.listen(_onLink, onError: (_) {});
  }

  void _onLink(Uri uri) {
    if (uri.scheme != 'xekhach' || uri.host != 'payment-result') return;
    final bookingId = int.tryParse(uri.queryParameters['bookingId'] ?? '');
    if (bookingId == null) return;
    showResult(bookingId, responseCode: uri.queryParameters['code']);
  }

  /// Mở màn hình kết quả. Gọi từ deep link hoặc khi app tự kiểm tra trạng thái.
  /// Bỏ qua nếu vừa mở kết quả của cùng đơn (deep link và kiểm tra trạng thái đến cùng lúc).
  void showResult(int bookingId, {String? responseCode}) {
    final user = Session.instance.user;
    if (user == null || user.role != Role.customer) return;
    final now = DateTime.now();
    if (_lastShownBookingId == bookingId &&
        _lastShownAt != null &&
        now.difference(_lastShownAt!) < const Duration(seconds: 5)) {
      return;
    }
    _lastShownBookingId = bookingId;
    _lastShownAt = now;

    final nav = _navigatorKey?.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => PaymentResultScreen(bookingId: bookingId, responseCode: responseCode),
      ),
      (route) => route.isFirst,
    );
  }
}
