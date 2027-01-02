import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../services/staff_ticket_api.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket_view.dart';

/// Nhân viên nhập mã vé để xác nhận khách lên xe.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({
    super.key,
    this.initialCode,
    this.ticketApi = const StaffTicketApi(),
  });

  final String? initialCode;
  final StaffTicketApi ticketApi;

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  late final TextEditingController _code;
  late final RealtimeWatcher _realtime;
  Booking? _booking;
  bool _loading = false;
  bool _checkingIn = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _code = TextEditingController(text: widget.initialCode ?? '');
    _realtime = RealtimeWatcher((event) {
      final booking = _booking;
      return booking != null && event.affectsBooking(booking.id);
    }, () {
      if (mounted) _refreshLive();
    });
    if (widget.initialCode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _lookup();
      });
    }
  }

  @override
  void dispose() {
    _realtime.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _refreshLive() async {
    final current = _booking;
    if (current == null || _loading || _checkingIn) return;
    try {
      final latest = await widget.ticketApi.lookup(current.code);
      if (!mounted || _loading || _checkingIn || !identical(_booking, current)) return;
      setState(() {
        _booking = latest;
      });
    } catch (_) {
      // Giữ kết quả đang hiển thị; lần đồng bộ/tra cứu sau sẽ thử lại.
    }
  }

  void _clearResult() {
    setState(() {
      _booking = null;
      _error = null;
      _success = null;
    });
  }

  Future<void> _paste() async {
    if (_loading) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || _loading || data?.text == null) return;
    _code.text = data!.text!;
    _clearResult();
    await _lookup();
  }

  Future<void> _lookup() async {
    if (_loading) return;
    String code;
    try {
      code = normalizeTicketCode(_code.text);
    } on FormatException catch (e) {
      setState(() {
        _booking = null;
        _success = null;
        _error = e.message;
      });
      return;
    }
    _code.text = code;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _booking = null;
      _success = null;
      _error = null;
    });
    try {
      final booking = await widget.ticketApi.lookup(code);
      if (!mounted) return;
      setState(() => _booking = booking);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkIn() async {
    final b = _booking;
    if (_loading || b == null || !b.isPaid || b.isTripCancelled || b.checkedInAt != null) return;
    setState(() {
      _loading = true;
      _checkingIn = true;
      _error = null;
      _success = null;
    });
    try {
      final result = await widget.ticketApi.checkIn(b.code);
      if (!mounted) return;
      final message = result.alreadyCheckedIn
          ? 'Vé đã được soát trước đó'
          : 'Đã xác nhận ${result.booking.passengerName} lên xe';
      setState(() {
        _booking = result.booking;
        _success = message;
      });
      showMessage(context, message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException && e.statusCode == 0
          ? 'Chưa xác nhận được kết quả. Hãy tra cứu lại trước khi soát lần nữa.'
          : e.toString());
      // 400/409 có thể do vé vừa đổi trạng thái; sau timeout POST cũng có thể đã commit.
      if (e is ApiException && [0, 400, 409].contains(e.statusCode)) {
        try {
          final current = await widget.ticketApi.lookup(b.code);
          if (!mounted) return;
          setState(() {
            _booking = current;
            if (current.checkedInAt != null && current.isPaid && !current.isTripCancelled) {
              _error = null;
              _success = 'Vé đã được xác nhận lên xe trên máy chủ';
            }
          });
        } catch (_) {
          // Giữ lỗi xác nhận đầu tiên và cho phép Tra cứu lại.
        }
      }
    } finally {
      if (mounted) setState(() {
        _loading = false;
        _checkingIn = false;
      });
    }
  }

  String? _warning(Booking b) {
    if (b.isTripCancelled) return 'Chuyến xe đã huỷ — không thể soát vé';
    if (!b.isPaid) return 'Vé chưa thanh toán, hết hạn hoặc đã huỷ — không thể soát vé';
    if (b.checkedInAt != null) return null;
    // So theo ngày Việt Nam, ưu tiên giờ thực tế tại điểm đón.
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final dep = (b.pickup?.time ?? b.trip.departureTime).toUtc().add(const Duration(hours: 7));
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
                enabled: !_loading,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Mã vé (ví dụ XK7K2QMA)',
                  prefixIcon: const Icon(Icons.confirmation_number),
                  suffixIcon: IconButton(
                    tooltip: 'Dán mã vé',
                    onPressed: _loading ? null : _paste,
                    icon: const Icon(Icons.content_paste),
                  ),
                ),
                onChanged: (_) => _clearResult(),
                onSubmitted: (_) => _lookup(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _loading ? null : _lookup, child: const Text('Tra cứu')),
          ],
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Card(
            color: Colors.red.shade50,
            child: ListTile(
              leading: const Icon(Icons.error_outline, color: Colors.red),
              title: Text(_error!, style: const TextStyle(color: Colors.red)),
              trailing: !_loading ? TextButton(onPressed: _lookup, child: const Text('Tra cứu lại')) : null,
            ),
          ),
        if (_loading && b == null) const LoadingView(),
        if (b != null) ...[
          if (warning != null)
            Card(
              color: b.isPaid && !b.isTripCancelled ? Colors.amber.shade50 : Colors.red.shade50,
              child: ListTile(
                leading: Icon(Icons.warning_amber, color: b.isPaid && !b.isTripCancelled ? Colors.amber.shade800 : Colors.red),
                title: Text(warning),
              ),
            ),
          // Nút ở trên thẻ chi tiết để không phải cuộn xuống dưới vé.
          if (b.isPaid && !b.isTripCancelled && b.checkedInAt == null)
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.green),
                onPressed: _loading ? null : _checkIn,
                icon: _checkingIn
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.how_to_reg),
                label: Text(_checkingIn ? 'Đang xác nhận...' : 'Xác nhận khách lên xe'),
              ),
            ),
          if (b.checkedInAt != null && b.isPaid && !b.isTripCancelled)
            Card(
              color: Colors.green.shade50,
              child: ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: Text(_success ?? 'Đã lên xe', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Đã lên xe · ${formatDateTime(b.checkedInAt!)}'
                    '${b.checkedInByName != null ? ' · ${b.checkedInByName}' : ''}'),
              ),
            ),
          const SizedBox(height: 12),
          TicketView(booking: b, showQr: false),
        ],
      ],
    );
  }
}
