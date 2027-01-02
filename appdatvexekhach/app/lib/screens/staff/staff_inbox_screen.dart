import 'package:material_ui/material_ui.dart';

import '../../services/staff_inbox.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import '../customer/ticket_detail_screen.dart';

class StaffInboxScreen extends StatelessWidget {
  const StaffInboxScreen({super.key, required this.inbox});
  final StaffInbox inbox;

  Future<void> _mark(BuildContext context, [int? id]) async {
    try {
      await inbox.markRead(id);
    } catch (e) {
      if (context.mounted) showMessage(context, e.toString(), error: true);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: inbox,
      builder: (context, _) => Column(
        children: [
          ListTile(
            title: Text('${inbox.unread} thông báo chưa đọc'),
            subtitle: const Text('Vé đã thanh toán · tối đa 100 thông báo'),
            trailing: TextButton(
              onPressed: inbox.marking || inbox.unread == 0 ? null : () async {
                try { await _mark(context); } catch (_) {}
              },
              child: const Text('Đọc tất cả'),
            ),
          ),
          if (inbox.loading) const LinearProgressIndicator(),
          if (inbox.error != null)
            ListTile(
              title: Text(inbox.error!),
              trailing: IconButton(icon: const Icon(Icons.refresh), onPressed: inbox.refresh),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: inbox.refresh,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                itemCount: inbox.items.isEmpty ? 1 : inbox.items.length,
                itemBuilder: (context, i) {
                  if (inbox.items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(inbox.loading ? 'Đang tải thông báo...' : 'Chưa có thông báo đặt vé.',
                          textAlign: TextAlign.center),
                    );
                  }
                  final item = inbox.items[i];
                  return Card(
                    color: item.read ? null : Theme.of(context).colorScheme.primaryContainer,
                    child: ListTile(
                      leading: Icon(item.read ? Icons.notifications_none : Icons.notifications_active),
                      title: Text('Có khách đặt vé thành công · ${item.code}',
                          style: TextStyle(fontWeight: item.read ? FontWeight.normal : FontWeight.bold)),
                      subtitle: Text('${item.route} · ${item.seatCount} chỗ\n${formatDateTime(item.createdAt)}'),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: inbox.marking ? null : () async {
                        try {
                          if (!item.read) await _mark(context, item.bookingId);
                          if (!context.mounted) return;
                          await Navigator.push(context, MaterialPageRoute(
                            builder: (_) => TicketDetailScreen(bookingId: item.bookingId),
                          ));
                        } catch (_) {}
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
