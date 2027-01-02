import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_config.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Gọi REST API backend, tự gắn token đăng nhập.
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  String? token;

  /// Gọi khi server trả 401 (token hết hạn) để đăng xuất.
  void Function()? onUnauthorized;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('${AppConfig.baseUrl}/api$path').replace(queryParameters: query);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send(() => http.get(_uri(path, query), headers: _headers));

  Future<dynamic> post(String path, [Map<String, dynamic>? body]) {
    // Gửi thông báo/huỷ chuyến có thể cần đợi thêm lượt gửi qua OneSignal.
    final waitsForPush = path == '/admin/notifications' ||
        (path.startsWith('/admin/trips/') && path.endsWith('/cancel'));
    return _send(
      () => http.post(_uri(path), headers: _headers, body: jsonEncode(body ?? {})),
      timeout: Duration(seconds: waitsForPush ? 90 : 20),
    );
  }

  Future<dynamic> patch(String path, Map<String, dynamic> body) =>
      _send(() => http.patch(_uri(path), headers: _headers, body: jsonEncode(body)));

  Future<dynamic> _send(
    Future<http.Response> Function() call, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final requestToken = token;
    http.Response res;
    try {
      res = await call().timeout(timeout);
    } on TimeoutException {
      throw ApiException(0, 'Máy chủ không phản hồi (${AppConfig.baseUrl})');
    } catch (_) {
      throw ApiException(0, 'Không kết nối được máy chủ ${AppConfig.baseUrl}');
    }

    dynamic data;
    final text = utf8.decode(res.bodyBytes);
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = null;
      }
    }

    if (res.statusCode >= 400) {
      final message = data is Map && data['message'] is String
          ? data['message'] as String
          : 'Lỗi ${res.statusCode}';
      if (res.statusCode == 401 && requestToken != null && token == requestToken) {
        onUnauthorized?.call();
      }
      throw ApiException(res.statusCode, message);
    }
    return data;
  }
}
