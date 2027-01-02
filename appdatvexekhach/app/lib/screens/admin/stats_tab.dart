import 'package:material_ui/material_ui.dart';

import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../utils/format.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';

class StatsTab extends StatefulWidget {
  const StatsTab({super.key});

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> {
  late Future<Map<String, dynamic>> _future;

  late final RealtimeWatcher _realtime;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _realtime = RealtimeWatcher((e) => e.changesBookings || e.changesTrips, () {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _load() async =>
      (await ApiClient.instance.get('/admin/stats')) as Map<String, dynamic>;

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
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
        if (snap.hasError) return ErrorView(message: snap.error.toString(), onRetry: _refresh);
        final s = snap.data!;
        int n(String k) => (s[k] as num? ?? 0).toInt();
        final days = (s['last7Days'] as List? ?? const []).cast<Map<String, dynamic>>();
        final maxRevenue = days.fold<int>(1, (m, d) => (d['revenue'] as num).toInt() > m ? (d['revenue'] as num).toInt() : m);

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                color: brandBlue,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tổng doanh thu', style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 4),
                      Text(formatVnd(n('revenue')),
                          style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.9,
                children: [
                  _StatCard('Vé đã bán', '${n('paidBookings')}', Icons.confirmation_number, Colors.green),
                  _StatCard('Ghế đã bán', '${n('soldSeats')}', Icons.event_seat, Colors.indigo),
                  _StatCard('Chờ thanh toán', '${n('pendingBookings')}', Icons.hourglass_top, Colors.orange),
                  _StatCard('Chuyến sắp chạy', '${n('upcomingTrips')}', Icons.departure_board, Colors.teal),
                  _StatCard('Khách hàng', '${n('customers')}', Icons.people, Colors.purple),
                ],
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Doanh thu 7 ngày gần nhất', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      if (days.isEmpty) const Text('Chưa có giao dịch'),
                      for (final d in days)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(width: 80, child: Text(d['day'] as String, style: const TextStyle(fontSize: 12))),
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: (d['revenue'] as num).toInt() / maxRevenue,
                                  minHeight: 10,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 100,
                                child: Text(formatVnd((d['revenue'] as num).toInt()),
                                    textAlign: TextAlign.right, style: const TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.value, this.icon, this.color);

  final String label;
  final String value;
  final IconData icon;
  final MaterialColor color;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(backgroundColor: color.shade50, child: Icon(icon, color: color)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    Text(label, style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
