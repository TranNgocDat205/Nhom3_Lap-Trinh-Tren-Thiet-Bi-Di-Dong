import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'realtime_service.dart';

class StaffNotice {
  const StaffNotice({
    required this.bookingId, required this.code, required this.route,
    required this.seatCount, required this.createdAt, required this.read,
  });

  final int bookingId;
  final String code, route;
  final int seatCount;
  final DateTime createdAt;
  final bool read;

  factory StaffNotice.fromJson(Map<String, dynamic> json) => StaffNotice(
    bookingId: (json['bookingId'] as num).toInt(),
    code: json['code'] as String,
    route: json['route'] as String,
    seatCount: (json['seatCount'] as num).toInt(),
    createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    read: json['readAt'] != null,
  );
}

/// Chỉ sống trong StaffHome. Không cache dữ liệu của nhân viên vào phiên khách.
class StaffInbox extends ChangeNotifier {
  StaffInbox() {
    _realtime = RealtimeWatcher((event) => event.changesInbox, () {
      refresh();
    });
  }

  late final RealtimeWatcher _realtime;
  final _token = ApiClient.instance.token;
  List<StaffNotice> items = [];
  int unread = 0;
  String? error;
  bool loading = false;
  bool marking = false;
  bool _disposed = false;
  bool _pending = false;
  bool get _active => !_disposed && _token == ApiClient.instance.token;

  Future<void> refresh() async {
    if (!_active) return;
    if (loading) {
      _pending = true;
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await ApiClient.instance.get('/staff/inbox') as Map<String, dynamic>;
      if (!_active) return;
      items = (data['items'] as List)
          .map((item) => StaffNotice.fromJson(item as Map<String, dynamic>)).toList();
      unread = (data['unread'] as num).toInt();
    } catch (e) {
      if (_active) error = e.toString();
    } finally {
      if (_active) {
        loading = false;
        notifyListeners();
        if (_pending) {
          _pending = false;
          refresh();
        }
      }
    }
  }

  Future<void> markRead([int? bookingId]) async {
    if (!_active || marking) return;
    marking = true;
    notifyListeners();
    try {
      await ApiClient.instance.post(bookingId == null
          ? '/staff/inbox/read-all' : '/staff/inbox/$bookingId/read');
      if (_active) await refresh();
    } finally {
      if (_active) {
        marking = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _realtime.dispose();
    super.dispose();
  }
}
