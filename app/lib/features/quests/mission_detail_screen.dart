import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/progression.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../state/sync.dart';
import '../../widgets/celebration.dart';
import '../../widgets/common.dart';

class MissionDetailScreen extends ConsumerStatefulWidget {
  const MissionDetailScreen({super.key, required this.missionId});
  final String missionId;
  @override
  ConsumerState<MissionDetailScreen> createState() => _MissionDetailScreenState();
}

class _MissionDetailScreenState extends ConsumerState<MissionDetailScreen> {
  bool _busy = false;

  Future<void> _start(Mission m) async {
    final s = ref.read(stringsProvider);
    final lang = ref.read(settingsProvider).language;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.shield_moon_rounded, color: SQColors.teal),
        title: const Text('Before you go'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (m.isRealWorldSocial) Text(s.t('safety_reminder')),
          if (m.safety != null) ...[const SizedBox(height: 10), Text(tr(m.safety, lang), style: const TextStyle(fontWeight: FontWeight.w700))],
          const SizedBox(height: 10),
          const Text('Tip: once you start, put your phone away. Your mission will be waiting when you are back.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("I'm ready")),
        ],
      ),
    );
    if (ok != true) return;
    HapticFeedback.lightImpact();
    await ref.read(progressRepositoryProvider).setState(m.id, 'started');
    if (mounted) snack(context, 'Mission started. Phone away, adventure on!');
  }

  Future<void> _complete(Mission m, ContentBundle content) async {
    final note = await showDialog<String?>(context: context, builder: (_) => const _CompleteDialog());
    if (note == null) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(progressRepositoryProvider);
      final serverAch = ref.read(settingsProvider).serverAchievements;
      final before = computeProgress(await repo.allCompletions(), content.missions, serverAch, DateTime.now());
      final rec = await repo.completeMission(m, note: note);
      final after = computeProgress(await repo.allCompletions(), content.missions, serverAch, DateTime.now());
      final unlocked = content.achievements.where((a) => after.achievements.contains(a.id) && !before.achievements.contains(a.id)).toList();
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (!mounted) return;
      final lang = ref.read(settingsProvider).language;
      await showCelebration(context,
          xp: rec.xp, leveledUp: after.level > before.level, level: after.level, unlocked: unlocked, lang: lang, experience: tr(m.experience, lang));
      if (mounted && context.canPop()) context.pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final content = ref.watch(contentProvider);
    final states = ref.watch(missionStatesProvider).valueOrNull ?? const {};
    final progress = ref.watch(progressProvider).valueOrNull;

    return content.when(
      loading: () => const Scaffold(body: SkeletonList(count: 3)),
      error: (e, _) => Scaffold(body: ErrorView(message: '$e')),
      data: (c) {
        final m = c.missions[widget.missionId];
        if (m == null) {
          return Scaffold(appBar: AppBar(), body: const EmptyState(emoji: '🗺️', title: 'Mission not found', message: 'It may be part of a pack you have not downloaded.'));
        }
        final style = categoryStyle(m.category);
        final status = states[m.id]?.status;
        final doneToday = progress?.missionIdsCompletedToday.contains(m.id) ?? false;
        final t = Theme.of(context).textTheme;
        final cat = c.category(m.category);

        return Scaffold(
          appBar: AppBar(),
          body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 140), children: [
            GradientCard(
              colors: [style.color.withValues(alpha: 0.35), const Color(0xFF1B2333)],
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(style.icon, color: style.color),
                  const SizedBox(width: 8),
                  Text(cat == null ? m.category : tr(cat.name, lang), style: t.labelLarge?.copyWith(color: style.color)),
                ]),
                const SizedBox(height: 10),
                Text(tr(m.title, lang), style: t.headlineSmall),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  InfoPill(icon: Icons.bolt_rounded, label: '+${m.xp} XP', color: SQColors.amber),
                  InfoPill(icon: Icons.schedule_rounded, label: '~${m.minutes} min', color: SQColors.teal),
                  InfoPill(icon: Icons.terrain_rounded, label: m.difficultyLabel, color: style.color),
                  InfoPill(icon: Icons.stairs_rounded, label: 'Comfort ${m.comfortLevel}/6', color: SQColors.violet),
                ]),
              ]),
            ),
            const SizedBox(height: 18),
            Text(tr(m.description, lang), style: t.bodyLarge?.copyWith(height: 1.5)),
            const SizedBox(height: 10),
            Text('You will collect: ${tr(m.experience, lang)}', style: t.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
            if (m.safety != null) ...[
              const SizedBox(height: 16),
              Card(
                color: SQColors.teal.withValues(alpha: 0.12),
                child: ListTile(leading: const Icon(Icons.health_and_safety_rounded, color: SQColors.teal), title: const Text('Safety'), subtitle: Text(tr(m.safety, lang))),
              ),
            ],
            if (m.prompts.isNotEmpty) ...[
              const SectionHeader('Conversation suggestions'),
              for (final p in m.prompts) Card(child: ListTile(leading: const Icon(Icons.chat_bubble_outline_rounded), title: Text(tr(p, lang)))),
            ],
            if (m.isRealWorldSocial)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton.icon(onPressed: () => context.push('/companion'), icon: const Icon(Icons.forum_rounded), label: const Text('Open the Conversation Companion')),
              ),
            if (m.isRealWorldSocial)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.t('safety_reminder'), style: t.bodySmall)),
          ]),
          bottomSheet: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                    child: status == 'started'
                        ? FilledButton.icon(
                            onPressed: _busy ? null : () => _complete(m, c),
                            icon: const Icon(Icons.check_rounded),
                            label: Text(doneToday ? 'Complete again' : s.t('mark_completed')),
                          )
                        : FilledButton.icon(onPressed: _busy ? null : () => _start(m), icon: const Icon(Icons.play_arrow_rounded), label: Text(s.t('start_mission'))),
                  ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await ref.read(progressRepositoryProvider).setState(m.id, 'saved');
                        if (context.mounted) snack(context, 'Saved for later');
                      },
                      child: Text(s.t('save_later'), textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await ref.read(progressRepositoryProvider).setState(m.id, 'skipped');
                        if (context.mounted) {
                          snack(context, 'Skipped. No penalty, ever.');
                          if (context.canPop()) context.pop();
                        }
                      },
                      child: Text(s.t('skip')),
                    ),
                  ),
                  if (status != 'started') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(onPressed: _busy ? null : () => _complete(m, c), child: Text(s.t('mark_completed'), textAlign: TextAlign.center)),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _CompleteDialog extends StatefulWidget {
  const _CompleteDialog();
  @override
  State<_CompleteDialog> createState() => _CompleteDialogState();
}

class _CompleteDialogState extends State<_CompleteDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('How did it go?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Add a note to your private journal (optional). Focus on what you learned, not on who the other person was.'),
          const SizedBox(height: 12),
          TextField(controller: _c, maxLines: 4, maxLength: 2000, decoration: const InputDecoration(hintText: 'Today I learned…', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, _c.text), child: const Text('Collect experience')),
        ],
      );
}
