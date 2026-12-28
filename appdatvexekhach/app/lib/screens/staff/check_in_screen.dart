import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket_view.dart';

/// Nhân viên nhập mã vé để kiểm tra và xác nhận khách lên xe.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key, this.initialCode});

  final String? initialCode;

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  late final TextEditingController _code;
  Booking? _booking;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _code = TextEditingController(text: widget.initialCode ?? '');
    if (widget.initialCode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length < 4) {
      showMessage(context, 'Nhập mã vé (ví dụ BX7K2QMA)', error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _booking = null;
    });
    try {
      final data = await ApiClient.instance.get('/staff/tickets/${Uri.encodeComponent(code)}');
      if (!mounted) return;
      setState(() => _booking = Booking.fromJson(data as Map<String, dynamic>));
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkIn() async {
    final b = _booking;
    if (b == null) return;
    setState(() => _loading = true);
    try {
      final data = await ApiClient.instance.post('/staff/tickets/${b.code}/check-in');
      if (!mounted) return;
      setState(() => _booking = Booking.fromJson(data as Map<String, dynamic>));
      showMessage(context, 'Đã xác nhận ${b.passengerName} lên xe');
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _warning(Booking b) {
    if (b.isTripCancelled) return 'Chuyến xe đã huỷ — không thể soát vé';
    if (!b.isPaid) return 'Vé CHƯA THANH TOÁN hoặc đã huỷ — không cho lên xe';
    if (b.checkedInAt != null) return 'Vé đã được soát trước đó';
    final now = DateTime.now();
    final dep = b.trip.departureTime;
    if (dep.year != now.year || dep.month != now.month || dep.day != now.day) {
      return 'Lưu ý: vé này không phải chuyến hôm nay';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final b = _booking;
    final warning = b == null ? null : _warning(b);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Mã vé', prefixIcon: Icon(Icons.confirmation_number)),
                onSubmitted: (_) => _lookup(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _loading ? null : _lookup, child: const Text('Tra cứu')),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading && b == null) const LoadingView(),
        if (b != null) ...[
          if (warning != null)
            Card(
              color: b.isPaid ? Colors.amber.shade50 : Colors.red.shade50,
              child: ListTile(
                leading: Icon(Icons.warning_amber, color: b.isPaid ? Colors.amber.shade800 : Colors.red),
                title: Text(warning),
              ),
            ),
          TicketView(booking: b, showQr: false),
          const SizedBox(height: 12),
          if (b.isPaid && !b.isTripCancelled && b.checkedInAt == null)
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.green),
                onPressed: _loading ? null : _checkIn,
                icon: const Icon(Icons.how_to_reg),
                label: const Text('Xác nhận khách lên xe'),
              ),
            ),
        ],
      ],
    );
  }
}
