import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xekhach_app/services/api_client.dart';
import 'package:xekhach_app/services/session.dart';
import 'package:xekhach_app/services/token_storage.dart';

class _FaultySecureStorage extends FlutterSecureStorage {
  _FaultySecureStorage({
    Map<String, String>? initial,
    this.throwOnRead = false,
    this.failFirstWrite = false,
    this.throwOnDelete = false,
  }) : data = Map<String, String>.from(initial ?? {});

  final Map<String, String> data;
  bool throwOnRead;
  bool failFirstWrite;
  bool throwOnDelete;
  int deleteAllCount = 0;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnRead) {
      throw PlatformException(
        code: 'BadPaddingException',
        message: 'Simulated Keystore decryption failure',
      );
    }
    return data[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failFirstWrite) {
      failFirstWrite = false;
      throw PlatformException(
        code: 'KeyStoreException',
        message: 'Simulated corrupted Keystore entry',
      );
    }
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwOnDelete) {
      throw PlatformException(
        code: 'KeyStoreException',
        message: 'Simulated delete failure',
      );
    }
    data.remove(key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deleteAllCount++;
    data.clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleUserJson = {
    'id': 7,
    'fullName': 'Nguyễn Thanh Hiếu',
    'email': 'hieu@xekhach.vn',
    'phone': '0901234567',
    'role': 'CUSTOMER',
  };

  setUp(() {
    ApiClient.instance.token = null;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('TokenStorage', () {
    test('lưu, đọc và xóa token bằng FlutterSecureStorage', () async {
      final tokenStorage = TokenStorage();

      expect(await tokenStorage.readToken(), isNull);

      await tokenStorage.writeToken('jwt-secure-token-123');
      expect(await tokenStorage.readToken(), 'jwt-secure-token-123');

      await tokenStorage.clearToken();
      expect(await tokenStorage.readToken(), isNull);
    });

    test('tự động migrate token cũ từ SharedPreferences rồi xóa bản plain-text', () async {
      SharedPreferences.setMockInitialValues({
        TokenStorage.tokenKey: 'legacy-jwt-token',
      });
      final prefs = await SharedPreferences.getInstance();
      final tokenStorage = TokenStorage();

      final token = await tokenStorage.readOrMigrateToken(prefs);

      expect(token, 'legacy-jwt-token');
      expect(await tokenStorage.readToken(), 'legacy-jwt-token');
      expect(prefs.getString(TokenStorage.tokenKey), isNull);
    });

    test('ưu tiên token trong secure storage và dọn token plain-text còn sót', () async {
      FlutterSecureStorage.setMockInitialValues({
        TokenStorage.tokenKey: 'new-secure-token',
      });
      SharedPreferences.setMockInitialValues({
        TokenStorage.tokenKey: 'stale-plain-token',
      });
      final prefs = await SharedPreferences.getInstance();
      final tokenStorage = TokenStorage();

      final token = await tokenStorage.readOrMigrateToken(prefs);

      expect(token, 'new-secure-token');
      expect(prefs.getString(TokenStorage.tokenKey), isNull);
    });

    test('bắt lỗi giải mã Keystore khi đọc: tự xóa kho hỏng và trả về null', () async {
      final fake = _FaultySecureStorage(
        initial: {TokenStorage.tokenKey: 'corrupted-ciphertext'},
        throwOnRead: true,
      );
      final tokenStorage = TokenStorage(storage: fake);

      final token = await tokenStorage.readToken();

      expect(token, isNull);
      expect(fake.deleteAllCount, 1);
      expect(fake.data, isEmpty);
    });

    test('tự khôi phục và thử ghi lại khi gặp lỗi Keystore ở lần ghi đầu', () async {
      final fake = _FaultySecureStorage(failFirstWrite: true);
      final tokenStorage = TokenStorage(storage: fake);

      await tokenStorage.writeToken('fresh-jwt-token');

      expect(fake.deleteAllCount, 1);
      expect(fake.data[TokenStorage.tokenKey], 'fresh-jwt-token');
    });

    test('không văng ngoại lệ khi xóa token gặp PlatformException', () async {
      final fake = _FaultySecureStorage(
        initial: {TokenStorage.tokenKey: 'old-token'},
        throwOnDelete: true,
      );
      final tokenStorage = TokenStorage(storage: fake);

      await tokenStorage.clearToken();

      expect(fake.deleteAllCount, 1);
      expect(fake.data, isEmpty);
    });
  });

  group('Session với TokenStorage', () {
    test('lưu token vào secure storage (không lưu vào SharedPreferences) và giữ user cache ở SharedPreferences', () async {
      final tokenStorage = TokenStorage();
      final session = Session.test(tokenStorage: tokenStorage);

      await session.saveForTest({
        'token': 'jwt-after-login',
        'user': sampleUserJson,
      });

      final prefs = await SharedPreferences.getInstance();
      expect(await tokenStorage.readToken(), 'jwt-after-login');
      expect(prefs.getString(TokenStorage.tokenKey), isNull);
      expect(prefs.getString('auth_user'), isNotNull);
      expect(ApiClient.instance.token, 'jwt-after-login');
      expect(session.user?.email, 'hieu@xekhach.vn');
    });

    test('load() tự động migrate token cũ và cập nhật thông tin user từ /auth/me', () async {
      SharedPreferences.setMockInitialValues({
        TokenStorage.tokenKey: 'legacy-session-token',
        'auth_user': jsonEncode(sampleUserJson),
      });
      final tokenStorage = TokenStorage();
      final session = Session.test(
        tokenStorage: tokenStorage,
        fetchMe: () async => {
          ...sampleUserJson,
          'fullName': 'Nguyễn Thanh Hiếu (Updated)',
        },
      );

      await session.load();

      final prefs = await SharedPreferences.getInstance();
      expect(session.ready, isTrue);
      expect(session.isLoggedIn, isTrue);
      expect(session.user?.fullName, 'Nguyễn Thanh Hiếu (Updated)');
      expect(ApiClient.instance.token, 'legacy-session-token');
      expect(await tokenStorage.readToken(), 'legacy-session-token');
      expect(prefs.getString(TokenStorage.tokenKey), isNull);
    });

    test('load() dọn sạch auth_user cũ khi giải mã token thất bại để yêu cầu đăng nhập lại', () async {
      SharedPreferences.setMockInitialValues({
        'auth_user': jsonEncode(sampleUserJson),
      });
      final fake = _FaultySecureStorage(
        initial: {TokenStorage.tokenKey: 'corrupted'},
        throwOnRead: true,
      );
      final session = Session.test(
        tokenStorage: TokenStorage(storage: fake),
        fetchMe: () async => fail('Không được gọi /auth/me khi không có token'),
      );

      await session.load();

      final prefs = await SharedPreferences.getInstance();
      expect(session.ready, isTrue);
      expect(session.isLoggedIn, isFalse);
      expect(ApiClient.instance.token, isNull);
      expect(prefs.getString('auth_user'), isNull);
    });

    test('load() xóa cả token mã hóa lẫn auth_user khi server trả 401', () async {
      FlutterSecureStorage.setMockInitialValues({
        TokenStorage.tokenKey: 'expired-jwt',
      });
      SharedPreferences.setMockInitialValues({
        'auth_user': jsonEncode(sampleUserJson),
      });
      final tokenStorage = TokenStorage();
      final session = Session.test(
        tokenStorage: tokenStorage,
        fetchMe: () async => throw ApiException(401, 'Token hết hạn'),
      );

      await session.load();

      final prefs = await SharedPreferences.getInstance();
      expect(session.isLoggedIn, isFalse);
      expect(ApiClient.instance.token, isNull);
      expect(await tokenStorage.readToken(), isNull);
      expect(prefs.getString('auth_user'), isNull);
    });

    test('logout() xóa sạch token mã hóa và auth_user', () async {
      final tokenStorage = TokenStorage();
      final session = Session.test(tokenStorage: tokenStorage);
      await session.saveForTest({
        'token': 'active-jwt',
        'user': sampleUserJson,
      });

      await session.logout();

      final prefs = await SharedPreferences.getInstance();
      expect(session.isLoggedIn, isFalse);
      expect(ApiClient.instance.token, isNull);
      expect(await tokenStorage.readToken(), isNull);
      expect(prefs.getString('auth_user'), isNull);
    });
  });
}
