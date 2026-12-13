import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/cosmetics.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/realtime.dart';
import '../../data/remote/api_client.dart';
import '../../state/auth_user.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../state/sync.dart';
import '../../widgets/common.dart';
import '../../widgets/report_dialog.dart';

class AdventureDetailScreen extends ConsumerStatefulWidget {
  const AdventureDetailScreen({super.key, required this.adventureId});
  final String adventureId;
  @override
  ConsumerState<AdventureDetailScreen> createState() => _AdventureDetailScreenState();
}

class _AdventureDetailScreenState extends ConsumerState<AdventureDetailScreen> {
  Map<String, dynamic>? _adv;
  String? _error;
  StreamSubscription<RealtimeEvent>? _sub;
  late final RealtimeService _rt;
  int _queued = 0;

  @override
  void initState() {
    super.initState();
    _rt = ref.read(realtimeProvider);
    _rt.subscribeAdventure(widget.adventureId);
    _sub = _rt.events.listen((e) {
      if ((e.name == 'adventure:progress' || e.name == 'adventure:participant') && e.data['adventureId'] == widget.adventureId) {
        if (e.data['adventure'] != null && mounted) {
          setState(() => _adv = Map<String, dynamic>.from(e.data['adventure'] as Map));
        } else {
          _load();
        }
      }
    });
    _load();
  }

  @override
  void dispose() {
    _rt.unsubscribeAdventure(widget.adventureId);
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final a = await ref.read(socialApiProvider).adventure(widget.adventureId);
      if (mounted) setState(() {
        _adv = a;
        _error = null;
      });
    } on NetworkException {
      if (mounted) setState(() => _error = 'offline');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _contribute(int taskIdx) async {
    final c = TextEditingController();
    final note = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nice! Add a note?'),
        content: TextField(
          controller: c,
          maxLength: 280,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'What did you find or learn? (no names or details about others)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Add progress')),
        ],
      ),
    );
    if (note == null) return;
    HapticFeedback.lightImpact();
    await ref.read(progressRepositoryProvider).queueAdventureProgress(widget.adventureId, taskIdx, note.isEmpty ? null : note);
    setState(() => _queued++);
    await ref.read(syncControllerProvider.notifier).syncNow();
    final phase = ref.read(syncControllerProvider).phase;
    if (!mounted) return;
    if (phase == SyncPhase.offline) {
      snack(context, 'Saved on your phone. It will sync when you are back online.');
    } else {
      setState(() => _queued = 0);
      await _load();
    }
  }

  Future<void> _invite() async {
    try {
      final friends = await ref.read(socialApiProvider).friends();
      if (!mounted) return;
      if (friends.isEmpty) {
        snack(context, 'No friends yet. Share the join code instead!');
        return;
      }
      final selected = <String>{};
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('Invite friends'),
            content: SizedBox(
              width: 320,
              child: ListView(shrinkWrap: true, children: [
                for (final f in friends)
                  CheckboxListTile(
                    value: selected.contains(f['userId']),
                    title: Text(f['username'] as String),
                    onChanged: (v) => setState(() => v == true ? selected.add(f['userId'] as String) : selected.remove(f['userId'])),
                  ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: selected.isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('Invite')),
            ],
          ),
        ),
      );
      if (ok != true) return;
      final sent = await ref.read(socialApiProvider).invite(widget.adventureId, selected.toList());
      if (mounted) snack(context, 'Invited $sent friend${sent == 1 ? '' : 's'}');
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  void _participantMenu(Map<String, dynamic> p) {
    final registered = ref.read(isRegisteredProvider);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(p['username'] as String? ?? 'Adventurer', style: Theme.of(ctx).textTheme.titleMedium)),
          if (registered)
            ListTile(
              leading: const Icon(Icons.person_add_alt_rounded),
              title: const Text('Send friend request'),
              onTap: () async {
                Navigator.pop(ctx);
                try {
                  await ref.read(socialApiProvider).friendRequestFromAdventure(widget.adventureId, p['userId'] as String);
                  if (mounted) snack(context, 'Friend request sent');
                } catch (e) {
                  if (mounted) snack(context, '$e');
                }
              },
            ),
          if (registered)
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: const Text('Block'),
              onTap: () async {
                Navigator.pop(ctx);
                await ref.read(socialApiProvider).block(userId: p['userId'] as String);
                if (mounted) snack(context, 'Blocked');
              },
            ),
          if (registered)
            ListTile(
              leading: const Icon(Icons.flag_rounded),
              title: const Text('Report'),
              onTap: () async {
                Navigator.pop(ctx);
                final r = await showReportDialog(context);
                if (r == null) return;
                await ref.read(socialApiProvider).report(targetType: 'user', targetId: p['userId'] as String, reason: r.$1, details: r.$2);
                if (mounted) snack(context, 'Thanks. Our moderators will review this.');
              },
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final me = ref.watch(authUserIdProvider);
    final t = Theme.of(context).textTheme;
    final a = _adv;

    if (a == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == 'offline'
            ? const EmptyState(emoji: '📡', title: 'Offline', message: 'Reconnect to see this adventure. Anything you contribute is queued safely.')
            : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : const SkeletonList(count: 3),
      );
    }

    final completed = a['status'] == 'completed';
    final participants = (a['participants'] as List).cast<Map>();
    final tasks = (a['tasks'] as List).cast<Map>();

    return Scaffold(
      appBar: AppBar(actions: [
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'invite') _invite();
            if (v == 'leave') {
              await ref.read(socialApiProvider).leaveAdventure(widget.adventureId);
              if (context.mounted && context.canPop()) context.pop();
            }
          },
          itemBuilder: (_) => [
            if (ref.read(isRegisteredProvider)) const PopupMenuItem(value: 'invite', child: Text('Invite friends')),
            const PopupMenuItem(value: 'leave', child: Text('Leave adventure')),
          ],
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          GradientCard(
            colors: completed ? [SQColors.amber.withValues(alpha: 0.4), const Color(0xFF1B2333)] : const [Color(0xFF2B2350), Color(0xFF1B2333)],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(loc(a['title']), lang), style: t.headlineSmall),
              const SizedBox(height: 6),
              Text(tr(loc(a['description']), lang)),
              const SizedBox(height: 12),
              if (a['joinCode'] != null && !completed)
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: a['joinCode'] as String));
                    snack(context, 'Join code copied');
                  },
                  child: Row(children: [
                    const Icon(Icons.vpn_key_rounded, size: 18, color: SQColors.amber),
                    const SizedBox(width: 6),
                    Text('Join code: ${a['joinCode']}', style: t.titleMedium?.copyWith(letterSpacing: 2)),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy_rounded, size: 16),
                  ]),
                ),
              if (completed) Text('Adventure complete! 🎉', style: t.titleMedium?.copyWith(color: SQColors.amber)),
            ]),
          ),
          SectionHeader('Adventurers (${participants.length}/${a['maxParticipants']})'),
          SizedBox(
            height: 92,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final p in participants)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: InkWell(
                    onTap: p['userId'] == me ? null : () => _participantMenu(Map<String, dynamic>.from(p)),
                    child: Column(children: [
                      AvatarBadge(avatar: AvatarConfig.fromJson(p['avatar'] == null ? null : Map<String, dynamic>.from(p['avatar'] as Map)), size: 52),
                      const SizedBox(height: 4),
                      Text(p['userId'] == me ? 'You' : (p['username'] as String? ?? ''), style: t.labelSmall),
                    ]),
                  ),
                ),
            ]),
          ),
          const SectionHeader('Shared progress'),
          for (final task in tasks)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(task['complete'] == true ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        color: task['complete'] == true ? SQColors.teal : null),
                    const SizedBox(width: 8),
                    Expanded(child: Text(tr(loc(task['title']), lang), style: t.titleSmall)),
                  ]),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: (task['total'] as num) == 0 ? 0 : (task['done'] as num) / (task['total'] as num),
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 6),
                  Text(task['scope'] == 'each'
                      ? '${task['done']}/${task['total']} adventurers done · you: ${task['mine']}/${task['target']}'
                      : '${task['done']}/${task['total']} together · you added ${task['mine']}'),
                  if (!completed)
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonal(onPressed: () => _contribute((task['idx'] as num).toInt()), child: const Text('I did this')),
                    ),
                ]),
              ),
            ),
          if (_queued > 0) Text('$_queued contribution(s) waiting to sync', style: t.bodySmall),
          if (completed && a['summary'] != null) ...[
            const SectionHeader('Completion summary'),
            Text('${a['summary']['contributions']} contributions from ${participants.length} adventurers.'),
            for (final n in (a['summary']['notes'] as List))
              Card(child: ListTile(leading: const Icon(Icons.format_quote_rounded), title: Text(n['note'] as String))),
          ],
        ]),
      ),
    );
  }
}
