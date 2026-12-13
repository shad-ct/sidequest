import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/location.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/remote/api_client.dart';
import '../../state/auth.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';

class AdventuresScreen extends ConsumerStatefulWidget {
  const AdventuresScreen({super.key});
  @override
  ConsumerState<AdventuresScreen> createState() => _AdventuresScreenState();
}

class _AdventuresScreenState extends ConsumerState<AdventuresScreen> {
  List<dynamic>? _mine;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      await ref.read(authControllerProvider.notifier).ensureGuestSession();
      final list = await ref.read(socialApiProvider).myAdventures();
      if (mounted) setState(() => _mine = list);
    } on NetworkException {
      if (mounted) setState(() => _error = 'offline');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _joinByCode() async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join with a code'),
        content: TextField(controller: c, textCapitalization: TextCapitalization.characters, maxLength: 6, decoration: const InputDecoration(hintText: 'ABC123')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Join')),
        ],
      ),
    );
    if (code == null || code.length != 6) return;
    try {
      final adv = await ref.read(socialApiProvider).joinByCode(code);
      if (mounted) {
        await context.push('/adventures/${adv['id']}');
        _load();
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> _create(AdventureTemplate tpl) async {
    final registered = ref.read(isRegisteredProvider);
    final visibility = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.lock_rounded),
            title: const Text('Private'),
            subtitle: const Text('Only people with your join code'),
            onTap: () => Navigator.pop(ctx, 'private'),
          ),
          ListTile(
            enabled: registered,
            leading: const Icon(Icons.public_rounded),
            title: const Text('Public nearby'),
            subtitle: Text(registered ? 'Listed for opted-in adventurers in your ~3 km area' : 'Requires an account'),
            onTap: () => Navigator.pop(ctx, 'public'),
          ),
        ]),
      ),
    );
    if (visibility == null) return;
    try {
      String? cell;
      if (visibility == 'public') {
        cell = await currentApproxCell();
        if (cell == null) {
          if (mounted) snack(context, 'Public adventures need your approximate area. Try a private one instead.');
          return;
        }
      }
      final adv = await ref.read(socialApiProvider).createAdventure(templateId: tpl.id, visibility: visibility, cell: cell);
      if (mounted) {
        await context.push('/adventures/${adv['id']}');
        _load();
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final templates = ref.watch(contentProvider).valueOrNull?.templates ?? const <AdventureTemplate>[];

    return Scaffold(
      appBar: AppBar(title: Text(s.t('adventures')), actions: [TextButton.icon(onPressed: _joinByCode, icon: const Icon(Icons.vpn_key_rounded), label: const Text('Code'))]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Shared missions with friends or other adventurers. You can contribute offline; progress syncs when you reconnect.'),
          const SectionHeader('Your adventures'),
          if (_error == 'offline')
            const EmptyState(emoji: '📡', title: 'Offline', message: 'Connect to see your group adventures. Contributions you made offline are queued safely.')
          else if (_error != null)
            ErrorView(message: _error!, onRetry: _load)
          else if (_mine == null)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else if (_mine!.isEmpty)
            const Text('No adventures yet. Start one below or join with a code.')
          else
            for (final a in _mine!)
              Card(
                child: ListTile(
                  leading: Icon(a['status'] == 'completed' ? Icons.emoji_events_rounded : Icons.groups_rounded,
                      color: a['status'] == 'completed' ? SQColors.amber : SQColors.violet),
                  title: Text(tr(loc(a['title']), lang)),
                  subtitle: Text('${(a['participants'] as List).length} adventurers · ${a['status']}'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await context.push('/adventures/${a['id']}');
                    _load();
                  },
                ),
              ),
          const SectionHeader('Start a new adventure'),
          for (final tpl in templates)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr(tpl.title, lang), style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(tr(tpl.description, lang)),
                  const SizedBox(height: 10),
                  Align(alignment: Alignment.centerRight, child: FilledButton.tonal(onPressed: () => _create(tpl), child: const Text('Create'))),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
