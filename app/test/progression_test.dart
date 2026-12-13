import 'package:flutter_test/flutter_test.dart';
import 'package:sidequest/core/geo_cells.dart';
import 'package:sidequest/core/progression.dart';
import 'package:sidequest/data/models.dart';

Mission _m(String id, {String cat = 'courage', int diff = 1, int comfort = 1, List<String> tags = const []}) => Mission(
      id: id,
      category: cat,
      difficulty: diff,
      minutes: 5,
      xp: xpByDifficulty[diff]!,
      comfortLevel: comfort,
      title: {'en': id},
      description: {'en': id},
      experienceKey: 'exp_$id',
      experience: {'en': id},
      tags: tags,
      prompts: const [],
      safety: null,
    );

CompletionRecord _c(String missionId, String date, int xp) =>
    CompletionRecord(eventId: '$missionId-$date', missionId: missionId, localDate: date, completedAt: DateTime.parse('${date}T10:00:00'), xp: xp, synced: false);

void main() {
  test('level thresholds match the backend formula', () {
    expect(levelForXp(0), 1);
    expect(levelForXp(99), 1);
    expect(levelForXp(100), 2);
    expect(levelForXp(300), 3);
    expect(levelForXp(1000), 5);
    for (var l = 1; l < 30; l++) {
      expect(levelForXp(xpForLevel(l)), l);
    }
  });

  test('streak is informational and tolerates "not yet today"', () {
    final today = DateTime(2026, 12, 13);
    expect(currentStreak({'2026-12-11', '2026-12-12', '2026-12-13'}, today), 3);
    expect(currentStreak({'2026-12-11', '2026-12-12'}, today), 2);
    expect(currentStreak({'2026-12-01'}, today), 0);
  });

  test('comfort stage needs two distinct missions per stage', () {
    expect(comfortStageFor([]), 1);
    expect(comfortStageFor([_m('s01')]), 1);
    expect(comfortStageFor([_m('s01'), _m('s01')]), 1);
    expect(comfortStageFor([_m('s01'), _m('s02')]), 2);
  });

  test('computeProgress: xp, experiences, achievements', () {
    final missions = {for (final m in [_m('c01', cat: 'conversation', comfort: 2), _m('s12', diff: 3, comfort: 4)]) m.id: m};
    final p = computeProgress([_c('c01', '2026-12-13', 20), _c('s12', '2026-12-13', 70)], missions, {'community_spirit'}, DateTime(2026, 12, 13, 18));
    expect(p.xp, 90);
    expect(p.experiences.length, 2);
    expect(p.achievements, containsAll(['first_contact', 'brave_beginning', 'community_spirit']));
    expect(p.missionIdsCompletedToday, {'c01', 's12'});
  });

  test('unknown missions (from packs not on device) still count XP', () {
    final p = computeProgress([_c('zz99', '2026-12-13', 40)], const {}, const {}, DateTime(2026, 12, 13));
    expect(p.xp, 40);
    expect(p.experiences, isEmpty);
  });

  test('geo cells are identical to the backend implementation', () {
    expect(cellFor(9.9312, 76.2673), '993:7626');
    final c = cellCenter('993:7626');
    expect(c.lat, closeTo(9.935, 1e-9));
    expect(neighbourhoodBounds('993:7626'), hasLength(4));
  });
}
