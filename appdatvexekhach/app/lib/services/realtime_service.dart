import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'app_config.dart';
import 'session.dart';

/// SSE thông báo thay đổi; REST vẫn là nguồn dữ liệu chính.
class RealtimeEvent {
  const RealtimeEvent(this.type, {this.tripId, this.bookingId});
  final String type;
  final int? tripId;
  final int? bookingId;

  bool get isSync => type == 'sync';
  bool get changesTrips => isSync || type == 'trip';
  bool get changesBookings => isSync || type == 'booking';
  bool get changesInbox => changesBookings || type == 'inbox';

  bool affectsTrip(int id) => isSync ||
      ((type == 'trip' || type == 'booking') && tripId == id);
  bool affectsBooking(int id) => isSync ||
      (type == 'booking' && bookingId == id);

  static RealtimeEvent? parse(String line) {
    if (!line.startsWith('data:')) return null;
    try {
      final json = jsonDecode(line.substring(5).trim()) as Map<String, dynamic>;
      final type = json['type'] as String;
      if (!['sync', 'trip', 'booking', 'inbox'].contains(type)) return null;
      return RealtimeEvent(type, tripId: (json['tripId'] as num?)?.toInt(),
          bookingId: (json['bookingId'] as num?)?.toInt());
    } catch (_) {
      return null;
    }
  }
}

class RealtimeService extends ChangeNotifier with WidgetsBindingObserver {
  RealtimeService._();
  static final instance = RealtimeService._();

  final _events = StreamController<RealtimeEvent>.broadcast();
  Stream<RealtimeEvent> get events => _events.stream;
  bool connected = false;

  bool _started = false;
  bool _foreground = true;
  String? _key;
  http.Client? _client;
  Timer? _retry;
  int _generation = 0;
  int _delay = 1;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    Session.instance.addListener(_sync);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _sync();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _foreground = false;
      _sync();
    }
  }

  void _setConnected(bool value) {
    if (connected == value) return;
    connected = value;
    notifyListeners();
  }

  void _sync() {
    final token = ApiClient.instance.token;
    final user = Session.instance.user;
    final key = _foreground && Session.instance.ready && user != null && token != null
        ? '${AppConfig.baseUrl}|${user.id}|${user.role}|$token'
        : null;
    if (_key == key) return;
    _generation++;
    _key = key;
    _retry?.cancel();
    _client?.close();
    _client = null;
    _setConnected(false);
    _delay = 1;
    if (key != null) unawaited(_connect(_generation, token!, AppConfig.baseUrl));
  }

  bool _current(int generation, String token) =>
      generation == _generation && _key != null &&
      _foreground && Session.instance.user != null &&
      ApiClient.instance.token == token;

  Future<void> _connect(int generation, String token, String baseUrl) async {
    if (!_current(generation, token)) return;
    final client = http.Client();
    _client = client;
    try {
      final request = http.Request('GET', Uri.parse('$baseUrl/api/realtime/events'));
      request.headers['Authorization'] = 'Bearer $token';
      request.headers['Accept'] = 'text/event-stream';
      final response = await client.send(request).timeout(const Duration(seconds: 12));
      if (!_current(generation, token)) return;
      if (response.statusCode == 401 || response.statusCode == 403) {
        await Session.instance.logout();
        return;
      }
      if (response.statusCode != 200 ||
          !(response.headers['content-type'] ?? '').contains('text/event-stream')) {
        throw StateError('Realtime không khả dụng');
      }
      await for (final line in response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 40))) {
        if (!_current(generation, token)) break;
        final event = RealtimeEvent.parse(line);
        if (event != null) {
          _delay = 1;
          _setConnected(true);
          _events.add(event);
        }
      }
    } catch (_) {
      // Mất mạng, timeout hoặc backend cũ: tự nối lại, REST/push vẫn hoạt động.
    } finally {
      client.close();
      if (_current(generation, token)) {
        _client = null;
        _setConnected(false);
        final delay = _delay;
        _delay = (_delay * 2).clamp(1, 30).toInt();
        _retry = Timer(Duration(seconds: delay),
            () => unawaited(_connect(generation, token, baseUrl)));
      }
    }
  }
}

/// Gộp các sự kiện liên tiếp (giữ ghế + cập nhật đơn) để chỉ tải REST một lần.
/// Mỗi màn hình dispose watcher khi rời màn hình.
class RealtimeWatcher {
  RealtimeWatcher(bool Function(RealtimeEvent) filter, VoidCallback reload) {
    _subscription = RealtimeService.instance.events.listen((event) {
      if (!filter(event)) return;
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 200), reload);
    });
  }

  late final StreamSubscription<RealtimeEvent> _subscription;
  Timer? _timer;

  void dispose() {
    _timer?.cancel();
    unawaited(_subscription.cancel());
  }
}
