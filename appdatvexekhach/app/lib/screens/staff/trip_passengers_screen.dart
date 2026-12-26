import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../utils/format.dart';
import '../../utils/seat_layout.dart';
import '../../widgets/common.dart';

/// Danh sách hành khách đã thanh toán của một chuyến; nhân viên bấm để soát vé.
class TripPassengersScreen extends StatefulWidget {
  const TripPassengersScreen({super.key, required this.trip});

  final Trip trip;

  @override
  State<TripPassengersScreen> createState() => _TripPassengersScreenState();
}

class _TripPassengersScreenState extends State<TripPassengersScreen> {
  late Future<List<Booking>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Booking>> _load() async {
    final data = await ApiClient.instance.get('/staff/trips/${widget.trip.id}/passengers') as List;
    return data.map((e) => Booking.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> _checkIn(Booking b) async {
    if (!await confirmDialog(context, 'Xác nhận lên xe', '${b.passengerName} · ${describeSeats(b.seats, b.trip.seatLayout)}')) return;
    try {
      await ApiClient.instance.post('/staff/tickets/${b.code}/check-in');
      if (!mounted) return;
      showMessage(context, 'Đã soát vé ${b.code}');
      setState(() => _future = _load());
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.trip;
    return Scaffold(
      appBar: AppBar(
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
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(message: snap.error.toString(), onRetry: () => setState(() => _future = _load()));
          }
          final list = snap.data!;
          if (list.isEmpty) return const EmptyView(icon: Icons.people_outline, message: 'Chưa có hành khách');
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
                          : FilledButton.tonal(onPressed: () => _checkIn(b), child: const Text('Soát')),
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
