import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/remote/api_client.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';

/// Download mission packs before heading somewhere without signal. Downloaded packs work fully offline.
class PacksScreen extends ConsumerStatefulWidget {
  const PacksScreen({super.key});
  @override
  ConsumerState<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends ConsumerState<PacksScreen> {
  List<dynamic>? _packs;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(socialApiProvider).packs();
      if (mounted) setState(() {
        _packs = p;
        _error = null;
      });
    } on NetworkException {
      if (mounted) setState(() => _error = 'offline');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _download(String id) async {
    setState(() => _busy.add(id));
    try {
      final doc = await ref.read(socialApiProvider).pack(id);
      await ref.read(contentRepositoryProvider).savePack(id, (doc['version'] as num).toInt(), doc);
      ref.invalidate(contentProvider);
      if (mounted) snack(context, 'Downloaded. Available offline.');
    } catch (e) {
      if (mounted) snack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _remove(String id) async {
    await ref.read(contentRepositoryProvider).removePack(id);
    ref.invalidate(contentProvider);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final content = ref.watch(contentProvider).valueOrNull;
    final downloaded = content?.downloadedPacks ?? const <String, int>{};

    return Scaffold(
      appBar: AppBar(title: Text(s.t('mission_packs'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.offline_pin_rounded, color: SQColors.teal),
              title: const Text('Core adventures (built in)'),
              subtitle: Text('${content?.missions.length ?? 0} missions and ${content?.prompts.all.length ?? 0} conversation prompts, always available offline.'),
            ),
          ),
          const SectionHeader('Downloadable packs'),
          if (_error == 'offline')
            const Text('Connect to the internet to download more packs. Everything already downloaded keeps working offline.')
          else if (_error != null)
            ErrorView(message: _error!, onRetry: _load)
          else if (_packs == null)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else
            for (final p in _packs!)
              Builder(builder: (context) {
                final id = p['id'] as String;
                final serverVersion = (p['version'] as num).toInt();
                final local = id == 'core' ? null : downloaded[id];
                final busy = _busy.contains(id);
                return Card(
                  child: ListTile(
                    title: Text(tr(loc(p['name']), lang)),
                    subtitle: Text('${tr(loc(p['description']), lang)}\n${p['missionCount']} missions'),
                    isThreeLine: true,
                    trailing: busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : local == null
                            ? FilledButton.tonal(onPressed: () => _download(id), child: Text(id == 'core' ? 'Update' : 'Download'))
                            : local < serverVersion
                                ? FilledButton.tonal(onPressed: () => _download(id), child: const Text('Update'))
                                : IconButton(tooltip: 'Remove', icon: const Icon(Icons.delete_outline_rounded), onPressed: () => _remove(id)),
                  ),
                );
              }),
        ]),
      ),
    );
  }
}
