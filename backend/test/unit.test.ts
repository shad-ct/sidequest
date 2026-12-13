import { describe, expect, it } from 'vitest';
process.env.DATABASE_URL ??= 'postgres://unused';
process.env.JWT_SECRET ??= 'test-secret-test-secret-test-secret-123';
const { cellFor, neighbourhood, parseCell } = await import('../src/lib/cells.js');
const { levelForXp, xpForLevel, currentStreak, comfortStage, evaluateAchievements } = await import('../src/lib/progression.js');
const { checkStoryText } = await import('../src/lib/moderation.js');

describe('progression', () => {
  it('level thresholds', () => {
    expect(levelForXp(0)).toBe(1);
    expect(levelForXp(99)).toBe(1);
    expect(levelForXp(100)).toBe(2);
    expect(levelForXp(300)).toBe(3);
    expect(levelForXp(1000)).toBe(5);
    for (let l = 1; l < 30; l++) expect(levelForXp(xpForLevel(l))).toBe(l);
  });
  it('streak counts back from today or yesterday and never goes negative', () => {
    expect(currentStreak(new Set(['2026-12-11', '2026-12-12', '2026-12-13']), '2026-12-13')).toBe(3);
    expect(currentStreak(new Set(['2026-12-11', '2026-12-12']), '2026-12-13')).toBe(2);
    expect(currentStreak(new Set(['2026-12-01']), '2026-12-13')).toBe(0);
  });
  it('comfort stage advances with 2 distinct missions per stage', () => {
    const f = (id: string, lvl: number) => ({ missionId: id, category: 'courage', difficulty: 1, comfortLevel: lvl, tags: [], experienceKey: id, localDate: '2026-12-13', xp: 20 });
    expect(comfortStage([])).toBe(1);
    expect(comfortStage([f('s01', 1)])).toBe(1);
    expect(comfortStage([f('s01', 1), f('s02', 1)])).toBe(2);
    expect(comfortStage([f('s01', 1), f('s01', 1)])).toBe(1);
  });
  it('achievements', () => {
    const facts = [{ missionId: 'c01', category: 'conversation', difficulty: 1, comfortLevel: 2, tags: ['food'], experienceKey: 'x', localDate: '2026-12-13', xp: 20 }];
    const a = evaluateAchievements(facts, { hotspotVisits: 0, completedAdventures: 1 });
    expect(a.has('first_contact')).toBe(true);
    expect(a.has('community_spirit')).toBe(true);
    expect(a.has('curious_mind')).toBe(false);
  });
});

describe('cells', () => {
  it('is coarse and has 9 neighbours', () => {
    expect(cellFor(9.9312, 76.2673)).toBe('993:7626');
    expect(neighbourhood('993:7626')).toHaveLength(9);
    expect(() => parseCell('9.93,76.26')).toThrow();
  });
});

describe('moderation', () => {
  it('blocks contact details and links', () => {
    expect(checkStoryText('Call me on +91 98765 43210 anytime!').ok).toBe(false);
    expect(checkStoryText('Met someone, find them at insta @someone_here').ok).toBe(false);
    expect(checkStoryText('See https://example.com for more about it').ok).toBe(false);
    expect(checkStoryText('Today I learned it is never too late to learn the violin.').ok).toBe(true);
  });
});
