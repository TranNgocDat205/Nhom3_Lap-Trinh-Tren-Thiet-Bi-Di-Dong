import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import 'trip_passengers_screen.dart';

/// Danh sách chuyến theo ngày (mặc định hôm nay) cho nhân viên.
class StaffTripsScreen extends StatefulWidget {
  const StaffTripsScreen({super.key, this.active = true});

  final bool active;

  @override
  State<StaffTripsScreen> createState() => _StaffTripsScreenState();
}

class _StaffTripsScreenState extends State<StaffTripsScreen> {
  DateTime _date = DateTime.now();
  late Future<List<Trip>> _future;

  late final RealtimeWatcher _realtime;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _realtime = RealtimeWatcher((e) => e.changesTrips || e.changesBookings, () {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant StaffTripsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _future = _load();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
    try { await future; } catch (_) { /* FutureBuilder hiển thị lỗi */ }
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
    if (picked != null && mounted) {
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
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'Tải lại chuyến'),
            TextButton(onPressed: _pickDate, child: const Text('Đổi ngày')),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: FutureBuilder<List<Trip>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
              if (snap.hasError) {
                return ErrorView(message: snap.error.toString(), onRetry: _refresh);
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
