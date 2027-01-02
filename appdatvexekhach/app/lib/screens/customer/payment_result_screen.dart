import 'package:material_ui/material_ui.dart';
import 'package:vnpay_payment_flutter/vnpay_payment_flutter.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket_view.dart';
import 'payment_screen.dart';

/// Kết quả thanh toán: lấy trạng thái THẬT từ backend (đã kiểm tra chữ ký VNPAY),
/// không tin tham số trên deep link.
class PaymentResultScreen extends StatefulWidget {
  const PaymentResultScreen({super.key, required this.bookingId, this.responseCode});

  final int bookingId;

  /// vnp_ResponseCode do trang kết quả chuyển qua deep link (chỉ dùng để hiển thị lý do).
  final String? responseCode;

  @override
  State<PaymentResultScreen> createState() => _PaymentResultScreenState();
}

class _PaymentResultScreenState extends State<PaymentResultScreen> {
  Booking? _booking;
  String? _error;
  bool _announced = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await ApiClient.instance.get('/bookings/${widget.bookingId}');
      final b = Booking.fromJson(data as Map<String, dynamic>);
      if (!mounted) return;
      setState(() => _booking = b);
      if (b.isPaid && !b.isTripCancelled && !_announced) {
        _announced = true;
        _showSuccessDialog(b);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _showSuccessDialog(Booking b) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 56),
        title: const Text('Đặt vé thành công!'),
        content: Text(
          'Bạn đã thanh toán thành công vé ${b.trip.origin} → ${b.trip.destination}.\n'
          'Mã vé của bạn: ${b.code}',
          textAlign: TextAlign.center,
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Xem vé'))],
      ),
    );
  }

  /// Lý do thất bại theo bảng mã của thư viện vnpay_payment_flutter.
  String _failureReason() {
    final code = widget.responseCode ?? _booking?.payment?.responseCode;
    if (code == null || code.isEmpty) return 'Chưa nhận được thanh toán cho đơn này.';
    try {
      final rc = VNPayResponseCode.getByCode(code);
      return '${rc.message} (mã $code)';
    } catch (_) {
      return 'Mã lỗi $code';
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _booking;
    return Scaffold(
      appBar: AppBar(title: const Text('Kết quả thanh toán'), automaticallyImplyLeading: false),
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : b == null
              ? const LoadingView()
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _ResultHeader(
                      success: b.isPaid && !b.isTripCancelled,
                      reason: b.isTripCancelled ? 'Chuyến đã huỷ. Liên hệ nhà xe để được hỗ trợ.'
                        : (b.isPaid ? null : b.refundCount > 0 ? 'Giao dịch cần đối soát, vui lòng liên hệ nhà xe.' : _failureReason()),
                    ),
                    const SizedBox(height: 16),
                    TicketView(booking: b),
                    const SizedBox(height: 16),
                    if (!b.isPaid && b.canPay)
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => PaymentScreen(booking: b, openGatewayOnStart: true)),
                        ),
                        icon: const Icon(Icons.replay),
                        label: const Text('Thanh toán lại'),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                      child: const Text('Về trang chủ'),
                    ),
                  ],
                ),
    );
  }
}

class _ResultHeader extends StatelessWidget {
  const _ResultHeader({required this.success, this.reason});

  final bool success;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final color = success ? Colors.green : Colors.red;
    return Column(
      children: [
        Icon(success ? Icons.check_circle : Icons.cancel, color: color, size: 80),
        const SizedBox(height: 8),
        Text(
          success ? 'Thanh toán thành công' : 'Thanh toán chưa thành công',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: color, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          success ? 'Vé điện tử của bạn đã sẵn sàng.' : reason ?? '',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
