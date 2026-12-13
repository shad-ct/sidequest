import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/cosmetics.dart';
import '../../core/theme.dart';
import '../../state/auth.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';

class AvatarScreen extends ConsumerStatefulWidget {
  const AvatarScreen({super.key});
  @override
  ConsumerState<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends ConsumerState<AvatarScreen> {
  late AvatarConfig _cfg = ref.read(settingsProvider).avatar;

  Future<void> _save() async {
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(avatar: _cfg));
    if (ref.read(authControllerProvider) != null) {
      // Best effort: the server re-checks unlocks against synced XP.
      ref.read(socialApiProvider).updateAvatar(_cfg.toJson()).catchError((_) {});
    }
    HapticFeedback.lightImpact();
    if (mounted && context.canPop()) context.pop();
  }

  Widget _section(String title, List<CosmeticOption> options, String selected, int level, void Function(String) onPick) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(title),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final o in options)
          _OptionTile(option: o, selected: o.id == selected, locked: o.level > level, onTap: () => onPick(o.id)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final level = ref.watch(progressProvider).valueOrNull?.level ?? 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Your adventurer'), actions: [TextButton(onPressed: _save, child: const Text('Save'))]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: AvatarBadge(avatar: _cfg, size: 128)),
        const SizedBox(height: 8),
        Center(child: Text('Level $level · more items unlock as you explore', style: Theme.of(context).textTheme.labelMedium)),
        _section('Style', avatarStyles, _cfg.style, level, (id) => setState(() => _cfg = _cfg.copyWith(style: id))),
        _section('Outfit', avatarOutfits, _cfg.outfit, level, (id) => setState(() => _cfg = _cfg.copyWith(outfit: id))),
        _section('Accessory', avatarAccessories, _cfg.accessory, level, (id) => setState(() => _cfg = _cfg.copyWith(accessory: id))),
        _section('Background', avatarBackgrounds, _cfg.background, level, (id) => setState(() => _cfg = _cfg.copyWith(background: id))),
        const SizedBox(height: 24),
        const Text('All items are cosmetic and earned by playing. Nothing is for sale.', textAlign: TextAlign.center),
      ]),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.option, required this.selected, required this.locked, required this.onTap});
  final CosmeticOption option;
  final bool selected, locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = option.colors;
    return InkWell(
      onTap: locked ? null : onTap,
      borderRadius: BorderRadius.circular(18),
      child: Opacity(
        opacity: locked ? 0.45 : 1,
        child: Container(
          width: 86,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            border: Border.all(color: selected ? SQColors.amber : Colors.transparent, width: 2),
          ),
          child: Column(children: [
            SizedBox(
              height: 36,
              child: Center(
                child: option.glyph.isNotEmpty
                    ? Text(option.glyph, style: const TextStyle(fontSize: 28))
                    : Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: colors.length >= 2 ? LinearGradient(colors: colors) : null,
                          color: colors.length == 1 ? colors.first : (colors.isEmpty ? Colors.white24 : null),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 4),
            Text(option.label, style: Theme.of(context).textTheme.labelSmall, textAlign: TextAlign.center),
            if (locked) Text('🔒 Lv ${option.level}', style: const TextStyle(fontSize: 10)),
          ]),
        ),
      ),
    );
  }
}
