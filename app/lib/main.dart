import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/remote/token_store.dart';
import 'state/auth.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final session = await TokenStore.load();
  runApp(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      initialSessionProvider.overrideWithValue(session),
    ],
    child: const SideQuestApp(),
  ));
}
