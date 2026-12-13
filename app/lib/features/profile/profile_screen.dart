import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../state/auth.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../state/sync.dart';
import '../../widgets/common.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final settings = ref.watch(settingsProvider);
    final session = ref.watch(authControllerProvider);
    final registered = ref.watch(isRegisteredProvider);
    final name = ref.watch(displayNameProvider);
    final p = ref.watch(progressProvider).valueOrNull;
    final sync = ref.watch(syncControllerProvider);
    final pending = ref.watch(pendingCountProvider).valueOrNull ?? 0;
    final t = Theme.of(context).textTheme;

    final syncText = switch (sync.phase) {
      SyncPhase.syncing => 'Syncing…',
      SyncPhase.offline => pending > 0 ? 'Offline · $pending change(s) saved on this phone' : 'Offline · everything is saved on this phone',
      SyncPhase.error => 'Sync paused: ${sync.message ?? 'unknown error'}',
      SyncPhase.idle => sync.lastSyncedAt == null
          ? (pending > 0 ? '$pending change(s) waiting to sync' : 'Not synced yet')
          : 'Synced ${ago(sync.lastSyncedAt!)}${pending > 0 ? ' · $pending waiting' : ''}',
    };

    return Scaffold(
      appBar: AppBar(title: Text(s.t('nav_profile'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        GradientCard(
          child: Column(children: [
            GestureDetector(onTap: () => context.push('/avatar'), child: AvatarBadge(avatar: settings.avatar, size: 96)),
            const SizedBox(height: 10),
            Text(name, style: t.headlineSmall),
            Text('${s.t('level')} ${p?.level ?? 1} · ${p?.xp ?? 0} XP', style: t.labelLarge?.copyWith(color: SQColors.amber)),
            const SizedBox(height: 12),
            if (p != null) XpBar(fraction: p.levelFraction),
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: () => context.push('/avatar'), icon: const Icon(Icons.checkroom_rounded), label: const Text('Customise avatar')),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          _StatCard(label: s.t('experiences'), value: '${p?.experiences.length ?? 0}'),
          _StatCard(label: 'Adventure days', value: '${p?.adventureDays ?? 0}'),
          _StatCard(label: 'Missions', value: '${p?.completions ?? 0}'),
        ]),
        const SectionHeader('Account'),
        Card(
          child: registered
              ? ListTile(
                  leading: const Icon(Icons.verified_user_rounded, color: SQColors.teal),
                  title: Text(session!.username),
                  subtitle: Text(session.user['email']?.toString() ?? ''),
                  trailing: TextButton(onPressed: () => ref.read(authControllerProvider.notifier).logout(), child: const Text('Log out')),
                )
              : ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: const Text('Playing as a guest'),
                  subtitle: const Text('Your progress lives on this phone. Register to back it up and unlock social features.'),
                  trailing: FilledButton(onPressed: () => context.push('/auth'), child: const Text('Register')),
                ),
        ),
        Card(
          child: ListTile(
            leading: Icon(
              sync.phase == SyncPhase.offline ? Icons.cloud_off_rounded : (sync.phase == SyncPhase.error ? Icons.sync_problem_rounded : Icons.cloud_done_rounded),
              color: sync.phase == SyncPhase.error ? SQColors.coral : SQColors.teal,
            ),
            title: const Text('Sync'),
            subtitle: Text(syncText),
            trailing: sync.phase == SyncPhase.syncing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : IconButton(icon: const Icon(Icons.sync_rounded), onPressed: () => ref.read(syncControllerProvider.notifier).syncNow()),
          ),
        ),
        const SectionHeader('Social'),
        _Tile(icon: Icons.people_alt_rounded, title: s.t('friends'), onTap: () => context.push('/friends')),
        _Tile(icon: Icons.groups_rounded, title: s.t('adventures'), onTap: () => context.push('/adventures')),
        _Tile(icon: Icons.auto_stories_rounded, title: s.t('stories_wall'), onTap: () => context.push('/stories')),
        _Tile(icon: Icons.interests_rounded, title: 'Interests', subtitle: settings.interests.isEmpty ? 'Optional' : settings.interests.join(', '), onTap: () => _editInterests(context, ref)),
        const SectionHeader('Settings'),
        _Tile(icon: Icons.shield_rounded, title: s.t('privacy'), onTap: () => context.push('/privacy')),
        _Tile(icon: Icons.download_for_offline_rounded, title: s.t('mission_packs'), onTap: () => context.push('/packs')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Language'),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'ml', label: Text('മലയാളം'))],
                selected: {settings.language},
                onSelectionChanged: (v) {
                  ref.read(settingsProvider.notifier).update((x) => x.copyWith(language: v.first));
                  if (session != null) ref.read(socialApiProvider).updatePreferences({'language': v.first}).catchError((_) {});
                },
              ),
              const SizedBox(height: 16),
              const Text('Theme'),
              const SizedBox(height: 8),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                  ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(themeMode: v.first)),
              ),
            ]),
          ),
        ),
        if (registered) ...[
          const SectionHeader('Danger zone'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: SQColors.coral),
              title: const Text('Delete my account'),
              subtitle: const Text('Removes your account and all synced data from our servers.'),
              onTap: () => _deleteAccount(context, ref),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Center(child: Text(s.t('tagline'), style: t.bodySmall)),
        const Center(child: Text('SIDEQUEST 0.1.0', style: TextStyle(fontSize: 11))),
      ]),
    );
  }

  Future<void> _editInterests(BuildContext context, WidgetRef ref) async {
    final current = [...ref.read(settingsProvider).interests];
    final c = TextEditingController();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Your interests'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Optional. Only shown to people you encounter if you turn on "share interests" in privacy settings.'),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final i in current) InputChip(label: Text(i), onDeleted: () => setState(() => current.remove(i))),
            ]),
            TextField(
              controller: c,
              maxLength: 30,
              decoration: const InputDecoration(hintText: 'Add an interest, e.g. music'),
              onSubmitted: (v) {
                final x = v.trim();
                if (x.length >= 2 && !current.contains(x) && current.length < 10) setState(() => current.add(x));
                c.clear();
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, current), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (result == null) return;
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(interests: result));
    if (ref.read(isRegisteredProvider)) {
      try {
        await ref.read(socialApiProvider).updateProfile(interests: result);
      } catch (_) {}
    }
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text('This permanently deletes your account, friends and synced progress from the server. Progress on this phone stays until you uninstall.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: SQColors.coral), onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(socialApiProvider).deleteAccount();
      await ref.read(authControllerProvider.notifier).logout();
      if (context.mounted) snack(context, 'Account deleted');
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          margin: const EdgeInsets.all(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              Text(value, style: Theme.of(context).textTheme.titleLarge),
              Text(label, style: Theme.of(context).textTheme.labelSmall, textAlign: TextAlign.center),
            ]),
          ),
        ),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon, color: SQColors.amber),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle!),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}
