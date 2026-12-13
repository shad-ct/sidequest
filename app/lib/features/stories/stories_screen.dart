import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/remote/api_client.dart';
import '../../state/auth.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/report_dialog.dart';

const _reactions = {'heart': '❤️', 'spark': '✨', 'smile': '😊', 'hug': '🤗'};

class StoriesScreen extends ConsumerStatefulWidget {
  const StoriesScreen({super.key});
  @override
  ConsumerState<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends ConsumerState<StoriesScreen> {
  List<dynamic>? _stories;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await ref.read(authControllerProvider.notifier).ensureGuestSession();
      final list = await ref.read(socialApiProvider).stories();
      if (mounted) setState(() {
        _stories = list;
        _error = null;
      });
    } on NetworkException {
      if (mounted) setState(() => _error = 'offline');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _compose() async {
    final s = ref.read(stringsProvider);
    if (!ref.read(isRegisteredProvider)) {
      await promptRegister(context, s);
      return;
    }
    final c = TextEditingController();
    final body = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Share a story'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Share what you learned or felt. Stories are anonymous. Please leave out names, descriptions of people, contact details, links and photos.'),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            maxLength: 1000,
            maxLines: 6,
            decoration: const InputDecoration(hintText: 'Today I met someone who has played the violin for 40 years…', border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Share')),
        ],
      ),
    );
    if (body == null || body.length < 10) {
      if (body != null && mounted) snack(context, 'Stories need at least 10 characters');
      return;
    }
    try {
      await ref.read(socialApiProvider).postStory(body);
      await _load();
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('stories_wall'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: _compose, icon: const Icon(Icons.add_comment_rounded), label: const Text('Share a story')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _error == 'offline'
            ? ListView(children: const [EmptyState(emoji: '📡', title: 'Stories need internet', message: 'Your missions, prompts and journal still work offline.')])
            : _error != null
                ? ListView(children: [ErrorView(message: _error!, onRetry: _load)])
                : _stories == null
                    ? const SkeletonList()
                    : _stories!.isEmpty
                        ? ListView(children: const [EmptyState(emoji: '📖', title: 'No stories yet', message: 'Be the first to share something you learned out there.')])
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                            itemCount: _stories!.length,
                            itemBuilder: (_, i) => _StoryCard(story: Map<String, dynamic>.from(_stories![i] as Map), onChanged: _load),
                          ),
      ),
    );
  }
}

class _StoryCard extends ConsumerWidget {
  const _StoryCard({required this.story, required this.onChanged});
  final Map<String, dynamic> story;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reactions = Map<String, dynamic>.from((story['reactions'] as Map?) ?? const {});
    final mine = ((story['myReactions'] as List?) ?? const []).map((e) => e.toString()).toSet();
    final isMine = story['mine'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.format_quote_rounded, color: SQColors.amber),
            const Spacer(),
            Text(ago(DateTime.parse(story['createdAt'] as String).toLocal()), style: Theme.of(context).textTheme.labelSmall),
            PopupMenuButton<String>(
              onSelected: (v) async {
                final api = ref.read(socialApiProvider);
                try {
                  if (v == 'delete') {
                    await api.deleteStory(story['id'] as String);
                    await onChanged();
                  } else {
                    final r = await showReportDialog(context);
                    if (r == null) return;
                    await api.report(targetType: 'story', targetId: story['id'] as String, reason: r.$1, details: r.$2);
                    if (context.mounted) snack(context, 'Thanks. Our moderators will review this.');
                  }
                } catch (e) {
                  if (context.mounted) snack(context, '$e');
                }
              },
              itemBuilder: (_) => [isMine ? const PopupMenuItem(value: 'delete', child: Text('Delete')) : const PopupMenuItem(value: 'report', child: Text('Report'))],
            ),
          ]),
          Text(story['body'] as String, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.45)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final r in _reactions.entries)
              FilterChip(
                label: Text('${r.value} ${reactions[r.key] ?? ''}'.trim()),
                selected: mine.contains(r.key),
                visualDensity: VisualDensity.compact,
                onSelected: (_) async {
                  try {
                    await ref.read(socialApiProvider).react(story['id'] as String, r.key);
                    await onChanged();
                  } catch (e) {
                    if (context.mounted) snack(context, '$e');
                  }
                },
              ),
          ]),
        ]),
      ),
    );
  }
}
