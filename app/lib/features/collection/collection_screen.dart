import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../state/sync.dart';
import '../../widgets/common.dart';

class CollectionScreen extends ConsumerWidget {
  const CollectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final progress = ref.watch(progressProvider);
    final content = ref.watch(contentProvider).valueOrNull;
    final journal = ref.watch(journalProvider).valueOrNull ?? const [];

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('nav_collection')),
          actions: [TextButton.icon(onPressed: () => context.push('/stories'), icon: const Icon(Icons.auto_stories_rounded), label: Text(s.t('stories_wall')))],
          bottom: TabBar(tabs: [Tab(text: s.t('experiences')), Tab(text: s.t('achievements')), Tab(text: s.t('journal'))]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _addJournal(context, ref),
          icon: const Icon(Icons.edit_note_rounded),
          label: const Text('Journal'),
        ),
        body: progress.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ErrorView(message: '$e'),
          data: (p) => TabBarView(children: [
            p.experiences.isEmpty
                ? const EmptyState(emoji: '🌱', title: 'Your collection is waiting', message: 'You collect experiences, not people. Complete a mission to collect your first one.')
                : GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.15),
                    itemCount: p.experiences.length,
                    itemBuilder: (_, i) {
                      final e = p.experiences[i];
                      final st = categoryStyle(e.category);
                      return Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(st.icon, color: st.color),
                            const Spacer(),
                            Text(tr(e.label, lang), style: Theme.of(context).textTheme.titleSmall, maxLines: 3, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Text('${e.times > 1 ? '×${e.times} · ' : ''}${ago(e.firstAt)}', style: Theme.of(context).textTheme.labelSmall),
                          ]),
                        ),
                      );
                    },
                  ),
            ListView(padding: const EdgeInsets.all(16), children: [
              for (final a in content?.achievements ?? const <AchievementDef>[])
                Opacity(
                  opacity: p.achievements.contains(a.id) ? 1 : 0.45,
                  child: Card(
                    child: ListTile(
                      leading: Text(p.achievements.contains(a.id) ? a.icon : '🔒', style: const TextStyle(fontSize: 30)),
                      title: Text(tr(a.title, lang)),
                      subtitle: Text(tr(a.description, lang)),
                      trailing: p.achievements.contains(a.id) ? const Icon(Icons.check_circle_rounded, color: SQColors.teal) : null,
                    ),
                  ),
                ),
            ]),
            journal.isEmpty
                ? const EmptyState(emoji: '📓', title: 'Your private journal', message: 'Notes you add when completing missions appear here. Only you can see them.')
                : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
                    for (final j in journal)
                      Card(
                        child: ListTile(
                          title: Text(j.body),
                          subtitle: Text([
                            ago(j.createdAt),
                            if (j.missionId != null && content?.missions[j.missionId] != null) tr(content!.missions[j.missionId]!.title, lang),
                            if (!j.synced) 'not synced yet',
                          ].join(' · ')),
                        ),
                      ),
                  ]),
          ]),
        ),
      ),
    );
  }

  Future<void> _addJournal(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New journal entry'),
        content: TextField(
          controller: c,
          maxLines: 5,
          maxLength: 2000,
          decoration: const InputDecoration(hintText: 'What did you notice, learn or feel today?', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    await ref.read(progressRepositoryProvider).addJournal(text);
    ref.read(syncControllerProvider.notifier).syncNow();
  }
}
