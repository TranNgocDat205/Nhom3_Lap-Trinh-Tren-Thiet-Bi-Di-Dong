import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/payment_links.dart';
import '../../services/payment_service.dart';
import '../../utils/format.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket_view.dart';

/// Màn hình chờ thanh toán: mở cổng VNPAY, đếm ngược thời gian giữ ghế,
/// tự kiểm tra kết quả khi khách quay lại app.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.booking, this.openGatewayOnStart = false});

  final Booking booking;
  final bool openGatewayOnStart;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> with WidgetsBindingObserver {
  late Booking _booking;
  bool _opening = false;
  bool _checking = false;
  bool _opened = false;
  Timer? _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
    WidgetsBinding.instance.addObserver(this);
    _remaining = _calcRemaining(); // không gọi setState trong initState
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (widget.openGatewayOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openGateway());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Duration _calcRemaining() {
    final exp = _booking.expiresAt;
    if (exp == null) return Duration.zero;
    final left = exp.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _remaining = _calcRemaining());
    if (_remaining == Duration.zero && _booking.isPending) {
      _timer?.cancel();
      _check(silent: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Khách quay lại app từ trình duyệt -> hỏi server kết quả
    if (state == AppLifecycleState.resumed && _opened) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) _check(silent: true);
      });
    }
  }

  Future<void> _openGateway() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await PaymentService.openGateway(_booking.id);
      _opened = true;
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
      if (e is ApiException && e.statusCode == 400) await _check(silent: true);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final data = await ApiClient.instance.get('/bookings/${_booking.id}');
      final b = Booking.fromJson(data as Map<String, dynamic>);
      if (!mounted) return;
      setState(() => _booking = b);
      if (b.isPaid) {
        PaymentLinks.instance.showResult(b.id);
      } else if (!silent) {
        showMessage(context, b.isPending ? 'Chưa nhận được thanh toán cho đơn này' : 'Đơn đã hết hạn hoặc đã huỷ');
      }
    } catch (e) {
      if (mounted && !silent) showMessage(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _cancel() async {
    if (!await confirmDialog(context, 'Huỷ đặt vé', 'Ghế sẽ được trả lại cho người khác. Bạn chắc chắn?')) return;
    try {
      final data = await ApiClient.instance.post('/bookings/${_booking.id}/cancel');
      if (!mounted) return;
      setState(() => _booking = Booking.fromJson(data as Map<String, dynamic>));
      showMessage(context, 'Đã huỷ đơn đặt vé');
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _booking;
    final mm = _remaining.inMinutes.toString().padLeft(2, '0');
    final ss = (_remaining.inSeconds % 60).toString().padLeft(2, '0');

    return Scaffold(
      appBar: AppBar(title: const Text('Thanh toán')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (b.canPay)
            Card(
              color: Colors.orange.shade50,
              child: ListTile(
                leading: const Icon(Icons.timer_outlined, color: Colors.orange),
                title: Text('Giữ ghế còn $mm:$ss'),
                subtitle: const Text('Vui lòng thanh toán trước khi hết thời gian'),
              ),
            )
          else if (!b.isPaid)
            Card(
              color: Colors.grey.shade200,
              child: const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Đơn đã hết hạn hoặc đã bị huỷ'),
                subtitle: Text('Vui lòng tìm chuyến và đặt lại'),
              ),
            ),
          const SizedBox(height: 8),
          TicketView(booking: b, showQr: false),
          const SizedBox(height: 16),
          if (b.canPay) ...[
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: brandBlue),
                onPressed: _opening ? null : _openGateway,
                icon: _opening
                    ? const SizedBox(
                        width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.account_balance_wallet_outlined),
                label: Text(_opened ? 'Mở lại cổng thanh toán VNPAY' : 'Thanh toán ${formatVnd(b.totalAmount)} qua VNPAY'),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _checking ? null : () => _check(),
              icon: _checking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
              label: const Text('Tôi đã thanh toán - kiểm tra'),
            ),
            TextButton(onPressed: _cancel, child: const Text('Huỷ đặt vé')),
            const SizedBox(height: 8),
            _SandboxCardHint(),
          ] else
            FilledButton(
              onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
              child: const Text('Về trang chủ'),
            ),
        ],
      ),
    );
  }
}

class _SandboxCardHint extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const mono = TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold);
    return Card(
      color: Colors.blue.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Thẻ test VNPAY sandbox', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('Chọn "Thẻ nội địa và tài khoản ngân hàng" → NCB'),
            const SizedBox(height: 4),
            Row(children: const [SizedBox(width: 90, child: Text('Số thẻ')), SelectableText('9704198526191432198', style: mono)]),
            Row(children: const [SizedBox(width: 90, child: Text('Chủ thẻ')), Text('NGUYEN VAN A', style: mono)]),
            Row(children: const [SizedBox(width: 90, child: Text('Ngày PH')), Text('07/15', style: mono)]),
            Row(children: const [SizedBox(width: 90, child: Text('OTP')), Text('123456', style: mono)]),
          ],
        ),
      ),
    );
  }
}
