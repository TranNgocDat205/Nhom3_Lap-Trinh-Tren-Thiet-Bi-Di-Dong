import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lưu trữ JWT token đăng nhập an toàn bằng [FlutterSecureStorage]
/// (mã hóa bằng Android Keystore / iOS Keychain).
class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? _defaultStorage;

  static const String tokenKey = 'auth_token';

  static const FlutterSecureStorage _defaultStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static final TokenStorage instance = TokenStorage();

  final FlutterSecureStorage _storage;

  /// Đọc token đã mã hóa. Nếu Keystore/dữ liệu mã hóa bị lỗi giải mã,
  /// tự động dọn sạch dữ liệu hỏng và trả về `null` để người dùng đăng nhập lại.
  Future<String?> readToken() async {
    try {
      final value = await _storage.read(key: tokenKey);
      if (value == null || value.isEmpty) return null;
      return value;
    } on PlatformException {
      await _resetCorruptedStorage();
      return null;
    }
  }

  /// Mã hóa và lưu token. Nếu gặp lỗi Keystore hỏng khi ghi lần đầu,
  /// tự động xóa dữ liệu cũ bị hỏng rồi thử ghi lại 1 lần.
  Future<void> writeToken(String token) async {
    try {
      await _storage.write(key: tokenKey, value: token);
    } on PlatformException {
      await _resetCorruptedStorage();
      await _storage.write(key: tokenKey, value: token);
    }
  }

  /// Xóa token khỏi secure storage một cách an toàn.
  Future<void> clearToken() async {
    try {
      await _storage.delete(key: tokenKey);
    } on PlatformException {
      await _resetCorruptedStorage();
    }
  }

  /// Đọc token từ secure storage; nếu chưa có nhưng còn token bản cũ
  /// dạng plain-text trong [SharedPreferences], tự động chuyển sang
  /// secure storage rồi xóa bản cũ.
  Future<String?> readOrMigrateToken(
    SharedPreferences prefs, {
    String legacyKey = tokenKey,
  }) async {
    final secureToken = await readToken();
    final legacyToken = prefs.getString(legacyKey);

    if (secureToken != null) {
      if (legacyToken != null) {
        await prefs.remove(legacyKey);
      }
      return secureToken;
    }

    if (legacyToken != null && legacyToken.isNotEmpty) {
      try {
        await writeToken(legacyToken);
        await prefs.remove(legacyKey);
        return legacyToken;
      } on PlatformException {
        await prefs.remove(legacyKey);
        return null;
      }
    }

    if (legacyToken != null) {
      await prefs.remove(legacyKey);
    }
    return null;
  }

  Future<void> _resetCorruptedStorage() async {
    try {
      await _storage.delete(key: tokenKey);
    } on PlatformException {
      // Bỏ qua lỗi khi xóa khóa đơn lẻ, thử xóa toàn bộ kho mã hóa.
    }
    try {
      await _storage.deleteAll();
    } on PlatformException {
      // Không để ứng dụng crash nếu Keystore tạm thời không khả dụng.
    }
  }
}
