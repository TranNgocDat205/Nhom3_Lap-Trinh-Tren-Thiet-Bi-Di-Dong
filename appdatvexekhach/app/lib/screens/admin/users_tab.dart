import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../services/session.dart';
import '../../widgets/common.dart';

/// Phân quyền: admin xem người dùng, đổi vai trò, khoá tài khoản, tạo tài khoản nhân viên.
class UsersTab extends StatefulWidget {
  const UsersTab({super.key});

  @override
  State<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<UsersTab> {
  late Future<List<AppUser>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<AppUser>> _load() async {
    final data = await ApiClient.instance.get('/admin/users') as List;
    return data.map((e) => AppUser.fromJson(e as Map<String, dynamic>)).toList();
  }

  void _reload() {
    if (!mounted) return;
    final future = _load();
    setState(() {
      _future = future;
    });
  }

  Future<void> _update(AppUser u, Map<String, dynamic> body, String done) async {
    try {
      await ApiClient.instance.patch('/admin/users/${u.id}', body);
      if (mounted) showMessage(context, done);
      _reload();
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    }
  }

  Future<void> _create() async {
    final created = await showDialog<bool>(context: context, builder: (_) => const _CreateUserDialog());
    if (created == true) {
      if (mounted) showMessage(context, 'Đã tạo tài khoản');
      _reload();
    }
  }

  IconData _icon(String role) => switch (role) {
        Role.admin => Icons.admin_panel_settings,
        Role.staff => Icons.badge,
        _ => Icons.person,
      };

  @override
  Widget build(BuildContext context) {
    final me = Session.instance.user;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.person_add),
        label: const Text('Tạo tài khoản'),
      ),
      body: FutureBuilder<List<AppUser>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) return ErrorView(message: snap.error.toString(), onRetry: _reload);
          final users = snap.data!;
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: users.length,
            itemBuilder: (_, i) {
              final u = users[i];
              final isMe = u.id == me?.id;
              return ListTile(
                leading: CircleAvatar(child: Icon(_icon(u.role))),
                title: Text(u.fullName + (isMe ? ' (bạn)' : ''),
                    style: TextStyle(decoration: u.isActive ? null : TextDecoration.lineThrough)),
                subtitle: Text('${u.email}\n${Role.label(u.role)}${u.isActive ? '' : ' · ĐÃ KHOÁ'}'),
                isThreeLine: true,
                trailing: isMe
                    ? null
                    : PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'lock') {
                            _update(u, {'isActive': !u.isActive}, u.isActive ? 'Đã khoá tài khoản' : 'Đã mở khoá');
                          } else {
                            _update(u, {'role': action}, 'Đã đổi vai trò thành ${Role.label(action)}');
                          }
                        },
                        itemBuilder: (_) => [
                          for (final r in [Role.customer, Role.staff, Role.admin])
                            if (r != u.role) PopupMenuItem(value: r, child: Text('Đổi thành ${Role.label(r)}')),
                          const PopupMenuDivider(),
                          PopupMenuItem(value: 'lock', child: Text(u.isActive ? 'Khoá tài khoản' : 'Mở khoá')),
                        ],
                      ),
              );
            },
          );
        },
      ),
    );
  }
}

class _CreateUserDialog extends StatefulWidget {
  const _CreateUserDialog();

  @override
  State<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends State<_CreateUserDialog> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String _role = Role.staff;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password]) {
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
      await ApiClient.instance.post('/admin/users', {
        'fullName': _name.text.trim(),
        'email': _email.text.trim(),
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
        'password': _password.text,
        'role': _role,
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
      title: const Text('Tạo tài khoản'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: Role.staff, label: Text('Nhân viên')),
                ButtonSegment(value: Role.admin, label: Text('Admin')),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 12),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Họ tên')),
            const SizedBox(height: 8),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại (không bắt buộc)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Mật khẩu (tối thiểu 6 ký tự)'),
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
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Tạo')),
      ],
    );
  }
}
