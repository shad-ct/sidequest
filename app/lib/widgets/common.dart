import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/cosmetics.dart';
import '../core/l10n.dart';
import '../core/theme.dart';

class AvatarBadge extends StatelessWidget {
  const AvatarBadge({super.key, required this.avatar, this.size = 56});
  final AvatarConfig avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bg = avatar.backgroundOption.colors;
    final colors = bg.length >= 2 ? bg : [bg.first, bg.first];
    final ring = avatar.outfitOption.colors.isNotEmpty ? avatar.outfitOption.colors.first : Colors.white24;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: ring, width: size * 0.06),
            ),
            child: Text(avatar.styleOption.glyph, style: TextStyle(fontSize: size * 0.46)),
          ),
        ),
        if (avatar.accessoryOption.glyph.isNotEmpty)
          Positioned(right: -size * 0.08, top: -size * 0.08, child: Text(avatar.accessoryOption.glyph, style: TextStyle(fontSize: size * 0.32))),
      ]),
    );
  }
}

class XpBar extends StatelessWidget {
  const XpBar({super.key, required this.fraction, this.label, this.height = 12});
  final double fraction;
  final String? label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => LayoutBuilder(
          builder: (context, c) => ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Stack(children: [
              Container(height: height, width: c.maxWidth, color: track),
              Container(
                height: height,
                width: c.maxWidth * v,
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [SQColors.amber, SQColors.coral])),
              ),
            ]),
          ),
        ),
      ),
      if (label != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(label!, style: Theme.of(context).textTheme.labelMedium)),
    ]);
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.titleMedium),
            if (subtitle != null) Text(subtitle!, style: t.bodySmall?.copyWith(color: t.bodySmall?.color?.withValues(alpha: 0.7))),
          ]),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.emoji, required this.title, required this.message, this.action});
  final String emoji, title, message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(emoji, style: const TextStyle(fontSize: 44)),
        const SizedBox(height: 10),
        Text(title, style: t.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message, style: t.bodyMedium, textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 14), action!],
      ]),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
        emoji: '🧭',
        title: 'Something went off-trail',
        message: message,
        action: onRetry == null ? null : OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      );
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.s});
  final S s;

  @override
  Widget build(BuildContext context) => Material(
        color: SQColors.teal.withValues(alpha: 0.18),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              const Icon(Icons.cloud_off_rounded, size: 18, color: SQColors.teal),
              const SizedBox(width: 8),
              Expanded(child: Text(s.t('offline_banner'), style: Theme.of(context).textTheme.labelMedium)),
            ]),
          ),
        ),
      );
}

class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.icon, required this.label, this.color});
  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.secondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class GradientCard extends StatelessWidget {
  const GradientCard({super.key, required this.child, this.colors = const [Color(0xFF2B2350), Color(0xFF1B2333)], this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final List<Color> colors;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: dark ? LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
        color: dark ? null : Colors.white,
        border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.06 : 0)),
      ),
      child: child,
    );
  }
}

class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.count = 4});
  final int count;
  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    return FadeTransition(
      opacity: Tween(begin: 0.4, end: 0.9).animate(_c),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: widget.count,
        itemBuilder: (_, __) => Container(height: 86, margin: const EdgeInsets.only(bottom: 12), decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(20))),
      ),
    );
  }
}

String ago(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes} min ago';
  if (diff.inDays < 1) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  return '${d.day}/${d.month}/${d.year}';
}

void snack(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}

Future<void> promptRegister(BuildContext context, S s) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Create a free account'),
      content: Text('${s.t('account_needed')}\n\nOffline missions, prompts and your journal keep working without one.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.t('sign_in'))),
      ],
    ),
  );
  if (go == true && context.mounted) context.push('/auth');
}
