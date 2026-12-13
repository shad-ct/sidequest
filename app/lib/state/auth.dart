import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/config.dart';
import '../data/remote/token_store.dart';
import 'providers.dart';
import 'settings.dart';

/// Overridden in main() with the session loaded from secure storage.
final initialSessionProvider = Provider<AuthSession?>((ref) => null);

/// null  = local-only guest (the app works fully offline without any account)
/// guest = anonymous server account (backup + sync, no social features)
/// registered = email account (social features unlocked)
class AuthController extends Notifier<AuthSession?> {
  Future<bool>? _refreshing;

  @override
  AuthSession? build() => ref.read(initialSessionProvider);

  bool get isRegistered => state != null && !state!.isGuest;

  Future<void> _set(AuthSession? s) async {
    state = s;
    await TokenStore.save(s);
  }

  /// Creates an anonymous guest account the first time we're online, so progress can be backed up.
  Future<void> ensureGuestSession() async {
    if (state != null) return;
    final body = await ref.read(apiClientProvider).post('/auth/guest', body: {'language': ref.read(settingsProvider).language}, auth: false);
    await _set(AuthSession.fromApi(body));
  }

  /// If currently a guest, upgrades that account in place (progress kept). Otherwise creates a new account.
  Future<void> register({required String email, required String password, required String username}) async {
    final api = ref.read(apiClientProvider);
    final payload = {'email': email, 'password': password, 'username': username};
    final body = (state?.isGuest ?? false) ? await api.post('/auth/upgrade', body: payload) : await api.post('/auth/register', body: payload, auth: false);
    await _set(AuthSession.fromApi(body));
  }

  Future<void> login({required String email, required String password}) async {
    final body = await ref.read(apiClientProvider).post('/auth/login', body: {'email': email, 'password': password}, auth: false);
    await _set(AuthSession.fromApi(body));
    // Pull the full history for this account on the next sync.
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(clearLastPull: true, serverAchievements: {}));
  }

  /// Local progress stays on the device after logout.
  Future<void> logout() async {
    final s = state;
    if (s != null) {
      try {
        await ref.read(apiClientProvider).post('/auth/logout', body: {'refreshToken': s.refreshToken}, auth: false);
      } catch (_) {}
    }
    await _set(null);
    ref.read(settingsProvider.notifier).update((st) => st.copyWith(discoverable: false, clearLastPull: true, serverAchievements: {}));
  }

  /// Single-flight refresh: concurrent 401s share one refresh (prevents refresh-token reuse detection).
  Future<bool> refresh() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final s = state;
    if (s == null) return false;
    try {
      final res = await http
          .post(Uri.parse('${AppConfig.apiBaseUrl}/v1/auth/refresh'),
              headers: {'content-type': 'application/json'}, body: jsonEncode({'refreshToken': s.refreshToken}))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        await _set(AuthSession.fromApi(jsonDecode(res.body)));
        return true;
      }
      if (res.statusCode == 401 || res.statusCode == 403) await _set(null);
      return false;
    } catch (_) {
      return false;
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthSession?>(AuthController.new);
