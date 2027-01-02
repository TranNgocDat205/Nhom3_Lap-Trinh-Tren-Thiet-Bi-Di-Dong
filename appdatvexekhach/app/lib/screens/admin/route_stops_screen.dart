import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../widgets/common.dart';

/// Admin quản lý điểm đón / điểm trả của một tuyến xe khách.
class RouteStopsScreen extends StatefulWidget {
  const RouteStopsScreen({super.key, required this.route});

  final CoachRoute route;

  @override
  State<RouteStopsScreen> createState() => _RouteStopsScreenState();
}

class _RouteStopsScreenState extends State<RouteStopsScreen> {
  late Future<List<RouteStop>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<RouteStop>> _load() async {
    final data = await ApiClient.instance.get('/admin/routes/${widget.route.id}/stops') as List;
    return data.map((e) => RouteStop.fromJson(e as Map<String, dynamic>)).toList();
  }

  void _reload() {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
  }

  Future<void> _toggle(RouteStop s, bool active) async {
    try {
      await ApiClient.instance.patch('/admin/stops/${s.id}', {'isActive': active});
      _reload();
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    }
  }

  Future<void> _add(String type) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _AddStopDialog(route: widget.route, type: type),
    );
    if (created == true) {
      if (mounted) showMessage(context, 'Đã thêm điểm');
      _reload();
    }
  }

  String _offset(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '+${h > 0 ? '${h}h' : ''}${m.toString().padLeft(h > 0 ? 2 : 1, '0')}p sau giờ xuất bến';
  }

  Widget _section(String title, String type, List<RouteStop> stops, IconData icon) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(icon),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            trailing: TextButton.icon(
              onPressed: () => _add(type),
              icon: const Icon(Icons.add),
              label: const Text('Thêm'),
            ),
          ),
          if (stops.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('Chưa có điểm nào')),
          for (final s in stops)
            SwitchListTile(
              value: s.isActive,
              onChanged: (v) => _toggle(s, v),
              title: Text(s.name),
              subtitle: Text([if (s.address != null) s.address!, _offset(s.minutesFromDeparture)].join('\n')),
              isThreeLine: s.address != null,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Điểm đón/trả · ${widget.route.name}')),
      body: FutureBuilder<List<RouteStop>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) return ErrorView(message: snap.error.toString(), onRetry: _reload);
          final stops = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _section('Điểm đón (${widget.route.origin})', RouteStop.pickup,
                  stops.where((s) => s.type == RouteStop.pickup).toList(), Icons.trip_origin),
              const SizedBox(height: 8),
              _section('Điểm trả (${widget.route.destination})', RouteStop.dropoff,
                  stops.where((s) => s.type == RouteStop.dropoff).toList(), Icons.place),
              const SizedBox(height: 8),
              Text(
                'Tắt một điểm thì khách mới không chọn được điểm đó; vé đã đặt vẫn giữ nguyên.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AddStopDialog extends StatefulWidget {
  const _AddStopDialog({required this.route, required this.type});

  final CoachRoute route;
  final String type;

  @override
  State<_AddStopDialog> createState() => _AddStopDialogState();
}

class _AddStopDialogState extends State<_AddStopDialog> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  late final TextEditingController _minutes;
  bool _saving = false;
  String? _error;

  bool get _isPickup => widget.type == RouteStop.pickup;

  @override
  void initState() {
    super.initState();
    // Điểm trả mặc định = thời gian chạy của tuyến
    _minutes = TextEditingController(text: _isPickup ? '0' : '${widget.route.durationMinutes ?? 0}');
  }

  @override
  void dispose() {
    for (final c in [_name, _address, _minutes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiClient.instance.post('/admin/routes/${widget.route.id}/stops', {
        'type': widget.type,
        'name': _name.text.trim(),
        if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
        'minutesFromDeparture': int.tryParse(_minutes.text) ?? 0,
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
      title: Text(_isPickup ? 'Thêm điểm đón' : 'Thêm điểm trả'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Tên điểm', hintText: 'Bến xe Mỹ Đình'),
            ),
            const SizedBox(height: 8),
            TextField(controller: _address, decoration: const InputDecoration(labelText: 'Địa chỉ (không bắt buộc)')),
            const SizedBox(height: 8),
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Số phút sau giờ xuất bến',
                helperText: _isPickup ? '0 = đón tại bến xuất phát' : 'Giờ trả dự kiến tính từ giờ xuất bến',
              ),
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
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Lưu')),
      ],
    );
  }
}
