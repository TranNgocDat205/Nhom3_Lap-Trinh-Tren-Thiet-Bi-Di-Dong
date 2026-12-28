import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/push_service.dart';
import 'common.dart';

/// Trạng thái 2 thư viện thông báo đẩy trên máy này, để kiểm tra khi demo.
class PushStatusCard extends StatelessWidget {
  const PushStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final push = PushService.instance;
    return ListenableBuilder(
      listenable: push,
      builder: (context, _) {
        final token = push.fcmToken;
        final subId = push.oneSignalSubscriptionId;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Thông báo đẩy', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _StatusLine(
                  ok: push.firebaseReady && token != null,
                  title: 'Firebase Messaging (FCM)',
                  detail: push.firebaseReady
                      ? (token != null ? 'Token: …${token.substring(token.length - 12)}' : (push.firebaseError ?? 'Đang lấy token…'))
                      : (push.firebaseError ?? 'Chưa khởi tạo'),
                  copyValue: token,
                ),
                const SizedBox(height: 8),
                _StatusLine(
                  ok: push.oneSignalReady && subId != null,
                  title: 'OneSignal',
                  detail: push.oneSignalReady
                      ? (subId != null ? 'Subscription ID: $subId' : 'Đang đăng ký với OneSignal…')
                      : (push.oneSignalError ?? 'Chưa khởi tạo'),
                  copyValue: subId,
                ),
                if (push.permissionGranted == false) ...[
                  const SizedBox(height: 8),
                  const Text('Bạn đang tắt quyền thông báo của app.', style: TextStyle(color: Colors.red)),
                ],
                if (push.firebaseReady || push.oneSignalReady)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async {
                        final ok = await push.requestPermission(openSettingsIfDenied: true);
                        if (context.mounted) {
                          showMessage(context, ok ? 'Đã cho phép hiện thông báo' : 'Chưa được cấp quyền thông báo');
                        }
                      },
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('Xin quyền thông báo'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.ok, required this.title, required this.detail, this.copyValue});

  final bool ok;
  final String title;
  final String detail;
  final String? copyValue;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(ok ? Icons.check_circle : Icons.error_outline, color: ok ? Colors.green : Colors.orange, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(detail, style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
            ],
          ),
        ),
        if (copyValue != null)
          IconButton(
            tooltip: 'Sao chép',
            icon: const Icon(Icons.copy, size: 18),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: copyValue!));
              showMessage(context, 'Đã sao chép');
            },
          ),
      ],
    );
  }
}
