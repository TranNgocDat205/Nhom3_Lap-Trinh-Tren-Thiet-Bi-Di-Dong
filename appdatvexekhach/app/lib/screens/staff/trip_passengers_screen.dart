import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../services/staff_ticket_api.dart';
import '../../utils/format.dart';
import '../../utils/seat_layout.dart';
import '../../widgets/common.dart';

/// Danh sách hành khách đã thanh toán của một chuyến; nhân viên bấm để soát vé.
class TripPassengersScreen extends StatefulWidget {
  const TripPassengersScreen({
    super.key,
    required this.trip,
    this.ticketApi = const StaffTicketApi(),
    this.loadPassengers,
  });

  final Trip trip;
  final StaffTicketApi ticketApi;
  final Future<List<Booking>> Function()? loadPassengers;

  @override
  State<TripPassengersScreen> createState() => _TripPassengersScreenState();
}

class _TripPassengersScreenState extends State<TripPassengersScreen> {
  late Future<List<Booking>> _future;
  String? _checkingCode;
  late final RealtimeWatcher _realtime;
  bool _refreshAfterCheckIn = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _realtime = RealtimeWatcher((e) => e.affectsTrip(widget.trip.id), () {
      if (!mounted) return;
      if (_checkingCode != null) {
        _refreshAfterCheckIn = true;
      } else {
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<List<Booking>> _load() async {
    final loader = widget.loadPassengers;
    if (loader != null) return loader();
    final data = await ApiClient.instance.get('/staff/trips/${widget.trip.id}/passengers') as List;
    return data.map((e) => Booking.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
    try { await future; } catch (_) { /* FutureBuilder hiển thị lỗi */ }
  }

  Future<void> _checkIn(Booking b, List<Booking> currentList) async {
    if (_checkingCode != null || !b.isPaid || b.isTripCancelled || b.checkedInAt != null) return;
    setState(() => _checkingCode = b.code);
    try {
      final ok = await confirmDialog(context, 'Xác nhận lên xe',
          '${b.passengerName} · ${describeSeats(b.seats, b.trip.seatLayout)}');
      if (!mounted || !ok) return;
      final result = await widget.ticketApi.checkIn(b.code);
      if (!mounted) return;
      // Cập nhật đúng vé vừa trả về, không cần đợi tải lại toàn bộ danh sách.
      final next = currentList
          .map((item) => item.id == b.id ? result.booking : item)
          .toList();
      final updated = Future<List<Booking>>.value(next);
      setState(() {
        _future = updated;
      });
      showMessage(context, result.alreadyCheckedIn
          ? 'Vé ${b.code} đã được soát trước đó'
          : 'Đã soát vé ${b.code}');
    } catch (e) {
      if (!mounted) return;
      showMessage(context, e is ApiException && e.statusCode == 0
          ? 'Chưa xác nhận được kết quả; đang tải lại danh sách'
          : e.toString(), error: true);
      await _refresh();
    } finally {
      if (mounted) {
        setState(() => _checkingCode = null);
        if (_refreshAfterCheckIn) {
          _refreshAfterCheckIn = false;
          _refresh();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.trip;
    return Scaffold(
      appBar: AppBar(
        actions: [IconButton(onPressed: _checkingCode == null ? _refresh : null, icon: const Icon(Icons.refresh), tooltip: 'Tải lại hành khách')],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.route.name, style: const TextStyle(fontSize: 16)),
            Text('${formatDateTime(t.departureTime)} · ${t.coach.plateNumber}', style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
      body: FutureBuilder<List<Booking>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(message: snap.error.toString(), onRetry: _refresh);
          }
          final list = snap.data!;
          if (list.isEmpty) return const EmptyView(icon: Icons.people_outline, message: 'Chưa có hành khách đã thanh toán');
          final boarded = list.where((b) => b.checkedInAt != null).length;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Đã lên xe: $boarded/${list.length} vé',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final b = list[i];
                    final boardedThis = b.checkedInAt != null;
                    return ListTile(
                      leading: Icon(
                        boardedThis ? Icons.check_circle : Icons.radio_button_unchecked,
                        color: boardedThis ? Colors.green : Colors.grey,
                      ),
                      title: Text('${b.passengerName} · ${b.seats.join(', ')}'),
                      subtitle: Text('${b.code} · ${b.passengerPhone}'
                          '${b.pickup != null ? '\nĐón: ${b.pickup!.name}' : ''}'),
                      isThreeLine: b.pickup != null,
                      trailing: boardedThis
                          ? Text(formatTime(b.checkedInAt!))
                          : b.isTripCancelled || !b.isPaid
                              ? const Text('Không hợp lệ')
                              : FilledButton.tonal(
                                  onPressed: _checkingCode == null ? () => _checkIn(b, list) : null,
                                  child: Text(_checkingCode == b.code ? 'Đang soát...' : 'Soát'),
                                ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
