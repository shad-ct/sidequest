import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n.dart';
import '../core/progression.dart';
import '../data/content_repository.dart';
import '../data/local/database.dart';
import '../data/models.dart';
import '../data/progress_repository.dart';
import '../data/realtime.dart';
import '../data/remote/api_client.dart';
import '../data/remote/social_api.dart';
import 'auth.dart';
import 'settings.dart';

final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override in main()'));

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final stringsProvider = Provider<S>((ref) => S(ref.watch(settingsProvider.select((s) => s.language))));

// ---------- Content ----------
final contentRepositoryProvider = Provider<ContentRepository>((ref) => ContentRepository(ref.watch(databaseProvider)));
final contentProvider = FutureProvider<ContentBundle>((ref) => ref.watch(contentRepositoryProvider).load());

// ---------- Local progress ----------
final progressRepositoryProvider = Provider<ProgressRepository>((ref) => ProgressRepository(ref.watch(databaseProvider)));
final completionsProvider = StreamProvider<List<CompletionRecord>>((ref) => ref.watch(progressRepositoryProvider).watchCompletions());
final journalProvider = StreamProvider<List<JournalRow>>((ref) => ref.watch(progressRepositoryProvider).watchJournal());
final pendingCountProvider = StreamProvider<int>((ref) => ref.watch(progressRepositoryProvider).watchPendingCount());
final missionStatesProvider = StreamProvider<Map<String, MissionStateRow>>((ref) =>
    ref.watch(progressRepositoryProvider).watchStates().map((rows) => {for (final r in rows) r.missionId: r}));

final progressProvider = Provider<AsyncValue<PlayerProgress>>((ref) {
  final content = ref.watch(contentProvider);
  final comps = ref.watch(completionsProvider);
  final serverAch = ref.watch(settingsProvider.select((s) => s.serverAchievements));
  if (content.hasError) return AsyncError<PlayerProgress>(content.error!, content.stackTrace ?? StackTrace.current);
  if (comps.hasError) return AsyncError<PlayerProgress>(comps.error!, comps.stackTrace ?? StackTrace.current);
  final c = content.valueOrNull;
  final list = comps.valueOrNull;
  if (c == null || list == null) return const AsyncLoading<PlayerProgress>();
  return AsyncData(computeProgress(list, c.missions, serverAch, DateTime.now()));
});

final dailyMissionsProvider = Provider<AsyncValue<List<Mission>>>((ref) {
  final content = ref.watch(contentProvider).valueOrNull;
  final progress = ref.watch(progressProvider).valueOrNull;
  final states = ref.watch(missionStatesProvider).valueOrNull ?? const {};
  if (content == null || progress == null) return const AsyncLoading<List<Mission>>();
  final now = DateTime.now();
  final today = dateKey(now);
  final skipped = states.values.where((s) => s.status == 'skipped' && dateKey(s.updatedAt) == today).map((s) => s.missionId).toSet();
  return AsyncData(dailyMissions(content, progress, now, skipped: skipped));
});

// ---------- Network ----------
final connectivityProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  final first = await c.checkConnectivity();
  yield !first.contains(ConnectivityResult.none);
  yield* c.onConnectivityChanged.map((r) => !r.contains(ConnectivityResult.none));
});

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(
      token: () => ref.read(authControllerProvider)?.accessToken,
      refresh: () => ref.read(authControllerProvider.notifier).refresh(),
    ));

final socialApiProvider = Provider<SocialApi>((ref) => SocialApi(ref.watch(apiClientProvider)));

final realtimeProvider = Provider<RealtimeService>((ref) {
  final s = RealtimeService();
  ref.onDispose(s.dispose);
  return s;
});

/// True when the user has a registered (non-guest) account: required for social features.
final isRegisteredProvider = Provider<bool>((ref) {
  final s = ref.watch(authControllerProvider);
  return s != null && !s.isGuest;
});

final displayNameProvider = Provider<String>((ref) {
  final session = ref.watch(authControllerProvider);
  final local = ref.watch(settingsProvider.select((s) => s.localName));
  if (session != null && !session.isGuest) return session.username;
  return local.isNotEmpty ? local : 'Adventurer';
});
