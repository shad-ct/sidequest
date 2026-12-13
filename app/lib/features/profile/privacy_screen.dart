import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';

class PrivacyScreen extends ConsumerStatefulWidget {
  const PrivacyScreen({super.key});
  @override
  ConsumerState<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends ConsumerState<PrivacyScreen> {
  List<dynamic>? _blocks;

  @override
  void initState() {
    super.initState();
    if (ref.read(isRegisteredProvider)) _loadBlocks();
  }

  Future<void> _loadBlocks() async {
    try {
      final b = await ref.read(socialApiProvider).blocks();
      if (mounted) setState(() => _blocks = b);
    } catch (_) {}
  }

  Future<void> _set(String key, bool value) async {
    final registered = ref.read(isRegisteredProvider);
    final s = ref.read(stringsProvider);
    if (!registered && (key == 'discoverable' || key == 'shareInterests')) {
      await promptRegister(context, s);
      return;
    }
    final n = ref.read(settingsProvider.notifier);
    n.update((x) => switch (key) {
          'discoverable' => x.copyWith(discoverable: value),
          'shareInterests' => x.copyWith(shareInterests: value),
          _ => x.copyWith(notificationsMuted: value),
        });
    if (!registered) return;
    try {
      final api = ref.read(socialApiProvider);
      if (key == 'discoverable') {
        await api.setDiscoverable(value);
      } else {
        await api.updatePreferences({key: value});
      }
    } catch (e) {
      if (key == 'discoverable' && value) n.update((x) => x.copyWith(discoverable: false));
      if (mounted) snack(context, 'Saved on this phone. Could not reach the server: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final settings = ref.watch(settingsProvider);
    final registered = ref.watch(isRegisteredProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('privacy'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Column(children: [
            SwitchListTile(
              title: Text(s.t('discoverable')),
              subtitle: const Text('Off by default. Turning it off makes you invisible immediately.'),
              value: settings.discoverable && registered,
              onChanged: (v) => _set('discoverable', v),
            ),
            SwitchListTile(
              title: const Text('Share interests in encounters'),
              subtitle: const Text('Shows only interests you have in common with the other person.'),
              value: settings.shareInterests && registered,
              onChanged: (v) => _set('shareInterests', v),
            ),
            SwitchListTile(
              title: const Text('Mute social notifications'),
              subtitle: const Text('No encounter or friend request pop-ups.'),
              value: settings.notificationsMuted,
              onChanged: (v) => _set('notificationsMuted', v),
            ),
          ]),
        ),
        const SectionHeader('What others can see'),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('• A temporary alias (for example "Curious Otter") that changes every session\n'
                '• Your avatar\n'
                '• Shared interests, only if you allow it\n'
                '• That you are somewhere in a roughly 3 km area, only while discoverable and the app is open'),
          ),
        ),
        const SectionHeader('What we never collect or share'),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('• Your exact location or live movement (coordinates never leave your phone)\n'
                '• Your home or any private location\n'
                '• Background location (the app only reads location when you ask, on the Explore screen)\n'
                '• Your email, phone number or social accounts\n'
                '• Photos of you or anyone else'),
          ),
        ),
        const SectionHeader('Safety tips'),
        Card(
          color: SQColors.teal.withValues(alpha: 0.1),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text('${s.t('safety_reminder')}\n\n• Meet only in busy public places\n• Trust your instincts and leave whenever you want\n'
                '• Never share your address or financial details\n• Block and report anyone who makes you uncomfortable\n'
                '• In an emergency, contact local emergency services'),
          ),
        ),
        if (registered) ...[
          const SectionHeader('Blocked adventurers'),
          if (_blocks == null)
            const Text('Loading…')
          else if (_blocks!.isEmpty)
            const Text('Nobody blocked.')
          else
            for (final b in _blocks!)
              Card(
                child: ListTile(
                  title: Text(b['username'] as String? ?? 'Adventurer'),
                  trailing: TextButton(
                    onPressed: () async {
                      await ref.read(socialApiProvider).unblock(b['userId'] as String);
                      _loadBlocks();
                    },
                    child: const Text('Unblock'),
                  ),
                ),
              ),
        ],
      ]),
    );
  }
}
