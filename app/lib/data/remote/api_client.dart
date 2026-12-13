import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/config.dart';

class ApiException implements Exception {
  ApiException(this.status, this.code, this.message);
  final int status;
  final String code;
  final String message;
  @override
  String toString() => message;
}

/// No connectivity / server unreachable. Callers should fall back to offline behaviour.
class NetworkException implements Exception {
  NetworkException(this.message);
  final String message;
  @override
  String toString() => 'You appear to be offline';
}

class ApiClient {
  ApiClient({required this.token, required this.refresh});

  final String? Function() token;
  final Future<bool> Function() refresh;
  final http.Client _http = http.Client();

  Future<dynamic> get(String path, {Map<String, String>? query, bool auth = true}) => _send('GET', path, query: query, auth: auth);
  Future<dynamic> post(String path, {Object? body, bool auth = true}) => _send('POST', path, body: body ?? const {}, auth: auth);
  Future<dynamic> put(String path, {Object? body}) => _send('PUT', path, body: body ?? const {});
  Future<dynamic> patch(String path, {Object? body}) => _send('PATCH', path, body: body ?? const {});
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, String>? query, bool auth = true, bool retried = false}) async {
    var uri = Uri.parse('${AppConfig.apiBaseUrl}/v1$path');
    if (query != null && query.isNotEmpty) uri = uri.replace(queryParameters: query);
    final req = http.Request(method, uri);
    req.headers['content-type'] = 'application/json';
    final t = token();
    if (auth && t != null) req.headers['authorization'] = 'Bearer $t';
    if (body != null) req.body = jsonEncode(body);

    final http.Response res;
    try {
      final streamed = await _http.send(req).timeout(const Duration(seconds: 15));
      res = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw NetworkException('timeout');
    } on SocketException catch (e) {
      throw NetworkException(e.message);
    } on http.ClientException catch (e) {
      throw NetworkException(e.message);
    }

    if (res.statusCode == 401 && auth && !retried && t != null) {
      if (await refresh()) return _send(method, path, body: body, query: query, auth: auth, retried: true);
    }

    dynamic decoded;
    if (res.body.isNotEmpty) {
      try {
        decoded = jsonDecode(res.body);
      } catch (_) {
        decoded = null;
      }
    }
    if (res.statusCode >= 400) {
      final err = decoded is Map ? decoded['error'] : null;
      throw ApiException(
        res.statusCode,
        (err is Map ? err['code'] : null)?.toString() ?? 'http_${res.statusCode}',
        (err is Map ? err['message'] : null)?.toString() ?? 'Request failed (${res.statusCode})',
      );
    }
    return decoded;
  }
}
