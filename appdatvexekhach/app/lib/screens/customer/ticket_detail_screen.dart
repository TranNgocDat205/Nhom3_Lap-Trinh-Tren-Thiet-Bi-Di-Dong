import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket_view.dart';
import 'payment_screen.dart';

class TicketDetailScreen extends StatefulWidget {
  const TicketDetailScreen({super.key, required this.bookingId});

  final int bookingId;

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  late Future<Booking> _future;

  late final RealtimeWatcher _realtime;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _realtime = RealtimeWatcher((e) => e.affectsBooking(widget.bookingId), () {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<Booking> _load() async {
    final data = await ApiClient.instance.get('/bookings/${widget.bookingId}');
    return Booking.fromJson(data as Map<String, dynamic>);
  }

  void _reload() {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết vé')),
      body: FutureBuilder<Booking>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(message: snap.error.toString(), onRetry: _reload);
          }
          final b = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TicketView(booking: b),
              const SizedBox(height: 16),
              if (b.canPay)
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => PaymentScreen(booking: b)),
                  ),
                  icon: const Icon(Icons.payment),
                  label: const Text('Tiếp tục thanh toán'),
                ),
            ],
          );
        },
      ),
    );
  }
}
