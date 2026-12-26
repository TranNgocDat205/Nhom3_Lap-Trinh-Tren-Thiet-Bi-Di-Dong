import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'api_client.dart';
import 'app_config.dart';

/// Trạng thái đăng nhập dùng chung toàn app.
class Session extends ChangeNotifier {
  Session._() {
    ApiClient.instance.onUnauthorized = () => logout();
  }

  static final Session instance = Session._();

  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user';

  bool ready = false;
  AppUser? user;

  bool get isLoggedIn => user != null;

  /// Đọc phiên đăng nhập đã lưu, kiểm tra lại với server.
  Future<void> load() async {
    await AppConfig.load();
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    final userJson = prefs.getString(_userKey);
    if (token != null && userJson != null) {
      ApiClient.instance.token = token;
      user = AppUser.fromJson(jsonDecode(userJson) as Map<String, dynamic>);
      try {
        final me = await ApiClient.instance.get('/auth/me');
        user = AppUser.fromJson(me as Map<String, dynamic>);
        await prefs.setString(_userKey, jsonEncode(user!.toJson()));
      } on ApiException catch (e) {
        // Mất mạng thì vẫn giữ phiên cũ; token hỏng/khóa tài khoản thì đăng xuất
        if (e.statusCode == 401 || e.statusCode == 403) await _clear();
      }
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

  Future<void> _save(Map<String, dynamic> data) async {
    final token = data['token'] as String;
    user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
    ApiClient.instance.token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_userKey, jsonEncode(user!.toJson()));
    notifyListeners();
  }

  Future<void> _clear() async {
    user = null;
    ApiClient.instance.token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
  }
}
