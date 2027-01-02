import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/models.dart';
import '../utils/format.dart';
import '../utils/seat_layout.dart';
import '../utils/theme.dart';
import 'common.dart';

/// Thẻ vé điện tử: mã vé + QR + thông tin chuyến, hành khách, thanh toán.
class TicketView extends StatelessWidget {
  const TicketView({super.key, required this.booking, this.showQr = true});

  final Booking booking;
  final bool showQr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = booking.trip;
    final arrival = t.durationMinutes == null ? null : t.departureTime.add(Duration(minutes: t.durationMinutes!));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: brandBlue,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.directions_bus_filled, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${t.origin} → ${t.destination}',
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${formatTime(t.departureTime)} · ${formatDateWithWeekday(t.departureTime)}',
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
                if (arrival != null)
                  Text('Dự kiến đến: ${formatTime(arrival)}', style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Mã vé', style: TextStyle(color: Colors.grey.shade700)),
                              IconButton(
                                tooltip: 'Sao chép mã vé',
                                icon: const Icon(Icons.copy, size: 18),
                                onPressed: () async {
                                  await Clipboard.setData(ClipboardData(text: booking.code));
                                  if (context.mounted) showMessage(context, 'Đã sao chép mã vé');
                                },
                              ),
                            ],
                          ),
                          SelectableText(
                            booking.code,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                              color: brandBlue,
                            ),
                          ),
                          const SizedBox(height: 6),
                          BookingStatusChip(booking: booking),
                        ],
                      ),
                    ),
                    if (showQr && booking.isPaid && !booking.isTripCancelled)
                      QrImageView(data: booking.code, size: 110, padding: EdgeInsets.zero),
                  ],
                ),
                const Divider(height: 28),
                InfoRow('Hành khách', booking.passengerName),
                InfoRow('Điện thoại', booking.passengerPhone),
                InfoRow(SeatLayout.unit(t.seatLayout), describeSeats(booking.seats, t.seatLayout), bold: true),
                if (booking.pickup != null) InfoRow('Điểm đón', _stopText(booking.pickup!), bold: true),
                if (booking.dropoff != null) InfoRow('Điểm trả', _stopText(booking.dropoff!)),
                InfoRow('Xe', '${t.coachType} · ${t.plateNumber}'),
                InfoRow('Tổng tiền', formatVnd(booking.totalAmount), bold: true),
                if (booking.paidAt != null) InfoRow('Thanh toán lúc', formatDateTime(booking.paidAt!)),
                if (booking.payment?.transactionNo != null)
                  InfoRow('Mã GD VNPAY', booking.payment!.transactionNo!),
                if (booking.payment?.bankCode != null) InfoRow('Ngân hàng', booking.payment!.bankCode!),
                if (booking.checkedInAt != null)
                  InfoRow(
                    'Lên xe lúc',
                    '${formatDateTime(booking.checkedInAt!)}'
                        '${booking.checkedInByName != null ? ' (${booking.checkedInByName})' : ''}',
                  ),
                if (booking.refundCount > 0 && !booking.isTripCancelled)
                  const Text('Có giao dịch cần đối soát. Vui lòng liên hệ nhà xe.', style: TextStyle(color: Colors.orange)),
                if (booking.isTripCancelled)
                  const Text('Chuyến đã huỷ. Liên hệ nhà xe để đối soát/đổi chuyến.', style: TextStyle(color: Colors.red)),
                if (booking.isPaid && !booking.isTripCancelled && booking.checkedInAt == null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Có mặt tại điểm đón trước 15 phút. Đưa mã vé hoặc mã QR cho nhân viên khi lên xe.',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _stopText(StopInfo stop) {
    final time = stop.time == null ? '' : '${formatTime(stop.time!)} · ';
    final address = stop.address == null ? '' : '\n${stop.address}';
    return '$time${stop.name}$address';
  }
}
