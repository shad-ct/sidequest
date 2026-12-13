import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/progression.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';
import '../../widgets/mission_card.dart';

const _tabs = {'today': 0, 'all': 1, 'journey': 2, 'saved': 3};

class QuestsScreen extends ConsumerStatefulWidget {
  const QuestsScreen({super.key, this.initialTab});
  final String? initialTab;
  @override
  ConsumerState<QuestsScreen> createState() => _QuestsScreenState();
}

class _QuestsScreenState extends ConsumerState<QuestsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tc = TabController(length: 4, vsync: this, initialIndex: _tabs[widget.initialTab] ?? 0);
  String? _category;
  int? _difficulty;

  @override
  void didUpdateWidget(covariant QuestsScreen old) {
    super.didUpdateWidget(old);
    final idx = _tabs[widget.initialTab];
    if (idx != null && idx != _tc.index) _tc.animateTo(idx);
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final content = ref.watch(contentProvider);
    final progress = ref.watch(progressProvider).valueOrNull;
    final daily = ref.watch(dailyMissionsProvider).valueOrNull ?? const <Mission>[];
    final states = ref.watch(missionStatesProvider).valueOrNull ?? const {};

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('nav_quests')),
        actions: [IconButton(tooltip: s.t('mission_packs'), icon: const Icon(Icons.download_for_offline_rounded), onPressed: () => context.push('/packs'))],
        bottom: TabBar(controller: _tc, isScrollable: true, tabs: const [Tab(text: 'Today'), Tab(text: 'All missions'), Tab(text: 'Comfort journey'), Tab(text: 'Saved & started')]),
      ),
      body: content.when(
        loading: () => const SkeletonList(),
        error: (e, _) => ErrorView(message: '$e'),
        data: (c) {
          final done = progress?.allCompletedMissionIds ?? const <String>{};
          Widget card(Mission m) => MissionCard(
                mission: m,
                lang: lang,
                done: progress?.missionIdsCompletedToday.contains(m.id) ?? false,
                status: states[m.id]?.status,
                onTap: () => context.push('/mission/${m.id}'),
              );
          final all = c.missions.values
              .where((m) => (_category == null || m.category == _category) && (_difficulty == null || m.difficulty == _difficulty))
              .toList()
            ..sort((a, b) => a.difficulty != b.difficulty ? a.difficulty.compareTo(b.difficulty) : a.id.compareTo(b.id));
          final saved = states.values
              .where((st) => st.status == 'started' || st.status == 'saved')
              .map((st) => c.missions[st.missionId])
              .whereType<Mission>()
              .toList();

          return TabBarView(controller: _tc, children: [
            ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Four missions picked for today, matched to your comfort stage. Skipping one swaps it for another.'),
              const SizedBox(height: 8),
              ...daily.map(card),
            ]),
            Column(children: [
              SizedBox(
                height: 54,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
                  Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: const Text('All'), selected: _category == null, onSelected: (_) => setState(() => _category = null))),
                  for (final cat in c.categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        avatar: Icon(categoryStyle(cat.id).icon, size: 16, color: categoryStyle(cat.id).color),
                        label: Text(tr(cat.name, lang)),
                        selected: _category == cat.id,
                        onSelected: (_) => setState(() => _category = _category == cat.id ? null : cat.id),
                      ),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  for (final d in const [(1, 'Easy'), (2, 'Medium'), (3, 'Challenging')])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(label: Text(d.$2), selected: _difficulty == d.$1, onSelected: (_) => setState(() => _difficulty = _difficulty == d.$1 ? null : d.$1)),
                    ),
                ]),
              ),
              Expanded(
                child: all.isEmpty
                    ? const EmptyState(emoji: '🔍', title: 'No missions match', message: 'Try a different filter.')
                    : ListView.builder(padding: const EdgeInsets.all(16), itemCount: all.length, itemBuilder: (_, i) => card(all[i])),
              ),
            ]),
            _JourneyTab(content: c, progress: progress, done: done, lang: lang, s: s.t),
            saved.isEmpty
                ? const EmptyState(emoji: '🔖', title: 'Nothing saved yet', message: 'Save missions for later or start one, and they will wait for you here.')
                : ListView(padding: const EdgeInsets.all(16), children: saved.map(card).toList()),
          ]);
        },
      ),
    );
  }
}

class _JourneyTab extends StatelessWidget {
  const _JourneyTab({required this.content, required this.progress, required this.done, required this.lang, required this.s});
  final ContentBundle content;
  final PlayerProgress? progress;
  final Set<String> done;
  final String lang;
  final String Function(String) s;

  @override
  Widget build(BuildContext context) {
    final stage = progress?.comfortStage ?? 1;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('A gentle path from saying hello to building lasting connections. Move at your own pace: every stage stays open, and nothing is lost if you take a break.'),
      const SizedBox(height: 12),
      for (var lvl = 1; lvl <= 6; lvl++)
        Card(
          child: ExpansionTile(
            initiallyExpanded: lvl == stage,
            shape: const Border(),
            leading: CircleAvatar(
              backgroundColor: lvl < stage ? SQColors.teal : (lvl == stage ? SQColors.amber : Colors.white12),
              foregroundColor: Colors.black87,
              child: lvl < stage ? const Icon(Icons.check_rounded) : Text('$lvl'),
            ),
            title: Text(s('stage_$lvl')),
            subtitle: Text(lvl == stage ? 'You are here' : (lvl < stage ? 'Completed' : 'Open whenever you feel ready')),
            children: [
              for (final m in content.missions.values.where((m) => m.comfortLevel == lvl && (m.category == 'courage' || m.category == 'conversation')))
                ListTile(
                  leading: Icon(done.contains(m.id) ? Icons.check_circle_rounded : categoryStyle(m.category).icon,
                      color: done.contains(m.id) ? SQColors.teal : categoryStyle(m.category).color),
                  title: Text(tr(m.title, lang)),
                  subtitle: Text('${m.difficultyLabel} · ${m.minutes} min · +${m.xp} XP'),
                  onTap: () => context.push('/mission/${m.id}'),
                ),
            ],
          ),
        ),
    ]);
  }
}
