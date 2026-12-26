import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import 'trip_passengers_screen.dart';

/// Danh sách chuyến theo ngày (mặc định hôm nay) cho nhân viên.
class StaffTripsScreen extends StatefulWidget {
  const StaffTripsScreen({super.key});

  @override
  State<StaffTripsScreen> createState() => _StaffTripsScreenState();
}

class _StaffTripsScreenState extends State<StaffTripsScreen> {
  DateTime _date = DateTime.now();
  late Future<List<Trip>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Trip>> _load() async {
    final data = await ApiClient.instance.get('/staff/trips', query: {'date': toApiDate(_date)}) as List;
    return data.map((e) => Trip.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );
    if (picked != null) {
      setState(() {
        _date = picked;
        _future = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.calendar_today),
          title: Text(formatDateWithWeekday(_date)),
          trailing: TextButton(onPressed: _pickDate, child: const Text('Đổi ngày')),
        ),
        const Divider(height: 1),
        Expanded(
          child: FutureBuilder<List<Trip>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const LoadingView();
              if (snap.hasError) {
                return ErrorView(message: snap.error.toString(), onRetry: () => setState(() => _future = _load()));
              }
              final trips = snap.data!;
              if (trips.isEmpty) return const EmptyView(icon: Icons.event_busy, message: 'Không có chuyến nào');
              return ListView.builder(
                itemCount: trips.length,
                itemBuilder: (_, i) {
                  final t = trips[i];
                  final sold = t.totalSeats - t.availableSeats;
                  return ListTile(
                    leading: CircleAvatar(child: Text(formatTime(t.departureTime), style: const TextStyle(fontSize: 11))),
                    title: Text(t.route.name),
                    subtitle: Text('${t.coach.plateNumber} · Đã đặt $sold/${t.totalSeats}'
                        '${t.status == 'CANCELLED' ? ' · ĐÃ HUỶ' : ''}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => TripPassengersScreen(trip: t)),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
