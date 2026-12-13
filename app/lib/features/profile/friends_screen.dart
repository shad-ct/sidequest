import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cosmetics.dart';
import '../../data/remote/api_client.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/report_dialog.dart';

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});
  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  List<dynamic> _incoming = const [], _outgoing = const [], _friends = const [];
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (ref.read(isRegisteredProvider)) _load();
  }

  Future<void> _load() async {
    try {
      final api = ref.read(socialApiProvider);
      final req = await api.friendRequests();
      final fr = await api.friends();
      if (mounted) setState(() {
        _incoming = req['incoming'] as List;
        _outgoing = req['outgoing'] as List;
        _friends = fr;
        _loaded = true;
        _error = null;
      });
    } on NetworkException {
      if (mounted) setState(() => _error = 'offline');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _act(Future<void> Function() fn, [String? done]) async {
    try {
      await fn();
      if (done != null && mounted) snack(context, done);
      await _load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Widget _avatar(dynamic u) => AvatarBadge(avatar: AvatarConfig.fromJson(u?['avatar'] == null ? null : Map<String, dynamic>.from(u['avatar'] as Map)), size: 44);

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final registered = ref.watch(isRegisteredProvider);
    final api = ref.read(socialApiProvider);
    if (!registered) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('friends'))),
        body: EmptyState(emoji: '🤝', title: 'Friends need an account', message: s.t('account_needed'), action: FilledButton(onPressed: () => promptRegister(context, s), child: Text(s.t('sign_in')))),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.t('friends'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _error == 'offline'
            ? ListView(children: const [EmptyState(emoji: '📡', title: 'Offline', message: 'Connect to see your friends.')])
            : !_loaded
                ? const SkeletonList(count: 3)
                : ListView(padding: const EdgeInsets.all(16), children: [
                    const Text('Friends come from encounters and group adventures you both agreed to. No phone numbers or social accounts are ever shared.'),
                    if (_incoming.isNotEmpty) const SectionHeader('Requests'),
                    for (final r in _incoming)
                      Card(
                        child: ListTile(
                          leading: _avatar(r['user']),
                          title: Text(r['user']?['username'] as String? ?? 'Adventurer'),
                          subtitle: const Text('Wants to be friends'),
                          trailing: Wrap(spacing: 4, children: [
                            IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => _act(() => api.respondFriend(r['requestId'] as String, 'reject'))),
                            IconButton.filled(icon: const Icon(Icons.check_rounded), onPressed: () => _act(() => api.respondFriend(r['requestId'] as String, 'accept'), 'Friend added 🎉')),
                          ]),
                        ),
                      ),
                    if (_outgoing.isNotEmpty) const SectionHeader('Sent'),
                    for (final r in _outgoing)
                      Card(child: ListTile(leading: _avatar(r['user']), title: Text(r['user']?['username'] as String? ?? 'Adventurer'), subtitle: const Text('Pending'))),
                    SectionHeader('Friends (${_friends.length})'),
                    if (_friends.isEmpty) const Text('No friends yet. They will appear here after an encounter or group adventure.'),
                    for (final f in _friends)
                      Card(
                        child: ListTile(
                          leading: _avatar(f),
                          title: Text(f['username'] as String),
                          subtitle: f['muted'] == true ? const Text('Muted') : null,
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) async {
                              final id = f['userId'] as String;
                              switch (v) {
                                case 'mute':
                                  await _act(() => api.muteFriend(id, f['muted'] != true));
                                case 'remove':
                                  await _act(() => api.removeFriend(id), 'Removed');
                                case 'block':
                                  await _act(() => api.block(userId: id), 'Blocked');
                                case 'report':
                                  final r = await showReportDialog(context);
                                  if (r != null) await _act(() => api.report(targetType: 'user', targetId: id, reason: r.$1, details: r.$2), 'Report sent');
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'mute', child: Text(f['muted'] == true ? 'Unmute notifications' : 'Mute notifications')),
                              const PopupMenuItem(value: 'remove', child: Text('Remove friend')),
                              const PopupMenuItem(value: 'block', child: Text('Block')),
                              const PopupMenuItem(value: 'report', child: Text('Report')),
                            ],
                          ),
                        ),
                      ),
                  ]),
      ),
    );
  }
}
