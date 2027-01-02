import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../utils/format.dart';
import '../../utils/seat_layout.dart';
import '../../widgets/common.dart';
import 'ticket_detail_screen.dart';

class MyTicketsScreen extends StatefulWidget {
  const MyTicketsScreen({super.key});

  @override
  State<MyTicketsScreen> createState() => _MyTicketsScreenState();
}

class _MyTicketsScreenState extends State<MyTicketsScreen> {
  late Future<List<Booking>> _future;

  late final RealtimeWatcher _realtime;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _realtime = RealtimeWatcher((e) => e.changesBookings, () {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<List<Booking>> _load() async {
    final data = await ApiClient.instance.get('/bookings/my') as List;
    return data.map((e) => Booking.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final f = _load();
    setState(() {
      _future = f;
    });
    try {
      await f;
    } catch (_) {
      // FutureBuilder hiển thị lỗi tải dữ liệu.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Booking>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
        if (snap.hasError) return ErrorView(message: snap.error.toString(), onRetry: _refresh);
        final list = snap.data!;
        if (list.isEmpty) {
          return const EmptyView(icon: Icons.confirmation_number_outlined, message: 'Bạn chưa đặt vé nào');
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final b = list[i];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  title: Text('${b.trip.origin} → ${b.trip.destination}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    '${formatTime(b.trip.departureTime)} ${formatDate(b.trip.departureTime)}\n'
                    'Mã vé ${b.code} · ${describeSeats(b.seats, b.trip.seatLayout)} · ${formatVnd(b.totalAmount)}',
                  ),
                  isThreeLine: true,
                  trailing: BookingStatusChip(booking: b),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => TicketDetailScreen(bookingId: b.id)),
                    );
                    if (mounted) _refresh();
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }
}
