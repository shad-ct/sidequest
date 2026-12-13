import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'data/remote/token_store.dart';
import 'state/auth.dart';
import 'state/providers.dart';
import 'state/settings.dart';
import 'state/sync.dart';

class SideQuestApp extends ConsumerStatefulWidget {
  const SideQuestApp({super.key});
  @override
  ConsumerState<SideQuestApp> createState() => _SideQuestAppState();
}

class _SideQuestAppState extends ConsumerState<SideQuestApp> {
  @override
  void initState() {
    super.initState();
    // Realtime only for registered users (social features).
    ref.listenManual<AuthSession?>(authControllerProvider, (prev, next) {
      final rt = ref.read(realtimeProvider);
      if (next == null || next.isGuest) {
        rt.disconnect();
      } else {
        rt.ensureConnected(next.userId, () => ref.read(authControllerProvider)?.accessToken);
      }
    }, fireImmediately: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(syncControllerProvider.notifier).start());
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'SideQuest',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: settings.themeMode,
      routerConfig: router,
      locale: Locale(settings.language),
      supportedLocales: const [Locale('en'), Locale('ml')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
