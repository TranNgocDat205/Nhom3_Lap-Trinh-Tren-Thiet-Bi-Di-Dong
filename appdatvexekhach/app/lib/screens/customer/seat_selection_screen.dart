import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/realtime_service.dart';
import '../../utils/format.dart';
import '../../utils/seat_layout.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';
import 'booking_form_screen.dart';

const int maxSeatsPerBooking = 6;

/// Chọn giường/ghế trên sơ đồ xe khách.
class SeatSelectionScreen extends StatefulWidget {
  const SeatSelectionScreen({super.key, required this.tripId});

  final int tripId;

  @override
  State<SeatSelectionScreen> createState() => _SeatSelectionScreenState();
}

class _SeatSelectionScreenState extends State<SeatSelectionScreen> {
  Trip? _trip;
  String? _error;
  final Set<String> _selected = {};
  late final RealtimeWatcher _realtime;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime = RealtimeWatcher((e) => e.affectsTrip(widget.tripId), () {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final version = ++_loadVersion;
    setState(() => _error = null);
    try {
      final data = await ApiClient.instance.get('/trips/${widget.tripId}');
      final trip = Trip.fromJson(data as Map<String, dynamic>);
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _trip = trip;
        _selected.removeWhere(trip.bookedSeats.contains);
        if (trip.status != 'SCHEDULED') _selected.clear();
      });
    } catch (e) {
      if (mounted && version == _loadVersion) setState(() => _error = e.toString());
    }
  }

  void _toggle(String seat) {
    if (_trip?.status != 'SCHEDULED') return;
    setState(() {
      if (_selected.contains(seat)) {
        _selected.remove(seat);
      } else if (_selected.length >= maxSeatsPerBooking) {
        showMessage(context, 'Mỗi lần đặt tối đa $maxSeatsPerBooking chỗ');
      } else {
        _selected.add(seat);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final trip = _trip;
    final unit = SeatLayout.unit(trip?.coach.seatLayout);
    return Scaffold(
      appBar: AppBar(title: Text('Chọn ${unit.toLowerCase()}')),
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : trip == null
              ? const LoadingView()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(trip.route.name, style: Theme.of(context).textTheme.titleMedium),
                      Text('${formatTime(trip.departureTime)} · ${formatDateWithWeekday(trip.departureTime)}'),
                      Text('${trip.coach.coachType} · ${trip.coach.plateNumber}',
                          style: TextStyle(color: Colors.grey.shade700)),
                      const SizedBox(height: 16),
                      _Legend(unit: unit),
                      const SizedBox(height: 16),
                      CoachSeatMap(
                        layout: trip.coach.seatLayout,
                        totalSeats: trip.coach.totalSeats,
                        booked: trip.bookedSeats.toSet(),
                        selected: _selected,
                        onTap: _toggle,
                      ),
                    ],
                  ),
                ),
      bottomNavigationBar: trip == null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selected.isEmpty
                                ? 'Chưa chọn ${unit.toLowerCase()}'
                                : describeSeats(_selected.toList(), trip.coach.seatLayout),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            formatVnd(trip.price * _selected.length),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: brandRed),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _selected.isEmpty || trip.status != 'SCHEDULED' || _error != null
                          ? null
                          : () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => BookingFormScreen(trip: trip, seats: sortedSeats(_selected)),
                                ),
                              ),
                      child: const Text('Tiếp tục'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.unit});

  final String unit;

  Widget _item(Color color, String label, {bool border = false}) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: border ? Border.all(color: Colors.grey.shade400) : null,
            ),
          ),
          const SizedBox(width: 6),
          Text(label),
        ],
      );

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          _item(Colors.white, '$unit trống', border: true),
          _item(brandBlue, 'Đang chọn'),
          _item(Colors.grey.shade400, 'Đã bán'),
        ],
      );
}

/// Sơ đồ chỗ của xe khách.
/// - Giường nằm: 2 tầng đặt cạnh nhau (tầng dưới A, tầng trên B), mỗi tầng 3 dãy giường.
/// - Limousine: mỗi hàng 2 ghế + lối đi + 1 ghế.
/// - Ghế ngồi: mỗi hàng 2 ghế + lối đi + 2 ghế.
class CoachSeatMap extends StatelessWidget {
  const CoachSeatMap({
    super.key,
    required this.layout,
    required this.totalSeats,
    required this.booked,
    required this.selected,
    required this.onTap,
  });

  final String layout;
  final int totalSeats;
  final Set<String> booked;
  final Set<String> selected;
  final ValueChanged<String> onTap;

  bool get _isSleeper => layout == SeatLayout.sleeper;

  @override
  Widget build(BuildContext context) {
    final spec = SeatLayoutSpec.of(layout, totalSeats);
    if (_isSleeper) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _floorCard(context, 'Tầng dưới', spec.floors[0], spec, showDriver: true)),
          const SizedBox(width: 8),
          Expanded(child: _floorCard(context, 'Tầng trên', spec.floors[1], spec)),
        ],
      );
    }
    return _floorCard(context, null, spec.floors[0], spec, showDriver: true);
  }

  Widget _floorCard(BuildContext context, String? title, List<String> codes, SeatLayoutSpec spec,
      {bool showDriver = false}) {
    final rows = <Widget>[];
    for (var start = 0; start < codes.length; start += spec.columns) {
      final cells = <Widget>[];
      for (var c = 0; c < spec.columns; c++) {
        if (spec.aisleAfter > 0 && c == spec.aisleAfter) cells.add(const SizedBox(width: 20));
        final i = start + c;
        cells.add(i < codes.length ? _seat(codes[i]) : _empty());
      }
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: cells),
      ));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox(width: 8),
                if (showDriver)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 8),
                    child: Icon(Icons.trip_origin, color: Colors.grey.shade500, semanticLabel: 'Tài xế'),
                  )
                else
                  const SizedBox(height: 32),
              ],
            ),
            ...rows,
          ],
        ),
      ),
    );
  }

  double get _w => _isSleeper ? 40 : 48;
  double get _h => _isSleeper ? 60 : 48;

  Widget _empty() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: SizedBox(width: _w, height: _h),
      );

  Widget _seat(String code) {
    final isBooked = booked.contains(code);
    final isSelected = selected.contains(code);
    final bg = isBooked
        ? Colors.grey.shade400
        : isSelected
            ? brandBlue
            : Colors.white;
    final fg = isBooked || isSelected ? Colors.white : Colors.black87;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: isBooked ? null : () => onTap(code),
          child: Container(
            width: _w,
            height: _h,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: isSelected ? brandBlue : Colors.grey.shade400),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isSleeper) Icon(Icons.single_bed, size: 16, color: fg),
                Text(code, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
