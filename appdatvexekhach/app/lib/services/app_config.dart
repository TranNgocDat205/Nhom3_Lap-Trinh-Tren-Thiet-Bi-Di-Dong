import 'package:shared_preferences/shared_preferences.dart';

/// Địa chỉ backend. Mặc định:
///  - lấy từ --dart-define=API_BASE_URL=... nếu có
///  - nếu không: http://10.0.2.2:3000 (máy ảo Android trỏ về máy tính)
/// Có thể đổi ngay trong app ở màn hình đăng nhập (biểu tượng bánh răng).
class AppConfig {
  AppConfig._();

  static const String _defaultBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:3000');
  static const String _prefsKey = 'api_base_url';

  static String baseUrl = _defaultBaseUrl;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString(_prefsKey) ?? _defaultBaseUrl;
  }

  static Future<void> setBaseUrl(String url) async {
    var clean = url.trim();
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    baseUrl = clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, clean);
  }
}
