import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';

class TripsTab extends StatefulWidget {
  const TripsTab({super.key});

  @override
  State<TripsTab> createState() => _TripsTabState();
}

class _TripsTabState extends State<TripsTab> {
  late Future<List<Trip>> _future;

  late final RealtimeWatcher _realtime;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _realtime = RealtimeWatcher((e) => e.changesTrips, () {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<List<Trip>> _load() async {
    final data = await ApiClient.instance.get('/admin/trips') as List;
    return data.map((e) => Trip.fromJson(e as Map<String, dynamic>)).toList();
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

  Future<void> _add() async {
    final created = await showDialog<bool>(context: context, builder: (_) => const _AddTripDialog());
    if (created == true) {
      if (mounted) showMessage(context, 'Đã thêm chuyến xe');
      _refresh();
    }
  }

  Future<void> _cancelTrip(Trip t) async {
    if (!await confirmDialog(
      context,
      'Huỷ chuyến',
      'Huỷ chuyến ${t.route.name} lúc ${formatDateTime(t.departureTime)}? Đơn đang chờ thanh toán bị huỷ, khách đã thanh toán sẽ nhận thông báo đẩy.',
    )) {
      return;
    }
    try {
      final data = await ApiClient.instance.post('/admin/trips/${t.id}/cancel') as Map<String, dynamic>;
      if (!mounted) return;
      final refund = (data['paidBookingsToRefund'] as num? ?? 0).toInt();
      final push = data['push'] as Map<String, dynamic>?;
      final notified = (push?['sent'] as num? ?? 0).toInt();
      var msg = refund > 0 ? 'Đã huỷ chuyến. Có $refund vé đã thanh toán cần hoàn tiền.' : 'Đã huỷ chuyến.';
      if (refund > 0) {
        msg += notified > 0
            ? ' Đã gửi thông báo cho $notified khách.'
            : ' Chưa gửi được thông báo: ${push?['error'] ?? 'không rõ lý do'}.';
      }
      showMessage(context, msg);
      _refresh();
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Thêm chuyến'),
      ),
      body: FutureBuilder<List<Trip>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorView(message: snap.error.toString(), onRetry: _refresh);
          final trips = snap.data!;
          if (trips.isEmpty) return const EmptyView(icon: Icons.departure_board, message: 'Chưa có chuyến nào');
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: trips.length,
              itemBuilder: (_, i) {
                final t = trips[i];
                final cancelled = t.status == 'CANCELLED';
                final sold = t.totalSeats - t.availableSeats;
                return ListTile(
                  title: Text(t.route.name,
                      style: TextStyle(decoration: cancelled ? TextDecoration.lineThrough : null)),
                  subtitle: Text(
                    '${formatDateTime(t.departureTime)} · ${t.coach.plateNumber}\n'
                    '${formatVnd(t.price)} · Đã đặt $sold/${t.totalSeats}${cancelled ? ' · ĐÃ HUỶ' : ''}',
                  ),
                  isThreeLine: true,
                  trailing: cancelled
                      ? null
                      : IconButton(
                          tooltip: 'Huỷ chuyến',
                          icon: const Icon(Icons.cancel_outlined, color: Colors.red),
                          onPressed: () => _cancelTrip(t),
                        ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _AddTripDialog extends StatefulWidget {
  const _AddTripDialog();

  @override
  State<_AddTripDialog> createState() => _AddTripDialogState();
}

class _AddTripDialogState extends State<_AddTripDialog> {
  List<CoachRoute> _routes = [];
  List<Coach> _coaches = [];
  int? _routeId;
  int? _coachId;
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  final _price = TextEditingController(text: '150000');
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final r = await ApiClient.instance.get('/admin/routes') as List;
      final b = await ApiClient.instance.get('/admin/coaches') as List;
      if (!mounted) return;
      setState(() {
        _routes = r.map((e) => CoachRoute.fromJson(e as Map<String, dynamic>)).where((x) => x.isActive).toList();
        _coaches = b.map((e) => Coach.fromJson(e as Map<String, dynamic>)).where((x) => x.isActive).toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    final price = int.tryParse(_price.text.trim());
    if (_routeId == null || _coachId == null || price == null) {
      setState(() => _error = 'Vui lòng chọn tuyến, xe và nhập giá vé');
      return;
    }
    final departure = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiClient.instance.post('/admin/trips', {
        'routeId': _routeId,
        'coachId': _coachId,
        'departureTime': departure.toUtc().toIso8601String(),
        'price': price,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm chuyến xe'),
      content: _loading
          ? const SizedBox(height: 80, child: LoadingView())
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: _routeId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tuyến'),
                    items: _routes.map((r) => DropdownMenuItem(value: r.id, child: Text(r.name))).toList(),
                    onChanged: (v) => setState(() => _routeId = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _coachId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Xe'),
                    items: _coaches
                        .map((b) => DropdownMenuItem(value: b.id, child: Text('${b.plateNumber} · ${b.coachType}')))
                        .toList(),
                    onChanged: (v) => setState(() => _coachId = v),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today),
                    title: Text(formatDateWithWeekday(_date)),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (d != null) setState(() => _date = d);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.access_time),
                    title: Text('${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}'),
                    onTap: () async {
                      final t = await showTimePicker(context: context, initialTime: _time);
                      if (t != null) setState(() => _time = t);
                    },
                  ),
                  TextField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Giá vé (VND)', suffixText: 'đ'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ),
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
        FilledButton(onPressed: _loading || _saving ? null : _save, child: const Text('Lưu')),
      ],
    );
  }
}
