import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_config.dart';
import '../services/session.dart';
import 'common.dart';
import 'push_status_card.dart';

/// Thông tin tài khoản + đăng xuất (dùng chung cho cả 3 vai trò).
class AccountView extends StatelessWidget {
  const AccountView({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Session.instance.user;
    if (user == null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 36,
                  child: Text(
                    user.fullName.isNotEmpty ? user.fullName[0].toUpperCase() : '?',
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
                const SizedBox(height: 12),
                Text(user.fullName, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Chip(label: Text(Role.label(user.role))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                InfoRow('Email', user.email),
                InfoRow('Điện thoại', user.phone ?? '—'),
                InfoRow('Máy chủ', AppConfig.baseUrl),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        const PushStatusCard(),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            if (await confirmDialog(context, 'Đăng xuất', 'Bạn muốn đăng xuất?')) {
              await Session.instance.logout();
            }
          },
          icon: const Icon(Icons.logout),
          label: const Text('Đăng xuất'),
        ),
      ],
    );
  }
}
