import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/realtime.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../encounters/encounter_sheet.dart';

class ShellScaffold extends ConsumerStatefulWidget {
  const ShellScaffold({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<ShellScaffold> createState() => _ShellScaffoldState();
}

class _ShellScaffoldState extends ConsumerState<ShellScaffold> {
  StreamSubscription<RealtimeEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(realtimeProvider).events.listen(_onEvent);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _onEvent(RealtimeEvent e) {
    if (!mounted) return;
    switch (e.name) {
      case 'encounter:request':
        HapticFeedback.lightImpact();
        showEncounterSheet(context, Map<String, dynamic>.from(e.data['encounter'] as Map));
      case 'encounter:update':
        final encStatus = e.data['status'];
        if (encStatus == 'accepted' && e.data['encounter'] != null) {
          HapticFeedback.mediumImpact();
          showEncounterSheet(context, Map<String, dynamic>.from(e.data['encounter'] as Map));
        } else if (encStatus == 'declined') {
          snack(context, 'They said not this time. No worries, there are plenty of adventures out there!');
        }
      case 'discovery:nearby':
        snack(context, (e.data['message'] as String?) ?? 'A new adventurer is exploring nearby!');
      case 'friend:request':
        final requester = e.data['from'] as Map?;
        snack(context, '${requester?['username'] ?? 'Someone'} would like to be friends',
            action: SnackBarAction(label: 'View', onPressed: () => context.push('/friends')));
      case 'friend:update':
        snack(context, 'Friend request accepted 🎉');
      case 'adventure:invite':
        final inviter = e.data['from'] as Map?;
        final id = e.data['adventureId'] as String?;
        final code = e.data['joinCode'] as String?;
        snack(context, '${inviter?['username'] ?? 'A friend'} invited you to a group adventure',
            action: SnackBarAction(
              label: 'Join',
              onPressed: () async {
                if (code == null || id == null) return;
                try {
                  await ref.read(socialApiProvider).joinByCode(code);
                  if (mounted) context.push('/adventures/$id');
                } catch (err) {
                  if (mounted) snack(context, '$err');
                }
              },
            ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final online = ref.watch(connectivityProvider).valueOrNull ?? true;
    final shell = widget.navigationShell;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Column(children: [
        if (!online) OfflineBanner(s: s),
        Expanded(child: shell),
      ]),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: dark ? SQColors.charcoal : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, -4))],
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            indicatorColor: SQColors.amber.withValues(alpha: 0.22),
            backgroundColor: Colors.transparent,
            labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
          child: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: (i) {
              HapticFeedback.selectionClick();
              shell.goBranch(i, initialLocation: i == shell.currentIndex);
            },
            destinations: [
              NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded), label: s.t('nav_home')),
              NavigationDestination(icon: const Icon(Icons.map_outlined), selectedIcon: const Icon(Icons.map_rounded), label: s.t('nav_explore')),
              NavigationDestination(icon: const Icon(Icons.flag_outlined), selectedIcon: const Icon(Icons.flag_rounded), label: s.t('nav_quests')),
              NavigationDestination(icon: const Icon(Icons.auto_awesome_outlined), selectedIcon: const Icon(Icons.auto_awesome), label: s.t('nav_collection')),
              NavigationDestination(icon: const Icon(Icons.person_outline_rounded), selectedIcon: const Icon(Icons.person_rounded), label: s.t('nav_profile')),
            ],
          ),
        ),
      ),
    );
  }
}
