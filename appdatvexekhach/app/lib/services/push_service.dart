import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:onesignal_flutter/onesignal_flutter.dart';

import '../models/models.dart';
import 'api_client.dart';
import 'app_config.dart';
import 'session.dart';

/// Android: FCM là kênh chính; OneSignal được liên kết sẵn để backend có thể dự phòng.
/// Dùng phiên hiện có, không đọc hay lưu JWT thêm một lần vào bộ nhớ thường.
/// Mọi thao tác chạy nền, tuần tự hóa, lỗi push không cản trở đăng nhập/đặt vé.
class PushService extends ChangeNotifier with WidgetsBindingObserver {
  PushService._();
  static final instance = PushService._();
  static const appId = String.fromEnvironment('ONESIGNAL_APP_ID');

  bool firebaseReady = false;
  bool oneSignalReady = false;
  bool fcmRegistered = false;
  bool oneSignalLinked = false;
  bool? permissionGranted;
  String? firebaseError;
  String? oneSignalError;
  String? fcmToken;
  String? get oneSignalSubscriptionId =>
      oneSignalReady ? OneSignal.User.pushSubscription.id : null;

  bool _started = false;
  bool _initialized = false;
  String? _registeredKey;
  String? _registeredToken;
  String? _oneSignalKey;
  Future<void> _queue = Future.value();
  static const _androidNotifications = MethodChannel(
    'xekhach/system_notifications',
  );

  void start() {
    if (_started || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _started = true;
    Session.instance.addListener(_schedule);
    Session.instance.onSessionCleared = (token, url) {
      _enqueue(() => _unlink(token, url));
    };
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  void _enqueue(Future<void> Function() operation) {
    _queue = _queue.then((_) => operation()).catchError((Object _) {
      // Không ghi JWT/API key/token thiết bị ra log.
      debugPrint('[PUSH] Chưa đồng bộ được thiết bị.');
    });
  }

  void _schedule() => _enqueue(_sync);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  String? get _key {
    final user = Session.instance.user;
    final token = ApiClient.instance.token;
    return user == null || token == null
        ? null
        : '${AppConfig.baseUrl}|${user.id}';
  }

  Future<void> _init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      // Cấu hình native tự sinh từ google-services.json nếu thành viên đã cung cấp.
      await Firebase.initializeApp();
      firebaseReady = true;
      // Backend FCM hiện dùng registration token (không bật chế độ FID).
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh.listen((_) => _schedule());
      FirebaseMessaging.onMessage.listen((message) async {
        // OneSignal tự hiển thị; FCM foreground cần đăng thông báo hệ thống Android.
        if (Session.instance.user == null ||
            message.data.containsKey('custom') ||
            message.data.containsKey('os')) {
          return;
        }
        if (message.data['type'] == 'STAFF_BOOKING_PAID' &&
            Session.instance.user?.role != Role.staff) {
          return;
        }
        final notice = message.notification;
        if (notice == null) return;
        try {
          await _androidNotifications.invokeMethod<bool>('show', {
            'title': notice.title ?? 'Đặt vé xe khách',
            'body': notice.body ?? '',
            'messageId': message.messageId,
          });
        } catch (_) {
          debugPrint('[PUSH] Không hiển thị được thông báo hệ thống Android.');
        }
      });
    } catch (_) {
      firebaseError = 'Chưa cấu hình Firebase (google-services.json)';
    }

    if (appId.isEmpty) {
      oneSignalError = 'Chưa truyền ONESIGNAL_APP_ID khi chạy app';
    } else {
      try {
        await OneSignal.initialize(appId);
        oneSignalReady = true;
        OneSignal.User.pushSubscription.addObserver((_) => notifyListeners());
        OneSignal.Notifications.addPermissionObserver((granted) {
          permissionGranted = granted;
          notifyListeners();
          _schedule();
        });
      } catch (_) {
        oneSignalError = 'Không khởi tạo được OneSignal';
      }
    }
    notifyListeners();
  }

  Future<void> _sync() async {
    if (!Session.instance.ready) return;
    await _init();
    final key = _key;
    final jwt = ApiClient.instance.token;
    final url = AppConfig.baseUrl;
    final id = Session.instance.user?.id;
    if (key == null || jwt == null || id == null) {
      // SDK có thể nhớ tài khoản cũ sau khi tắt app/xoá phiên đăng nhập.
      if (oneSignalReady && _oneSignalKey == null) {
        try {
          await OneSignal.User.pushSubscription.optOut();
          await OneSignal.logout();
        } catch (_) {
          oneSignalError = 'Chưa huỷ liên kết OneSignal';
        }
      }
      if (firebaseReady) {
        try {
          await FirebaseMessaging.instance.setAutoInitEnabled(false);
          // ignore: deprecated_member_use
          await FirebaseMessaging.instance.deleteToken();
        } catch (_) {}
      }
      notifyListeners();
      return;
    }

    if (firebaseReady) {
      try {
        final messaging = FirebaseMessaging.instance;
        await messaging.setAutoInitEnabled(true);
        final settings = await messaging.getNotificationSettings();
        permissionGranted =
            settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
        // ignore: deprecated_member_use
        final token = await messaging.getToken().timeout(
          const Duration(seconds: 8),
        );
        if (_key != key) return;
        fcmToken = token;
        if (token == null) {
          fcmRegistered = false;
          firebaseError = 'Chưa lấy được FCM token';
        } else if (!fcmRegistered ||
            _registeredKey != key ||
            _registeredToken != token) {
          if (_registeredToken != null && _registeredKey == key) {
            await _deviceCall('DELETE', url, jwt, {'token': _registeredToken});
          }
          await _deviceCall('POST', url, jwt, {
            'token': token,
            'platform': 'android',
          });
          _registeredToken = token;
          _registeredKey = key;
          fcmRegistered = true;
          firebaseError = null;
        }
      } catch (_) {
        fcmRegistered = false;
        firebaseError = 'Chưa đăng ký được FCM với máy chủ; mở lại app để thử';
      }
    }

    if (oneSignalReady && _key == key) {
      try {
        if (_oneSignalKey != key) {
          await OneSignal.User.pushSubscription.optOut();
          await OneSignal.logout();
          final response = await _deviceCall(
            'GET',
            url,
            jwt,
            null,
            suffix: '/push-config',
          );
          if (_key != key) return;
          if (response['oneSignalAppId'] != appId) {
            oneSignalLinked = false;
            oneSignalError = 'App ID OneSignal trên app và máy chủ không khớp';
            notifyListeners();
            return;
          }
          await OneSignal.login(id.toString());
          _oneSignalKey = key;
          oneSignalLinked = true;
          oneSignalError = null;
        }
        permissionGranted = OneSignal.Notifications.permission;
        if (permissionGranted == true &&
            OneSignal.User.pushSubscription.optedIn != true) {
          await OneSignal.User.pushSubscription.optIn();
        }
      } catch (_) {
        oneSignalLinked = false;
        _oneSignalKey = null;
        oneSignalError = 'Chưa liên kết được OneSignal; mở lại app để thử';
      }
    }
    notifyListeners();
  }

  /// Gỡ thiết bị bằng token phiên cũ, không kích hoạt callback logout khi 401.
  Future<void> _unlink(String? jwt, String url) async {
    try {
      await _androidNotifications.invokeMethod<void>('clear');
    } catch (_) {}
    final token = _registeredToken ?? fcmToken;
    if (firebaseReady) {
      try {
        if (jwt != null && token != null) {
          await _deviceCall('DELETE', url, jwt, {'token': token});
        }
      } catch (_) {
        // Ngay cả khi server mất mạng, vẫn cố thu hồi token ở thiết bị.
      }
      try {
        await FirebaseMessaging.instance.setAutoInitEnabled(false);
        // ignore: deprecated_member_use
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {
        firebaseError = 'Chưa thu hồi được FCM token; cần có mạng';
      }
    }
    if (oneSignalReady) {
      try {
        await OneSignal.User.pushSubscription.optOut();
        await OneSignal.logout();
      } catch (_) {
        oneSignalError = 'Chưa huỷ liên kết OneSignal; cần có mạng';
      }
    }
    fcmToken = null;
    _registeredToken = null;
    _registeredKey = null;
    _oneSignalKey = null;
    fcmRegistered = false;
    oneSignalLinked = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> _deviceCall(
    String method,
    String url,
    String jwt,
    Map<String, dynamic>? body, {
    String suffix = '',
  }) async {
    final uri = Uri.parse('$url/api/devices$suffix');
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $jwt',
    };
    final response = await (switch (method) {
      'GET' => http.get(uri, headers: headers),
      'DELETE' => http.delete(uri, headers: headers, body: jsonEncode(body)),
      _ => http.post(uri, headers: headers, body: jsonEncode(body)),
    }).timeout(const Duration(seconds: 5));
    if (response.statusCode >= 400) throw StateError('Push API không khả dụng');
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<bool> requestPermission({bool openSettingsIfDenied = false}) async {
    try {
      if (oneSignalReady) {
        permissionGranted = await OneSignal.Notifications.requestPermission(
          openSettingsIfDenied,
        );
      } else if (firebaseReady) {
        final settings = await FirebaseMessaging.instance.requestPermission();
        permissionGranted =
            settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
      }
    } catch (_) {
      permissionGranted = false;
    }
    notifyListeners();
    _schedule();
    return permissionGranted == true;
  }
}
