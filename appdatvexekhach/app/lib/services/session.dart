import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'api_client.dart';
import 'app_config.dart';
import 'token_storage.dart';

/// Trạng thái đăng nhập dùng chung toàn app.
/// Token đăng nhập được lưu mã hóa qua [TokenStorage] (`flutter_secure_storage`),
/// còn thông tin cache của user được giữ trong [SharedPreferences].
class Session extends ChangeNotifier {
  Session._({TokenStorage? tokenStorage})
      : _tokenStorage = tokenStorage ?? TokenStorage.instance,
        _fetchMe = _defaultFetchMe {
    ApiClient.instance.onUnauthorized = () => logout();
  }

  @visibleForTesting
  Session.test({
    required TokenStorage tokenStorage,
    Future<dynamic> Function()? fetchMe,
  })  : _tokenStorage = tokenStorage,
        _fetchMe = fetchMe ?? _defaultFetchMe;

  static final Session instance = Session._();

  static const _legacyTokenKey = TokenStorage.tokenKey;
  static const _userKey = 'auth_user';

  static Future<dynamic> _defaultFetchMe() => ApiClient.instance.get('/auth/me');

  final TokenStorage _tokenStorage;
  final Future<dynamic> Function() _fetchMe;

  /// Hook dành cho push: nhận JWT cũ để gỡ liên kết thiết bị trước khi dùng tài khoản khác.
  /// Không thay đổi cách lưu token mã hóa; bản test Session không cần plugin push.
  void Function(String? oldToken, String serverUrl)? onSessionCleared;

  bool ready = false;
  AppUser? user;

  bool get isLoggedIn => user != null;

  /// Đọc phiên đăng nhập đã lưu (tự động migrate token cũ nếu có),
  /// sau đó kiểm tra lại với server.
  Future<void> load() async {
    await AppConfig.load();
    final prefs = await SharedPreferences.getInstance();
    final token = await _tokenStorage.readOrMigrateToken(
      prefs,
      legacyKey: _legacyTokenKey,
    );
    final userJson = prefs.getString(_userKey);
    if (token != null && userJson != null) {
      try {
        user = AppUser.fromJson(jsonDecode(userJson) as Map<String, dynamic>);
        ApiClient.instance.token = token;
      } catch (_) {
        await _clear();
      }
      if (user != null) {
        try {
          final me = await _fetchMe();
          user = AppUser.fromJson(me as Map<String, dynamic>);
          await prefs.setString(_userKey, jsonEncode(user!.toJson()));
        } on ApiException catch (e) {
          // Mất mạng thì vẫn giữ phiên cũ; token hỏng/khóa tài khoản thì đăng xuất
          if (e.statusCode == 401 || e.statusCode == 403) await _clear();
        }
      }
    } else if (token != null || userJson != null) {
      // Dữ liệu phiên không đồng bộ (ví dụ token bị xóa sau lỗi giải mã) -> dọn sạch để đăng nhập lại
      await _clear();
    }
    ready = true;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final data = await ApiClient.instance.post('/auth/login', {'email': email, 'password': password});
    await _save(data as Map<String, dynamic>);
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final data = await ApiClient.instance.post('/auth/register', {
      'fullName': fullName,
      'email': email,
      'phone': phone,
      'password': password,
    });
    await _save(data as Map<String, dynamic>);
  }

  Future<void> logout() async {
    await _clear();
    notifyListeners();
  }

  @visibleForTesting
  Future<void> saveForTest(Map<String, dynamic> data) => _save(data);

  Future<void> _save(Map<String, dynamic> data) async {
    final token = data['token'] as String;
    final nextUser = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    await _tokenStorage.writeToken(token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyTokenKey);
    await prefs.setString(_userKey, jsonEncode(nextUser.toJson()));
    user = nextUser;
    ApiClient.instance.token = token;
    notifyListeners();
  }

  Future<void> _clear() async {
    final oldToken = ApiClient.instance.token;
    user = null;
    ApiClient.instance.token = null;
    onSessionCleared?.call(oldToken, AppConfig.baseUrl);
    await _tokenStorage.clearToken();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyTokenKey);
    await prefs.remove(_userKey);
  }
}
