import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AuthSession {
  const AuthSession({required this.accessToken, required this.refreshToken, required this.user});
  final String accessToken, refreshToken;
  final Map<String, dynamic> user;

  bool get isGuest => user['isGuest'] == true;
  String get userId => user['id'] as String;
  String get username => (user['username'] as String?) ?? 'Adventurer';
  bool get isAdmin => user['role'] == 'admin';

  factory AuthSession.fromApi(dynamic body) => AuthSession(
        accessToken: body['accessToken'] as String,
        refreshToken: body['refreshToken'] as String,
        user: Map<String, dynamic>.from(body['user'] as Map),
      );

  Map<String, dynamic> toJson() => {'accessToken': accessToken, 'refreshToken': refreshToken, 'user': user};
}

/// Tokens live in the platform keystore, never in plain SharedPreferences.
class TokenStore {
  static const _storage = FlutterSecureStorage();
  static const _key = 'sidequest_session';

  static Future<AuthSession?> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      return AuthSession.fromApi(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(AuthSession? s) async {
    if (s == null) {
      await _storage.delete(key: _key);
    } else {
      await _storage.write(key: _key, value: jsonEncode(s.toJson()));
    }
  }
}
