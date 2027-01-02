import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import 'route_stops_screen.dart';

/// Quản lý danh mục: tuyến xe và xe.
class CatalogTab extends StatelessWidget {
  const CatalogTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(tabs: [Tab(text: 'Tuyến xe'), Tab(text: 'Xe khách')]),
          Expanded(child: TabBarView(children: [_RoutesList(), _CoachesList()])),
        ],
      ),
    );
  }
}

class _RoutesList extends StatefulWidget {
  const _RoutesList();

  @override
  State<_RoutesList> createState() => _RoutesListState();
}

class _RoutesListState extends State<_RoutesList> {
  late Future<List<CoachRoute>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<CoachRoute>> _load() async {
    final data = await ApiClient.instance.get('/admin/routes') as List;
    return data.map((e) => CoachRoute.fromJson(e as Map<String, dynamic>)).toList();
  }

  void _reload() {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
  }

  Future<void> _toggle(CoachRoute r, bool active) async {
    try {
      await ApiClient.instance.patch('/admin/routes/${r.id}', {'isActive': active});
      _reload();
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    }
  }

  Future<void> _add() async {
    final origin = TextEditingController();
    final dest = TextEditingController();
    final km = TextEditingController();
    final minutes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thêm tuyến xe'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: origin, decoration: const InputDecoration(labelText: 'Điểm đi')),
              const SizedBox(height: 8),
              TextField(controller: dest, decoration: const InputDecoration(labelText: 'Điểm đến')),
              const SizedBox(height: 8),
              TextField(
                controller: km,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Quãng đường (km)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: minutes,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Thời gian chạy (phút)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ApiClient.instance.post('/admin/routes', {
          'origin': origin.text.trim(),
          'destination': dest.text.trim(),
          if (km.text.isNotEmpty) 'distanceKm': int.parse(km.text),
          if (minutes.text.isNotEmpty) 'durationMinutes': int.parse(minutes.text),
        });
        if (mounted) showMessage(context, 'Đã thêm tuyến');
        _reload();
      } catch (e) {
        if (mounted) showMessage(context, e.toString(), error: true);
      }
    }
    for (final c in [origin, dest, km, minutes]) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<CoachRoute>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) return ErrorView(message: snap.error.toString(), onRetry: _reload);
        final list = snap.data!;
        return ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.add_circle, color: Colors.green),
              title: const Text('Thêm tuyến xe'),
              onTap: _add,
            ),
            const Divider(height: 1),
            for (final r in list)
              ListTile(
                title: Text(r.name),
                subtitle: Text('${[
                  if (r.distanceKm != null) '${r.distanceKm} km',
                  if (r.durationMinutes != null) formatDuration(r.durationMinutes!),
                  r.isActive ? 'Đang hoạt động' : 'Ngừng hoạt động',
                ].join(' · ')}\nBấm để quản lý điểm đón / điểm trả'),
                isThreeLine: true,
                trailing: Switch(value: r.isActive, onChanged: (v) => _toggle(r, v)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => RouteStopsScreen(route: r)),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CoachesList extends StatefulWidget {
  const _CoachesList();

  @override
  State<_CoachesList> createState() => _CoachesListState();
}

class _CoachesListState extends State<_CoachesList> {
  late Future<List<Coach>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Coach>> _load() async {
    final data = await ApiClient.instance.get('/admin/coaches') as List;
    return data.map((e) => Coach.fromJson(e as Map<String, dynamic>)).toList();
  }

  void _reload() {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
  }

  Future<void> _toggle(Coach b, bool active) async {
    try {
      await ApiClient.instance.patch('/admin/coaches/${b.id}', {'isActive': active});
      _reload();
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    }
  }

  Future<void> _add() async {
    final created = await showDialog<bool>(context: context, builder: (_) => const _AddCoachDialog());
    if (created == true) {
      if (mounted) showMessage(context, 'Đã thêm xe');
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Coach>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) return ErrorView(message: snap.error.toString(), onRetry: _reload);
        final list = snap.data!;
        return ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.add_circle, color: Colors.green),
              title: const Text('Thêm xe'),
              onTap: _add,
            ),
            const Divider(height: 1),
            for (final b in list)
              SwitchListTile(
                value: b.isActive,
                onChanged: (v) => _toggle(b, v),
                title: Text(b.plateNumber),
                subtitle: Text('${b.coachType} · ${SeatLayout.label(b.seatLayout)} · ${b.totalSeats} chỗ'),
              ),
          ],
        );
      },
    );
  }
}

class _AddCoachDialog extends StatefulWidget {
  const _AddCoachDialog();

  @override
  State<_AddCoachDialog> createState() => _AddCoachDialogState();
}

class _AddCoachDialogState extends State<_AddCoachDialog> {
  final _plate = TextEditingController();
  final _type = TextEditingController(text: 'Giường nằm 34 chỗ');
  final _seats = TextEditingController(text: '34');
  String _layout = SeatLayout.sleeper;
  bool _saving = false;
  String? _error;

  // Gợi ý tên và số chỗ phổ biến theo kiểu xe
  static const _presets = {
    SeatLayout.sleeper: ('Giường nằm 34 chỗ', '34'),
    SeatLayout.limousine: ('Limousine 9 chỗ', '9'),
    SeatLayout.seater: ('Ghế ngồi 29 chỗ', '29'),
  };

  @override
  void dispose() {
    for (final c in [_plate, _type, _seats]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setLayout(String layout) {
    final preset = _presets[layout]!;
    setState(() {
      _layout = layout;
      _type.text = preset.$1;
      _seats.text = preset.$2;
    });
  }

  Future<void> _save() async {
    final seats = int.tryParse(_seats.text) ?? 0;
    if (_layout == SeatLayout.sleeper && seats.isOdd) {
      setState(() => _error = 'Xe giường nằm 2 tầng phải có số giường chẵn');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiClient.instance.post('/admin/coaches', {
        'plateNumber': _plate.text.trim(),
        'coachType': _type.text.trim(),
        'seatLayout': _layout,
        'totalSeats': seats,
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
      title: const Text('Thêm xe khách'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: SeatLayout.sleeper, label: Text('Giường nằm')),
                ButtonSegment(value: SeatLayout.limousine, label: Text('Limousine')),
                ButtonSegment(value: SeatLayout.seater, label: Text('Ghế ngồi')),
              ],
              selected: {_layout},
              showSelectedIcon: false,
              onSelectionChanged: (s) => _setLayout(s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Biển số', hintText: '29B-123.45'),
            ),
            const SizedBox(height: 8),
            TextField(controller: _type, decoration: const InputDecoration(labelText: 'Tên loại xe')),
            const SizedBox(height: 8),
            TextField(
              controller: _seats,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: _layout == SeatLayout.sleeper ? 'Số giường (chẵn, chia đều 2 tầng)' : 'Số ghế',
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
