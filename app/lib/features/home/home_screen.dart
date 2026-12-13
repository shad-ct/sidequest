import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n.dart';
import '../../core/progression.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';
import '../../widgets/mission_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final progress = ref.watch(progressProvider);
    final daily = ref.watch(dailyMissionsProvider);
    final content = ref.watch(contentProvider).valueOrNull;
    final states = ref.watch(missionStatesProvider).valueOrNull ?? const {};

    return Scaffold(
      body: SafeArea(
        child: progress.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ErrorView(message: '$e', onRetry: () => ref.invalidate(contentProvider)),
          data: (p) {
            final missions = daily.valueOrNull ?? const <Mission>[];
            final doneToday = missions.where((m) => p.missionIdsCompletedToday.contains(m.id)).length;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
              _PlayerHeader(progress: p, s: s),
              SectionHeader(
                s.t('daily_adventure'),
                subtitle: missions.isEmpty ? null : '$doneToday of ${missions.length} done · refreshes tomorrow',
              ),
              for (final m in missions)
                MissionCard(
                  mission: m,
                  lang: lang,
                  done: p.missionIdsCompletedToday.contains(m.id),
                  status: states[m.id]?.status,
                  onTap: () => context.push('/mission/${m.id}'),
                ),
              SectionHeader(s.t('quick_actions')),
              _QuickActions(s: s, missions: missions, progress: p, content: content),
              SectionHeader(s.t('comfort_journey')),
              _ComfortCard(progress: p, s: s),
              SectionHeader('Recent experiences', trailing: TextButton(onPressed: () => context.go('/collection'), child: const Text('See all'))),
              if (p.experiences.isEmpty)
                const EmptyState(emoji: '🌱', title: 'Your collection is waiting', message: 'Complete any mission to collect your first experience.')
              else
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in p.experiences.take(6))
                    Chip(avatar: Icon(categoryStyle(e.category).icon, size: 16, color: categoryStyle(e.category).color), label: Text(tr(e.label, lang))),
                ]),
            ]);
          },
        ),
      ),
    );
  }
}

class _PlayerHeader extends ConsumerWidget {
  const _PlayerHeader({required this.progress, required this.s});
  final PlayerProgress progress;
  final S s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = ref.watch(settingsProvider.select((x) => x.avatar));
    final name = ref.watch(displayNameProvider);
    final t = Theme.of(context).textTheme;
    final p = progress;
    return GradientCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          GestureDetector(onTap: () => context.push('/avatar'), child: AvatarBadge(avatar: avatar, size: 64)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.completions == 0 ? 'Hello, $name' : s.t('welcome_back'), style: t.bodySmall),
              Text(name, style: t.titleLarge),
              Text('${s.t('level')} ${p.level}', style: t.labelLarge?.copyWith(color: SQColors.amber)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        XpBar(fraction: p.levelFraction, label: '${p.xp - p.levelStartXp} / ${p.nextLevelXp - p.levelStartXp} XP to level ${p.level + 1}'),
        const SizedBox(height: 14),
        Row(children: [
          _Stat(icon: '🔥', value: '${p.streak}', label: s.t('streak')),
          _Stat(icon: '✨', value: '${p.experiences.length}', label: s.t('experiences')),
          _Stat(icon: '🏅', value: '${p.achievements.length}', label: s.t('achievements')),
        ]),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label});
  final String icon, value, label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text('$icon $value', style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.labelSmall, textAlign: TextAlign.center),
        ]),
      );
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.s, required this.missions, required this.progress, required this.content});
  final S s;
  final List<Mission> missions;
  final PlayerProgress progress;
  final ContentBundle? content;

  @override
  Widget build(BuildContext context) {
    final next = missions.where((m) => !progress.missionIdsCompletedToday.contains(m.id)).firstOrNull ?? missions.firstOrNull;
    final actions = [
      (Icons.rocket_launch_rounded, s.t('start_adventure'), SQColors.coral, () {
        if (next != null) context.push('/mission/${next.id}');
      }),
      (Icons.forum_rounded, s.t('conversation_starter'), SQColors.amber, () => context.push('/companion')),
      (Icons.explore_rounded, s.t('explore_nearby'), SQColors.teal, () => context.go('/explore')),
      (Icons.playlist_play_rounded, s.t('continue_missions'), SQColors.violet, () => context.go('/quests?tab=saved')),
      (Icons.cloud_off_rounded, s.t('offline_mode'), SQColors.pink, () => _offlineSheet(context)),
      (Icons.groups_rounded, s.t('adventures'), SQColors.teal, () => context.push('/adventures')),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.05,
      children: [
        for (final a in actions)
          Card(
            margin: EdgeInsets.zero,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: a.$4,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(a.$1, color: a.$3, size: 28),
                  const SizedBox(height: 8),
                  Text(a.$2, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelMedium, maxLines: 2),
                ]),
              ),
            ),
          ),
      ],
    );
  }

  void _offlineSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Offline mode is always on', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 10),
          Text('Everything you need is already on your phone: ${content?.missions.length ?? 0} missions, '
              '${content?.prompts.all.length ?? 0} conversation prompts and your journal. Completions are saved locally '
              'and sync automatically when you are back online.\n\nHeading somewhere without signal? Download extra mission packs first.'),
          const SizedBox(height: 18),
          Row(children: [
            OutlinedButton(onPressed: () {
              Navigator.pop(ctx);
              context.push('/packs');
            }, child: const Text('Mission packs')),
            const SizedBox(width: 10),
            FilledButton(onPressed: () {
              Navigator.pop(ctx);
              context.go('/quests?tab=all');
            }, child: const Text('Browse missions')),
          ]),
        ]),
      ),
    );
  }
}

class _ComfortCard extends StatelessWidget {
  const _ComfortCard({required this.progress, required this.s});
  final PlayerProgress progress;
  final S s;

  @override
  Widget build(BuildContext context) {
    final stage = progress.comfortStage;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.go('/quests?tab=journey'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (var i = 1; i <= 6; i++)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: i < stage ? SQColors.teal : (i == stage ? SQColors.amber : Colors.white12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            Text('Stage $stage: ${s.t('stage_$stage')}', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(stage < 6
                ? '${progress.comfortStageProgress}/2 missions at this stage. Go at your own pace; every stage stays open.'
                : 'You have reached the final stage. Keep building connections!'),
          ]),
        ),
      ),
    );
  }
}
