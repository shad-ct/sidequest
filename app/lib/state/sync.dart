import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/progression.dart';
import '../data/remote/api_client.dart';
import 'auth.dart';
import 'providers.dart';
import 'settings.dart';

enum SyncPhase { idle, syncing, offline, error }

class SyncStatus {
  const SyncStatus({this.phase = SyncPhase.idle, this.lastSyncedAt, this.message});
  final SyncPhase phase;
  final DateTime? lastSyncedAt;
  final String? message;
  SyncStatus copyWith({SyncPhase? phase, DateTime? lastSyncedAt, String? message}) =>
      SyncStatus(phase: phase ?? this.phase, lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt, message: message);
}

/// Background, local-first synchronisation:
///  push outbox (idempotent by eventId) -> pull server history (union by eventId) -> refresh server-only achievements.
/// Triggered on start, on reconnect, after completing missions, and every 5 minutes while open.
class SyncController extends Notifier<SyncStatus> {
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _running = false;
  bool _again = false;

  @override
  SyncStatus build() {
    ref.onDispose(() {
      _timer?.cancel();
      _sub?.cancel();
    });
    return const SyncStatus();
  }

  void start() {
    _sub ??= Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) syncNow();
    });
    _timer ??= Timer.periodic(const Duration(minutes: 5), (_) => syncNow());
    syncNow();
  }

  Future<void> syncNow() async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    state = state.copyWith(phase: SyncPhase.syncing);
    try {
      await ref.read(authControllerProvider.notifier).ensureGuestSession();
      await _push();
      await _pull();
      state = SyncStatus(phase: SyncPhase.idle, lastSyncedAt: DateTime.now());
    } on NetworkException {
      state = state.copyWith(phase: SyncPhase.offline, message: 'Offline. Changes are saved on this device and will sync later.');
    } on ApiException catch (e) {
      state = state.copyWith(phase: SyncPhase.error, message: e.message);
    } catch (e) {
      state = state.copyWith(phase: SyncPhase.error, message: e.toString());
    } finally {
      _running = false;
      if (_again) {
        _again = false;
        unawaited(syncNow());
      }
    }
  }

  Future<void> _push() async {
    final repo = ref.read(progressRepositoryProvider);
    final api = ref.read(apiClientProvider);
    for (var round = 0; round < 50; round++) {
      final batch = await repo.pendingOutbox(limit: 100);
      if (batch.isEmpty) return;
      final events = batch.where((e) => e.type != 'adventure_progress').toList();
      final adventure = batch.where((e) => e.type == 'adventure_progress').toList();

      if (events.isNotEmpty) {
        try {
          final res = await api.post('/sync/events', body: {
            'todayKey': dateKey(DateTime.now()),
            'events': [for (final e in events) {'eventId': e.eventId, 'type': e.type, 'payload': jsonDecode(e.payload)}],
          });
          final sent = <String>[];
          final rejected = <String, String>{};
          for (final r in (res['results'] as List)) {
            final id = r['eventId'] as String;
            if (r['status'] == 'rejected') {
              rejected[id] = (r['reason'] ?? 'rejected').toString();
            } else {
              sent.add(id);
              if (r['xpAwarded'] != null) await repo.setXp(id, (r['xpAwarded'] as num).toInt());
            }
          }
          await repo.markSent(sent);
          await repo.markRejected(rejected);
        } on ApiException catch (e) {
          if (e.status == 400) {
            // Malformed batch: park it so one bad row can't block sync forever.
            await repo.markRejected({for (final ev in events) ev.eventId: e.code});
          } else {
            await repo.markFailed(events, e.message);
            rethrow;
          }
        } on NetworkException {
          await repo.markFailed(events, 'offline');
          rethrow;
        }
      }

      for (final e in adventure) {
        final p = jsonDecode(e.payload) as Map<String, dynamic>;
        try {
          await api.post('/adventures/${p['adventureId']}/progress', body: {
            'eventId': e.eventId,
            'taskIdx': p['taskIdx'],
            if (p['note'] != null && (p['note'] as String).isNotEmpty) 'note': p['note'],
          });
          await repo.markSent([e.eventId]);
        } on ApiException catch (err) {
          if (err.status >= 400 && err.status < 500 && err.status != 401 && err.status != 429) {
            await repo.markRejected({e.eventId: err.code});
          } else {
            await repo.markFailed([e], err.message);
            rethrow;
          }
        }
      }
      if (batch.length < 100) return;
    }
  }

  Future<void> _pull() async {
    final repo = ref.read(progressRepositoryProvider);
    final api = ref.read(apiClientProvider);
    final since = ref.read(settingsProvider).lastPullAt;
    final pulled = Map<String, dynamic>.from(await api.get('/sync/completions', query: since == null ? null : {'since': since}) as Map);
    await repo.applyServer(pulled);
    final progress = await api.get('/collection/progress', query: {'today': dateKey(DateTime.now())});
    final serverAch = ((progress['achievements'] as List?) ?? const []).map((a) => a['id'].toString()).toSet();
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(serverAchievements: serverAch, lastPullAt: pulled['serverTime'] as String?));
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(SyncController.new);
