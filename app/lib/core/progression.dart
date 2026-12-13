import 'dart:math';

import '../data/models.dart';

/// Mirrors backend/src/lib/progression.ts. Keep both in sync.
const xpByDifficulty = {1: 20, 2: 40, 3: 70};

int levelForXp(int xp) => max(1, ((1 + sqrt(1 + 0.08 * max(0, xp))) / 2).floor());
int xpForLevel(int level) => 50 * level * (level - 1);

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Consecutive days ending today or yesterday. Informational only: a break never removes anything.
int currentStreak(Set<String> dates, DateTime today) {
  var cursor = DateTime(today.year, today.month, today.day);
  if (!dates.contains(dateKey(cursor))) cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  var n = 0;
  while (dates.contains(dateKey(cursor))) {
    n++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return n;
}

class CompletionRecord {
  const CompletionRecord({required this.eventId, required this.missionId, required this.localDate, required this.completedAt, required this.xp, required this.synced});
  final String eventId, missionId, localDate;
  final DateTime completedAt;
  final int xp;
  final bool synced;
}

class ExperienceEntry {
  const ExperienceEntry(this.key, this.label, this.category, this.firstAt, this.times);
  final String key, category;
  final L10nText label;
  final DateTime firstAt;
  final int times;
}

class PlayerProgress {
  const PlayerProgress({
    required this.xp,
    required this.level,
    required this.completions,
    required this.experiences,
    required this.adventureDays,
    required this.streak,
    required this.comfortStage,
    required this.achievements,
    required this.missionIdsCompletedToday,
    required this.missionIdsCompletedBefore,
    required this.comfortStageProgress,
  });

  final int xp, level, completions, adventureDays, streak, comfortStage;
  final List<ExperienceEntry> experiences; // most recent first
  final Set<String> achievements;
  final Set<String> missionIdsCompletedToday;
  final Set<String> missionIdsCompletedBefore;

  /// Distinct missions done at the current comfort stage (2 needed to advance).
  final int comfortStageProgress;

  int get levelStartXp => xpForLevel(level);
  int get nextLevelXp => xpForLevel(level + 1);
  double get levelFraction => ((xp - levelStartXp) / (nextLevelXp - levelStartXp)).clamp(0.0, 1.0);
  Set<String> get allCompletedMissionIds => {...missionIdsCompletedToday, ...missionIdsCompletedBefore};
}

int comfortStageFor(List<Mission> done) {
  var stage = 1;
  while (stage < 6) {
    final ids = done.where((m) => m.comfortLevel == stage && (m.category == 'courage' || m.category == 'conversation')).map((m) => m.id).toSet();
    if (ids.length >= 2) {
      stage++;
    } else {
      break;
    }
  }
  return stage;
}

Set<String> evaluateAchievements(List<Mission> done, int xp, Set<String> dates) {
  final out = <String>{};
  int distinct(bool Function(Mission) p) => done.where(p).map((m) => m.id).toSet().length;
  if (done.any((m) => m.category == 'conversation')) out.add('first_contact');
  if (done.map((m) => m.experienceKey).toSet().length >= 10) out.add('curious_mind');
  if (distinct((m) => m.tags.contains('place')) >= 5) out.add('local_explorer');
  if (done.where((m) => m.tags.contains('story')).length >= 5) out.add('story_collector');
  if (done.any((m) => m.category == 'courage' && m.difficulty == 3)) out.add('brave_beginning');
  if (done.where((m) => m.category == 'kindness').length >= 5) out.add('kind_soul');
  if (dates.length >= 7) out.add('seven_sunrises');
  if (levelForXp(xp) >= 5) out.add('seasoned');
  return out;
}

/// Pure function: local completions + content (+ achievements only the server can know) -> progress.
PlayerProgress computeProgress(List<CompletionRecord> records, Map<String, Mission> missions, Set<String> serverAchievements, DateTime now) {
  final today = dateKey(now);
  final xp = records.fold<int>(0, (s, r) => s + r.xp);
  final dates = records.map((r) => r.localDate).toSet();
  final sorted = [...records]..sort((a, b) => a.completedAt.compareTo(b.completedAt));
  final done = <Mission>[];
  final exp = <String, ExperienceEntry>{};
  for (final r in sorted) {
    final m = missions[r.missionId];
    if (m == null) continue; // e.g. mission from a pack not on this device; XP still counts
    done.add(m);
    final prev = exp[m.experienceKey];
    exp[m.experienceKey] = ExperienceEntry(m.experienceKey, m.experience, m.category, prev?.firstAt ?? r.completedAt, (prev?.times ?? 0) + 1);
  }
  final stage = comfortStageFor(done);
  final stageDone = done.where((m) => m.comfortLevel == stage && (m.category == 'courage' || m.category == 'conversation')).map((m) => m.id).toSet().length;
  return PlayerProgress(
    xp: xp,
    level: levelForXp(xp),
    completions: records.length,
    experiences: exp.values.toList()..sort((a, b) => b.firstAt.compareTo(a.firstAt)),
    adventureDays: dates.length,
    streak: currentStreak(dates, now),
    comfortStage: stage,
    comfortStageProgress: stageDone,
    achievements: {...evaluateAchievements(done, xp, dates), ...serverAchievements},
    missionIdsCompletedToday: records.where((r) => r.localDate == today).map((r) => r.missionId).toSet(),
    missionIdsCompletedBefore: records.where((r) => r.localDate != today).map((r) => r.missionId).toSet(),
  );
}

int _fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h;
}

/// Deterministic daily selection: stable all day (completing a mission does not reshuffle it),
/// different tomorrow, adapted to the comfort stage. Skipped missions are replaced from the same category.
List<Mission> dailyMissions(ContentBundle content, PlayerProgress p, DateTime day, {Set<String> skipped = const {}}) {
  final rnd = Random(_fnv1a(dateKey(day)));
  final order = ['conversation', 'observation', 'kindness', 'curiosity', 'courage']..shuffle(rnd);
  final picks = <Mission>[];
  for (final cat in order) {
    if (picks.length >= 4) break;
    final pool = content.missions.values
        .where((m) => m.category == cat && m.comfortLevel <= p.comfortStage + 1 && !skipped.contains(m.id))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final roll = rnd.nextInt(1 << 30);
    if (pool.isEmpty) continue;
    final fresh = pool.where((m) => !p.missionIdsCompletedBefore.contains(m.id)).toList();
    final source = fresh.isNotEmpty ? fresh : pool;
    picks.add(source[roll % source.length]);
  }
  return picks;
}
