import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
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

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Booking> _load() async {
    final data = await ApiClient.instance.get('/bookings/${widget.bookingId}');
    return Booking.fromJson(data as Map<String, dynamic>);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết vé')),
      body: FutureBuilder<Booking>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(message: snap.error.toString(), onRetry: () => setState(() => _future = _load()));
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
