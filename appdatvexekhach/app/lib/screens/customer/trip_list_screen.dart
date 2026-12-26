import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../utils/format.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';
import 'seat_selection_screen.dart';

class TripListScreen extends StatefulWidget {
  const TripListScreen({super.key, required this.from, required this.to, required this.date});

  final String from;
  final String to;
  final DateTime date;

  @override
  State<TripListScreen> createState() => _TripListScreenState();
}

class _TripListScreenState extends State<TripListScreen> {
  late Future<List<Trip>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Trip>> _load() async {
    final data = await ApiClient.instance.get('/trips/search', query: {
      'from': widget.from,
      'to': widget.to,
      'date': toApiDate(widget.date),
    }) as List;
    return data.map((e) => Trip.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${widget.from} → ${widget.to}', style: const TextStyle(fontSize: 16)),
            Text(formatDateWithWeekday(widget.date), style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
      body: FutureBuilder<List<Trip>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(message: snap.error.toString(), onRetry: () => setState(() => _future = _load()));
          }
          final trips = snap.data!;
          if (trips.isEmpty) {
            return const EmptyView(icon: Icons.event_busy, message: 'Không còn chuyến nào trong ngày này.\nHãy chọn ngày khác.');
          }
          return RefreshIndicator(
            onRefresh: () async {
              final f = _load();
              setState(() => _future = f);
              await f;
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: trips.length,
              itemBuilder: (_, i) => _TripCard(
                trip: trips[i],
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => SeatSelectionScreen(tripId: trips[i].id)),
                  );
                  if (mounted) setState(() => _future = _load());
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.onTap});

  final Trip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final soldOut = trip.availableSeats <= 0;
    final arrival = trip.arrivalTime;
    return Card(
      child: InkWell(
        onTap: soldOut ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(formatTime(trip.departureTime),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  if (arrival != null) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.arrow_forward, size: 18, color: Colors.grey),
                    ),
                    Text(formatTime(arrival), style: const TextStyle(fontSize: 18)),
                  ],
                  const Spacer(),
                  Text(formatVnd(trip.price),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: brandRed)),
                ],
              ),
              const SizedBox(height: 6),
              if (trip.route.durationMinutes != null)
                Text('Thời gian: ${formatDuration(trip.route.durationMinutes!)}',
                    style: TextStyle(color: Colors.grey.shade700)),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.airline_seat_recline_normal, size: 18, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(child: Text('${trip.coach.coachType} · ${trip.coach.plateNumber}')),
                  Text(
                    soldOut ? 'Hết chỗ' : 'Còn ${trip.availableSeats}/${trip.totalSeats} chỗ',
                    style: TextStyle(
                      color: soldOut ? Colors.red : Colors.green.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
