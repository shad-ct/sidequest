import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/models.dart';
import 'common.dart';

class MissionCard extends StatelessWidget {
  const MissionCard({super.key, required this.mission, required this.lang, this.done = false, this.status, this.onTap});
  final Mission mission;
  final String lang;
  final bool done;
  final String? status; // started | saved
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = categoryStyle(mission.category);
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: style.color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(16)),
              child: Icon(done ? Icons.check_rounded : style.icon, color: style.color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  tr(mission.title, lang),
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, decoration: done ? TextDecoration.lineThrough : null),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  InfoPill(icon: Icons.bolt_rounded, label: '+${mission.xp} XP', color: SQColors.amber),
                  InfoPill(icon: Icons.schedule_rounded, label: '${mission.minutes} min', color: SQColors.teal),
                  InfoPill(icon: Icons.terrain_rounded, label: mission.difficultyLabel, color: style.color),
                  if (status == 'started') const InfoPill(icon: Icons.play_arrow_rounded, label: 'In progress', color: SQColors.coral),
                  if (status == 'saved') const InfoPill(icon: Icons.bookmark_rounded, label: 'Saved', color: SQColors.violet),
                ]),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }
}
