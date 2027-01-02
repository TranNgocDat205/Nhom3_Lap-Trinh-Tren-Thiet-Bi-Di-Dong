import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../utils/format.dart';
import '../../utils/seat_layout.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket_view.dart';

class BookingsTab extends StatefulWidget {
  const BookingsTab({super.key});

  @override
  State<BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<BookingsTab> {
  static const _filters = <String?, String>{
    null: 'Tất cả',
    BookingStatus.paid: 'Đã thanh toán',
    BookingStatus.pending: 'Chờ thanh toán',
    BookingStatus.expired: 'Hết hạn',
    BookingStatus.cancelled: 'Đã huỷ',
    'REFUND': 'Cần đối soát',
  };

  String? _status;
  late Future<List<Booking>> _future;

  late final RealtimeWatcher _realtime;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _realtime = RealtimeWatcher((e) => e.changesBookings || e.changesTrips, () {
      if (mounted) _reloadRealtime();
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<List<Booking>> _load() async {
    final data = await ApiClient.instance.get(
      '/admin/bookings',
      query: _status == null ? null : {'status': _status!},
    ) as List;
    return data.map((e) => Booking.fromJson(e as Map<String, dynamic>)).toList();
  }

  void _reloadRealtime() {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
  }

  void _setFilter(String? status) => setState(() {
        _status = status;
        _future = _load();
      });

  void _showDetail(Booking b) {
    final refunds = b.refundCount > 0
        ? ApiClient.instance.get('/admin/refunds', query: {'bookingId': b.id.toString()})
        : null;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          children: [
            if (b.userName != null) InfoRow('Người đặt', '${b.userName} (${b.userEmail ?? ''})'),
            if (b.createdAt != null) InfoRow('Đặt lúc', formatDateTime(b.createdAt!)),
            if (b.payment?.txnRef != null) InfoRow('vnp_TxnRef', b.payment!.txnRef!),
            if (b.payment?.responseCode != null) InfoRow('vnp_ResponseCode', b.payment!.responseCode!),
            const SizedBox(height: 8),
            TicketView(booking: b),
            if (b.refundCount > 0)
              FutureBuilder<dynamic>(
                future: refunds,
                builder: (_, snapshot) {
                  if (snapshot.hasError) return const Text('Không tải được giao dịch cần đối soát.');
                  if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                  final rows = snapshot.data as List;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Giao dịch cần đối soát thủ công', style: TextStyle(fontWeight: FontWeight.bold)),
                      for (final row in rows)
                        ListTile(
                          title: Text(formatVnd((row['amount'] as num).toInt())),
                          subtitle: Text('Mã giao dịch: ${row['txnRef']}\nLý do: ${row['reason']}'),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              for (final entry in _filters.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: _status == entry.key,
                    onSelected: (_) => _setFilter(entry.key),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Booking>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
              if (snap.hasError) {
                return ErrorView(message: snap.error.toString(), onRetry: () => _setFilter(_status));
              }
              final list = snap.data!;
              if (list.isEmpty) return const EmptyView(icon: Icons.receipt_long, message: 'Không có đơn nào');
              final total = list.where((b) => b.isPaid).fold<int>(0, (s, b) => s + b.totalAmount);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      children: [
                        Text('${list.length} đơn'),
                        const Spacer(),
                        Text('Đã thu: ${formatVnd(total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async => _setFilter(_status),
                      child: ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final b = list[i];
                          return ListTile(
                            title: Text('${b.code} · ${b.trip.origin} → ${b.trip.destination}'),
                            subtitle: Text(
                              '${b.passengerName} · ${describeSeats(b.seats, b.trip.seatLayout)}\n'
                              '${formatDateTime(b.trip.departureTime)} · ${formatVnd(b.totalAmount)}',
                            ),
                            isThreeLine: true,
                            trailing: BookingStatusChip(booking: b),
                            onTap: () => _showDetail(b),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
