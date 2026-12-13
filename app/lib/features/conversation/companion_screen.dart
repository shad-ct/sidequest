import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';

/// Fully offline: everything comes from the bundled prompt library. No AI or network needed.
class CompanionScreen extends ConsumerStatefulWidget {
  const CompanionScreen({super.key});
  @override
  ConsumerState<CompanionScreen> createState() => _CompanionScreenState();
}

class _CompanionScreenState extends ConsumerState<CompanionScreen> {
  final _rnd = Random();
  String _category = 'all';
  int _maxDifficulty = 2;
  int _seed = 0;
  int _opener = 0;
  String? _langOverride;

  static const _rescueTitles = {
    'follow_up': ('Ask a follow-up question', Icons.help_outline_rounded),
    'share': ('Share a related experience', Icons.record_voice_over_rounded),
    'change_subject': ('Change the subject naturally', Icons.alt_route_rounded),
    'ask_mentioned': ('Ask about something they mentioned', Icons.replay_rounded),
    'end_politely': ('Politely end the conversation', Icons.waving_hand_rounded),
  };

  void _rescue(PromptLibrary lib, String lang) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 32), children: [
          Text('Conversation rescue', style: Theme.of(ctx).textTheme.titleLarge),
          const Text('Stuck? Pick whatever feels natural. Silence is okay too.'),
          for (final e in _rescueTitles.entries) ...[
            SectionHeader(e.value.$1, trailing: Icon(e.value.$2, color: SQColors.amber)),
            for (final line in lib.rescue[e.key] ?? const <L10nText>[])
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(tr(line, lang)))),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final settingsLang = ref.watch(settingsProvider.select((x) => x.language));
    final lang = _langOverride ?? settingsLang;
    final content = ref.watch(contentProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversation Companion'),
        actions: [
          TextButton(
            onPressed: () => setState(() => _langOverride = lang == 'en' ? 'ml' : 'en'),
            child: Text(lang == 'en' ? 'മലയാളം' : 'English'),
          ),
        ],
      ),
      body: content.when(
        loading: () => const SkeletonList(count: 3),
        error: (e, _) => ErrorView(message: '$e'),
        data: (c) {
          final lib = c.prompts;
          final base = _category == 'all' ? lib.all : lib.categories.firstWhere((x) => x.id == _category, orElse: () => lib.categories.first).prompts;
          var pool = base.where((p) => p.difficulty <= _maxDifficulty).toList();
          if (pool.isEmpty) pool = base;
          final prompt = pool[_seed % pool.length];
          final opener = lib.openers[_opener % lib.openers.length];

          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
            SizedBox(
              height: 48,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: const Text('All'), selected: _category == 'all', onSelected: (_) => setState(() => _category = 'all'))),
                for (final cat in lib.categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text(tr(cat.name, lang)), selected: _category == cat.id, onSelected: (_) => setState(() { _category = cat.id; _seed = 0; })),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('Gentle'), icon: Icon(Icons.spa_rounded)),
                ButtonSegment(value: 2, label: Text('Curious'), icon: Icon(Icons.lightbulb_rounded)),
                ButtonSegment(value: 3, label: Text('Deep'), icon: Icon(Icons.waves_rounded)),
              ],
              selected: {_maxDifficulty},
              onSelectionChanged: (v) => setState(() => _maxDifficulty = v.first),
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.waving_hand_rounded, color: SQColors.coral),
                title: const Text('Opening line'),
                subtitle: Padding(padding: const EdgeInsets.only(top: 6), child: Text('"${tr(opener, lang)}"', style: t.bodyLarge)),
                trailing: IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: () => setState(() => _opener++)),
              ),
            ),
            const SizedBox(height: 8),
            GradientCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ask', style: t.labelLarge?.copyWith(color: SQColors.amber)),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(tr(prompt.question, lang), key: ValueKey('${prompt.id}$lang'), style: t.headlineSmall),
                ),
                if (prompt.followUps.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Possible follow-ups', style: t.labelLarge?.copyWith(color: SQColors.teal)),
                  const SizedBox(height: 6),
                  for (final f in prompt.followUps)
                    Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• ${tr(f, lang)}', style: t.bodyLarge)),
                ],
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: () => setState(() => _seed = _rnd.nextInt(1 << 20)), icon: const Icon(Icons.casino_rounded), label: Text(s.t('another_question')))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton.icon(onPressed: () => _rescue(lib, lang), icon: const Icon(Icons.support_rounded), label: Text(s.t('rescue_me')))),
            ]),
            const SizedBox(height: 20),
            Text('Listen more than you talk. Good questions feel like curiosity, not an interview. '
                'Avoid personal topics like money, relationships, health or religion unless they bring them up.',
                style: t.bodySmall),
          ]);
        },
      ),
    );
  }
}
