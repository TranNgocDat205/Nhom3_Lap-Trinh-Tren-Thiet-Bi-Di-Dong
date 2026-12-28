import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import '../../widgets/push_status_card.dart';

/// Admin gửi thông báo đẩy cho khách qua Firebase (FCM) hoặc OneSignal và xem lịch sử gửi.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();

  String _channel = 'FCM';
  String _audience = 'ALL_CUSTOMERS';
  int? _tripId;
  bool _sending = false;

  bool _loading = true;
  String? _error;
  bool _fcmConfigured = false;
  bool _oneSignalConfigured = false;
  List<_LogItem> _logs = const [];
  List<Trip> _trips = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiClient.instance.get('/admin/notifications') as Map<String, dynamic>;
      final trips = await ApiClient.instance.get('/admin/trips') as List;
      if (!mounted) return;
      final channels = data['channels'] as Map<String, dynamic>;
      setState(() {
        _fcmConfigured = channels['fcm'] == true;
        _oneSignalConfigured = channels['onesignal'] == true;
        _logs = (data['logs'] as List).map((e) => _LogItem.fromJson(e as Map<String, dynamic>)).toList();
        _trips = trips
            .map((e) => Trip.fromJson(e as Map<String, dynamic>))
            .where((t) => t.status == 'SCHEDULED')
            .toList();
        if (_tripId != null && !_trips.any((t) => t.id == _tripId)) _tripId = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _send() async {
    if (_title.text.trim().length < 2 || _body.text.trim().length < 2) {
      showMessage(context, 'Nhập tiêu đề và nội dung', error: true);
      return;
    }
    if (_audience == 'TRIP_PASSENGERS' && _tripId == null) {
      showMessage(context, 'Chọn chuyến xe', error: true);
      return;
    }
    setState(() => _sending = true);
    try {
      final r = await ApiClient.instance.post('/admin/notifications', {
        'channel': _channel,
        'audience': _audience,
        if (_tripId != null && _audience == 'TRIP_PASSENGERS') 'tripId': _tripId,
        'title': _title.text.trim(),
        'body': _body.text.trim(),
      }) as Map<String, dynamic>;
      if (!mounted) return;
      final sent = (r['sent'] as num? ?? 0).toInt();
      final recipients = (r['recipients'] as num? ?? 0).toInt();
      final error = r['error'] as String?;
      if (sent > 0) {
        showMessage(context, 'Đã gửi qua ${_channelLabel(r['channel'] as String?)}: $sent/$recipients người nhận'
            '${error != null ? ' ($error)' : ''}');
        _title.clear();
        _body.clear();
      } else {
        showMessage(context, 'Chưa gửi được: ${error ?? 'không rõ lý do'}', error: true);
      }
      _load();
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _channelLabel(String? c) => switch (c) {
        'FCM' => 'Firebase (FCM)',
        'ONESIGNAL' => 'OneSignal',
        _ => 'không có kênh',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo đẩy'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'Tải lại')],
      ),
      body: _loading
          ? const LoadingView()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _serverStatus(),
                      const SizedBox(height: 8),
                      _form(),
                      const SizedBox(height: 16),
                      Text('Lịch sử gửi', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      if (_logs.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Chưa gửi thông báo nào', textAlign: TextAlign.center),
                        ),
                      for (final log in _logs) _LogTile(log: log),
                      const SizedBox(height: 8),
                      const PushStatusCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _serverStatus() {
    Widget chip(String label, bool ok) => Chip(
          avatar: Icon(ok ? Icons.check_circle : Icons.cancel, color: ok ? Colors.green : Colors.red, size: 18),
          label: Text('$label: ${ok ? 'đã cấu hình' : 'chưa cấu hình'}'),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Cấu hình ở máy chủ (backend/.env)', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              chip('Firebase', _fcmConfigured),
              chip('OneSignal', _oneSignalConfigured),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _form() {
    final configured = _channel == 'FCM' ? _fcmConfigured : _oneSignalConfigured;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Kênh gửi', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'FCM', label: Text('Firebase'), icon: Icon(Icons.local_fire_department)),
                ButtonSegment(value: 'ONESIGNAL', label: Text('OneSignal'), icon: Icon(Icons.notifications)),
              ],
              selected: {_channel},
              onSelectionChanged: (s) => setState(() => _channel = s.first),
            ),
            if (!configured)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _channel == 'FCM'
                      ? 'Máy chủ chưa có FIREBASE_SERVICE_ACCOUNT nên chưa gửi được qua Firebase.'
                      : 'Máy chủ chưa có ONESIGNAL_APP_ID / ONESIGNAL_REST_API_KEY nên chưa gửi được qua OneSignal.',
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
            const SizedBox(height: 12),
            const Text('Người nhận', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'ALL_CUSTOMERS', label: Text('Mọi khách hàng')),
                ButtonSegment(value: 'TRIP_PASSENGERS', label: Text('Khách 1 chuyến')),
              ],
              selected: {_audience},
              onSelectionChanged: (s) => setState(() => _audience = s.first),
            ),
            if (_audience == 'TRIP_PASSENGERS') ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: _tripId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Chuyến xe'),
                items: [
                  for (final t in _trips)
                    DropdownMenuItem(
                      value: t.id,
                      child: Text(
                        '${formatDateTime(t.departureTime)} · ${t.route.name} · đã đặt ${t.totalSeats - t.availableSeats}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _tripId = v),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Tiêu đề', hintText: 'Ví dụ: Khuyến mãi cuối tuần'),
            ),
            TextField(
              controller: _body,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Nội dung'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
              label: Text('Gửi qua ${_channelLabel(_channel)}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogItem {
  _LogItem({
    required this.channel,
    required this.audience,
    required this.title,
    required this.body,
    required this.recipients,
    required this.sent,
    required this.failed,
    required this.createdAt,
    this.error,
    this.createdByName,
  });

  final String channel;
  final String audience;
  final String title;
  final String body;
  final int recipients;
  final int sent;
  final int failed;
  final String? error;
  final String? createdByName;
  final DateTime createdAt;

  factory _LogItem.fromJson(Map<String, dynamic> j) => _LogItem(
        channel: j['channel'] as String,
        audience: j['audience'] as String,
        title: j['title'] as String,
        body: j['body'] as String,
        recipients: (j['recipients'] as num? ?? 0).toInt(),
        sent: (j['sent'] as num? ?? 0).toInt(),
        failed: (j['failed'] as num? ?? 0).toInt(),
        error: j['error'] as String?,
        createdByName: j['createdByName'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
      );

  String get audienceLabel {
    if (audience == 'ALL_CUSTOMERS') return 'Mọi khách hàng';
    if (audience.startsWith('TRIP:')) return 'Khách chuyến #${audience.substring(5)}';
    if (audience.startsWith('BOOKING:')) return 'Vé ${audience.substring(8)}';
    return audience;
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.log});

  final _LogItem log;

  @override
  Widget build(BuildContext context) {
    final ok = log.sent > 0;
    final channel = switch (log.channel) {
      'FCM' => 'Firebase',
      'ONESIGNAL' => 'OneSignal',
      _ => 'Không gửi',
    };
    return Card(
      child: ListTile(
        leading: Icon(ok ? Icons.mark_email_read_outlined : Icons.error_outline, color: ok ? Colors.green : Colors.red),
        title: Text(log.title),
        subtitle: Text(
          [
            log.body,
            '$channel · ${log.audienceLabel} · ${log.sent}/${log.recipients} người nhận',
            '${formatDateTime(log.createdAt)} · ${log.createdByName ?? 'Hệ thống tự gửi'}',
            if (log.error != null) 'Lỗi: ${log.error}',
          ].join('\n'),
        ),
        isThreeLine: true,
      ),
    );
  }
}
