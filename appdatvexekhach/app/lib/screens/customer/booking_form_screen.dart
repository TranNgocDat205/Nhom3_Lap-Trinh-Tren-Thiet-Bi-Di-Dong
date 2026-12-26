import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/payment_service.dart';
import '../../services/session.dart';
import '../../utils/format.dart';
import '../../utils/seat_layout.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';
import 'payment_screen.dart';

/// Nhập thông tin hành khách, xác nhận và chuyển sang cổng thanh toán VNPAY.
class BookingFormScreen extends StatefulWidget {
  const BookingFormScreen({super.key, required this.trip, required this.seats});

  final Trip trip;
  final List<String> seats;

  @override
  State<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends State<BookingFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  int? _pickupId;
  int? _dropoffId;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final user = Session.instance.user;
    _name = TextEditingController(text: user?.fullName ?? '');
    _phone = TextEditingController(text: user?.phone ?? '');
    // Chọn sẵn điểm đón đầu tiên và điểm trả cuối cùng
    if (widget.trip.pickups.isNotEmpty) _pickupId = widget.trip.pickups.first.id;
    if (widget.trip.dropoffs.isNotEmpty) _dropoffId = widget.trip.dropoffs.last.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _bookAndPay() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pickupId == null || _dropoffId == null) {
      showMessage(context, 'Vui lòng chọn điểm đón và điểm trả', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      // 1. Tạo đơn: server giữ chỗ 15 phút
      final data = await ApiClient.instance.post('/bookings', {
        'tripId': widget.trip.id,
        'seats': widget.seats,
        'pickupStopId': _pickupId,
        'dropoffStopId': _dropoffId,
        'passengerName': _name.text.trim(),
        'passengerPhone': _phone.text.trim(),
      });
      final booking = Booking.fromJson(data as Map<String, dynamic>);
      if (!mounted) return;

      // 2. Chuyển sang màn hình chờ thanh toán (thay thế các màn đặt vé)
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => PaymentScreen(booking: booking, openGatewayOnStart: true)),
        (route) => route.isFirst,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      showMessage(context, e.message, error: true);
      // Ghế vừa bị người khác đặt -> quay lại sơ đồ ghế để chọn lại
      if (e.statusCode == 409) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _stopPicker(
    String label,
    IconData icon,
    List<RouteStop> stops,
    int? value,
    ValueChanged<int?> onChanged,
  ) {
    if (stops.isEmpty) {
      return InputDecorator(
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        child: const Text('Tuyến chưa có điểm này, liên hệ nhà xe'),
      );
    }
    return DropdownButtonFormField<int>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      selectedItemBuilder: (_) => [
        for (final s in stops)
          Text('${formatTime(s.timeFor(widget.trip.departureTime))} · ${s.name}', overflow: TextOverflow.ellipsis),
      ],
      items: [
        for (final s in stops)
          DropdownMenuItem(
            value: s.id,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${formatTime(s.timeFor(widget.trip.departureTime))} · ${s.name}'),
                if (s.address != null)
                  Text(s.address!, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
          ),
      ],
      validator: (v) => v == null ? 'Chọn $label'.toLowerCase() : null,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final total = trip.price * widget.seats.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Thông tin đặt vé')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(trip.route.name, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    InfoRow('Khởi hành', '${formatTime(trip.departureTime)} ${formatDateWithWeekday(trip.departureTime)}'),
                    InfoRow('Xe', '${trip.coach.coachType} · ${trip.coach.plateNumber}'),
                    InfoRow(SeatLayout.unit(trip.coach.seatLayout), describeSeats(widget.seats, trip.coach.seatLayout),
                        bold: true),
                    InfoRow('Giá vé', '${formatVnd(trip.price)} x ${widget.seats.length}'),
                    const Divider(),
                    Row(
                      children: [
                        const Text('Tổng tiền', style: TextStyle(fontSize: 16)),
                        const Spacer(),
                        Text(formatVnd(total),
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: brandRed)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Điểm đón / điểm trả', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            _stopPicker('Điểm đón', Icons.trip_origin, trip.pickups, _pickupId, (v) => setState(() => _pickupId = v)),
            const SizedBox(height: 12),
            _stopPicker('Điểm trả', Icons.place, trip.dropoffs, _dropoffId, (v) => setState(() => _dropoffId = v)),
            const SizedBox(height: 16),
            Text('Thông tin hành khách', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Họ tên hành khách', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v == null || v.trim().length < 2) ? 'Nhập họ tên' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại', prefixIcon: Icon(Icons.phone_outlined)),
              validator: (v) =>
                  (v == null || !RegExp(r'^\+?\d{9,14}$').hasMatch(v.trim())) ? 'Số điện thoại không hợp lệ' : null,
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: brandBlue),
                onPressed: _loading ? null : _bookAndPay,
                icon: _loading
                    ? const SizedBox(
                        width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.payment),
                label: Text(_loading ? 'Đang giữ ghế...' : 'Đặt vé & thanh toán VNPAY'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              PaymentService.holdNotice,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
