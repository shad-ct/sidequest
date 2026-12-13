import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../data/models.dart';

Future<void> showCelebration(
  BuildContext context, {
  required int xp,
  required bool leveledUp,
  required int level,
  required List<AchievementDef> unlocked,
  required String lang,
  required String experience,
}) {
  HapticFeedback.mediumImpact();
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      return Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.7, end: 1),
          duration: const Duration(milliseconds: 650),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(leveledUp ? '🌟' : '🎉', style: const TextStyle(fontSize: 56)),
              const SizedBox(height: 8),
              Text('Experience collected!', style: t.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(experience, style: t.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              Text(xp > 0 ? '+$xp XP' : 'XP for this one was already earned today. It still counts!',
                  style: t.titleMedium?.copyWith(color: SQColors.amber), textAlign: TextAlign.center),
              if (leveledUp) ...[
                const SizedBox(height: 12),
                Text('Level up! You are now level $level', style: t.titleMedium?.copyWith(color: SQColors.teal)),
              ],
              for (final a in unlocked) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: SQColors.violet.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    Text(a.icon, style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Achievement unlocked', style: t.labelSmall),
                        Text(tr(a.title, lang), style: t.titleSmall),
                      ]),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Keep exploring')),
            ]),
          ),
        ),
      );
    },
  );
}
