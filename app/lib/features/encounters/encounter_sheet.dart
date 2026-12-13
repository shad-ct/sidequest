import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cosmetics.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';
import '../../widgets/report_dialog.dart';

Future<void> showEncounterSheet(BuildContext context, Map<String, dynamic> encounter) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EncounterSheet(initial: encounter),
    );

/// Consent-first encounter UI: nothing happens unless BOTH people accept. No personal details are ever shown.
class EncounterSheet extends ConsumerStatefulWidget {
  const EncounterSheet({super.key, required this.initial});
  final Map<String, dynamic> initial;
  @override
  ConsumerState<EncounterSheet> createState() => _EncounterSheetState();
}

class _EncounterSheetState extends ConsumerState<EncounterSheet> {
  late Map<String, dynamic> _enc = widget.initial;
  bool _busy = false;
  bool _friendSent = false;

  String get _id => _enc['id'] as String;

  Future<void> _run(Future<void> Function() fn) async {
    setState(() => _busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted) snack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respond(String action) => _run(() async {
        final updated = await ref.read(socialApiProvider).respondEncounter(_id, action);
        HapticFeedback.selectionClick();
        if (action == 'accept') {
          setState(() => _enc = updated);
        } else if (mounted) {
          Navigator.pop(context);
        }
      });

  Future<void> _block() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Block this adventurer?'),
        content: const Text('You will never see each other in discovery, encounters, adventures or stories again. They will not be told.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Block')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await ref.read(socialApiProvider).block(encounterId: _id);
      if (mounted) {
        Navigator.pop(context);
        snack(context, 'Blocked.');
      }
    });
  }

  Future<void> _report() async {
    final r = await showReportDialog(context);
    if (r == null) return;
    await _run(() async {
      await ref.read(socialApiProvider).report(targetType: 'user', encounterId: _id, reason: r.$1, details: r.$2);
      if (mounted) snack(context, 'Thanks. Our moderators will review this.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(settingsProvider.select((s) => s.language));
    final t = Theme.of(context).textTheme;
    final status = _enc['status'] as String? ?? 'pending';
    final incoming = _enc['direction'] == 'incoming';
    final alias = _enc['otherAlias'] as String? ?? 'An adventurer';
    final avatar = AvatarConfig.fromJson(_enc['avatar'] == null ? null : Map<String, dynamic>.from(_enc['avatar'] as Map));
    final shared = ((_enc['sharedInterests'] as List?) ?? const []).map((e) => e.toString()).toList();
    final challenge = tr(loc(_enc['challenge']), lang);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AvatarBadge(avatar: avatar, size: 80),
          const SizedBox(height: 10),
          Text(alias, style: t.titleLarge),
          if (shared.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [for (final i in shared) Chip(label: Text(i), visualDensity: VisualDensity.compact)]),
          ],
          const SizedBox(height: 14),
          Card(
            color: SQColors.amber.withValues(alpha: 0.12),
            child: ListTile(leading: const Icon(Icons.extension_rounded, color: SQColors.amber), title: const Text('Suggested challenge'), subtitle: Text(challenge)),
          ),
          const SizedBox(height: 10),
          if (status == 'pending' && incoming) ...[
            Text('$alias is exploring nearby and would like to say hi. Only accept if you want to. Declining is always okay.', textAlign: TextAlign.center),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _respond('decline'), child: const Text('Decline'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: _busy ? null : () => _respond('accept'), child: const Text('Accept'))),
            ]),
            TextButton(onPressed: _busy ? null : () => _respond('ignore'), child: const Text('Ignore')),
          ] else if (status == 'pending') ...[
            Text('Waiting for $alias. If they do not respond, no worries: requests quietly expire after 10 minutes.', textAlign: TextAlign.center),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        await ref.read(socialApiProvider).cancelEncounter(_id);
                        if (mounted) Navigator.pop(context);
                      }),
              child: const Text('Cancel request'),
            ),
          ] else if (status == 'accepted') ...[
            Text('You both said yes! 🎉', style: t.titleMedium),
            const SizedBox(height: 8),
            const Text('• Meet somewhere public and visible\n• Use the challenge as your icebreaker\n• Either of you can end it at any time',
                textAlign: TextAlign.left),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy || _friendSent
                      ? null
                      : () => _run(() async {
                            await ref.read(socialApiProvider).friendRequestFromEncounter(_id);
                            setState(() => _friendSent = true);
                          }),
                  icon: Icon(_friendSent ? Icons.check_rounded : Icons.person_add_alt_rounded),
                  label: Text(_friendSent ? 'Request sent' : 'Add friend'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))),
            ]),
          ] else ...[
            const Text('This encounter has ended.'),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
          const Divider(height: 28),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton.icon(onPressed: _busy ? null : _block, icon: const Icon(Icons.block_rounded), label: const Text('Block')),
            TextButton.icon(onPressed: _busy ? null : _report, icon: const Icon(Icons.flag_rounded), label: const Text('Report')),
          ]),
        ]),
      ),
    );
  }
}
