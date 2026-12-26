import 'package:material_ui/material_ui.dart';

import '../../services/api_client.dart';
import '../../utils/format.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';
import 'trip_list_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  List<String> _locations = [];
  String? _from;
  String? _to;
  DateTime _date = DateTime.now();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLocations();
  }

  Future<void> _loadLocations() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiClient.instance.get('/trips/locations') as List;
      setState(() {
        _locations = data.cast<String>();
        _from ??= _locations.contains('Hà Nội') ? 'Hà Nội' : (_locations.isNotEmpty ? _locations.first : null);
        _to ??= _locations.firstWhere((l) => l != _from, orElse: () => '');
        if (_to == '') _to = null;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 60)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _search() {
    if (_from == null || _to == null) return;
    if (_from == _to) {
      showMessage(context, 'Điểm đi và điểm đến phải khác nhau', error: true);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TripListScreen(from: _from!, to: _to!, date: _date)),
    );
  }

  Widget _dropdown(String label, IconData icon, String? value, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      items: _locations.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingView();
    if (_error != null) return ErrorView(message: _error!, onRetry: _loadLocations);
    if (_locations.isEmpty) {
      return const EmptyView(icon: Icons.map_outlined, message: 'Chưa có tuyến xe nào');
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _dropdown('Điểm đi', Icons.trip_origin, _from, (v) => setState(() => _from = v)),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Đổi chiều',
                    icon: const Icon(Icons.swap_vert, color: brandBlue),
                    onPressed: () => setState(() {
                      final tmp = _from;
                      _from = _to;
                      _to = tmp;
                    }),
                  ),
                ),
                _dropdown('Điểm đến', Icons.place_outlined, _to, (v) => setState(() => _to = v)),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Ngày đi', prefixIcon: Icon(Icons.calendar_today)),
                    child: Text(formatDateWithWeekday(_date)),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _search,
                    icon: const Icon(Icons.search),
                    label: const Text('Tìm chuyến xe'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Ghế được giữ 15 phút sau khi đặt. Thanh toán qua VNPAY để nhận vé điện tử.',
          style: TextStyle(color: Colors.grey.shade600),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
