import type { Db } from '../db/pool.js';

export const XP_BY_DIFFICULTY: Record<number, number> = { 1: 20, 2: 40, 3: 70 };

/** Level n starts at 50*n*(n-1) XP: L2=100, L3=300, L4=600, L5=1000 ... Mirrored in lib/core/progression.dart */
export function levelForXp(xp: number): number {
  return Math.max(1, Math.floor((1 + Math.sqrt(1 + 0.08 * Math.max(0, xp))) / 2));
}
export const xpForLevel = (level: number) => 50 * level * (level - 1);

function addDays(dateKey: string, delta: number): string {
  const d = new Date(`${dateKey}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + delta);
  return d.toISOString().slice(0, 10);
}

/** Consecutive days ending today or yesterday. Informational only: nothing is ever taken away for a break. */
export function currentStreak(dates: Set<string>, todayKey: string): number {
  let cursor = dates.has(todayKey) ? todayKey : addDays(todayKey, -1);
  let n = 0;
  while (dates.has(cursor)) { n++; cursor = addDays(cursor, -1); }
  return n;
}

export interface CompletionFact {
  missionId: string; category: string; difficulty: number; comfortLevel: number; tags: string[];
  experienceKey: string; localDate: string; xp: number;
}

/** Social Comfort Journey stage (1..6). Advance by completing 2 distinct conversation/courage missions at the current stage. */
export function comfortStage(facts: CompletionFact[]): number {
  let stage = 1;
  while (stage < 6) {
    const done = new Set(facts.filter((f) => f.comfortLevel === stage && (f.category === 'courage' || f.category === 'conversation')).map((f) => f.missionId));
    if (done.size >= 2) stage++; else break;
  }
  return stage;
}

export interface ExtraFacts { hotspotVisits: number; completedAdventures: number }

/** Pure achievement rules. Mirrored in lib/core/progression.dart (except server-only facts). */
export function evaluateAchievements(facts: CompletionFact[], extra: ExtraFacts): Set<string> {
  const out = new Set<string>();
  const distinct = (pred: (f: CompletionFact) => boolean) => new Set(facts.filter(pred).map((f) => f.missionId)).size;
  const xp = facts.reduce((s, f) => s + f.xp, 0);
  if (facts.some((f) => f.category === 'conversation')) out.add('first_contact');
  if (new Set(facts.map((f) => f.experienceKey)).size >= 10) out.add('curious_mind');
  if (distinct((f) => f.tags.includes('place')) + extra.hotspotVisits >= 5) out.add('local_explorer');
  if (facts.filter((f) => f.tags.includes('story')).length >= 5) out.add('story_collector');
  if (facts.some((f) => f.category === 'courage' && f.difficulty === 3)) out.add('brave_beginning');
  if (extra.completedAdventures >= 1) out.add('community_spirit');
  if (facts.filter((f) => f.category === 'kindness').length >= 5) out.add('kind_soul');
  if (new Set(facts.map((f) => f.localDate)).size >= 7) out.add('seven_sunrises');
  if (levelForXp(xp) >= 5) out.add('seasoned');
  return out;
}

export async function loadFacts(db: Db, userId: string): Promise<CompletionFact[]> {
  const r = await db.query(
    `SELECT c.mission_id, m.category_id, m.difficulty, m.comfort_level, m.tags, m.experience->>'key' AS experience_key,
            c.local_date, c.xp_awarded
       FROM mission_completions c JOIN missions m ON m.id = c.mission_id
      WHERE c.user_id = $1`, [userId]);
  return r.rows.map((row) => ({
    missionId: row.mission_id, category: row.category_id, difficulty: row.difficulty, comfortLevel: row.comfort_level,
    tags: row.tags, experienceKey: row.experience_key, localDate: row.local_date, xp: row.xp_awarded,
  }));
}

export async function loadExtraFacts(db: Db, userId: string): Promise<ExtraFacts> {
  const r = await db.query<{ visits: string; adventures: string }>(
    `SELECT (SELECT count(DISTINCT hotspot_id) FROM hotspot_visits WHERE user_id = $1) AS visits,
            (SELECT count(*) FROM adventure_participants p JOIN group_adventures a ON a.id = p.adventure_id
              WHERE p.user_id = $1 AND a.status = 'completed') AS adventures`, [userId]);
  return { hotspotVisits: Number(r.rows[0].visits), completedAdventures: Number(r.rows[0].adventures) };
}

/** Recompute and persist experiences + achievements. Returns newly unlocked achievement ids. */
export async function refreshProgress(db: Db, userId: string): Promise<string[]> {
  const facts = await loadFacts(db, userId);
  const extra = await loadExtraFacts(db, userId);

  await db.query(
    `INSERT INTO user_experiences (user_id, experience_key, label, first_collected_at, times)
     SELECT c.user_id, m.experience->>'key', m.experience - 'key', min(c.completed_at), count(*)
       FROM mission_completions c JOIN missions m ON m.id = c.mission_id
      WHERE c.user_id = $1
      GROUP BY c.user_id, m.experience->>'key', m.experience - 'key'
     ON CONFLICT (user_id, experience_key) DO UPDATE SET times = EXCLUDED.times, first_collected_at = EXCLUDED.first_collected_at`,
    [userId]);

  const earned = evaluateAchievements(facts, extra);
  const existing = new Set((await db.query<{ achievement_id: string }>(
    'SELECT achievement_id FROM user_achievements WHERE user_id = $1', [userId])).rows.map((r) => r.achievement_id));
  const fresh = [...earned].filter((a) => !existing.has(a));
  for (const a of fresh) {
    await db.query('INSERT INTO user_achievements (user_id, achievement_id) VALUES ($1,$2) ON CONFLICT DO NOTHING', [userId, a]);
  }
  return fresh;
}

export async function progressSummary(db: Db, userId: string, todayKey?: string) {
  const facts = await loadFacts(db, userId);
  const xp = facts.reduce((s, f) => s + f.xp, 0);
  const level = levelForXp(xp);
  const dates = new Set(facts.map((f) => f.localDate));
  const today = todayKey ?? new Date().toISOString().slice(0, 10);
  const achievements = (await db.query<{ achievement_id: string; unlocked_at: Date }>(
    'SELECT achievement_id, unlocked_at FROM user_achievements WHERE user_id = $1 ORDER BY unlocked_at', [userId])).rows;
  return {
    xp, level, levelStartXp: xpForLevel(level), nextLevelXp: xpForLevel(level + 1),
    completions: facts.length,
    experiences: new Set(facts.map((f) => f.experienceKey)).size,
    adventureDays: dates.size,
    streak: currentStreak(dates, today),
    comfortStage: comfortStage(facts),
    achievements: achievements.map((a) => ({ id: a.achievement_id, unlockedAt: a.unlocked_at })),
  };
}
