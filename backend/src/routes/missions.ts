import crypto from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { pool } from '../db/pool.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { comfortStage, loadFacts } from '../lib/progression.js';
import { processEvents } from '../lib/sync.js';
import { me, requireAuth } from '../middleware/auth.js';

export const missionsRouter = Router();

/** Same JSON shape as content/missions.json so the app can store packs as-is. */
export function toContentMission(r: Record<string, any>) {
  return {
    id: r.id, category: r.category_id, difficulty: r.difficulty, minutes: r.est_minutes, xp: r.xp, comfortLevel: r.comfort_level,
    title: r.title, description: r.description, experience: r.experience, tags: r.tags, prompts: r.prompts, safety: r.safety,
  };
}

missionsRouter.get('/packs', asyncHandler(async (_req, res) => {
  const r = await pool.query(
    `SELECT p.id, p.name, p.description, p.version, count(i.mission_id)::int AS mission_count
       FROM mission_packs p LEFT JOIN mission_pack_items i ON i.pack_id = p.id
       LEFT JOIN missions m ON m.id = i.mission_id AND m.is_active
      WHERE p.is_active GROUP BY p.id ORDER BY p.id`);
  res.json({ packs: r.rows.map((p) => ({ id: p.id, name: p.name, description: p.description, version: p.version, missionCount: p.mission_count })) });
}));

missionsRouter.get('/packs/:id', asyncHandler(async (req, res) => {
  const pack = await pool.query('SELECT id, name, description, version FROM mission_packs WHERE id = $1 AND is_active', [req.params.id]);
  if (!pack.rowCount) throw new HttpError(404, 'pack_not_found');
  const ms = await pool.query(
    `SELECT m.* FROM missions m JOIN mission_pack_items i ON i.mission_id = m.id WHERE i.pack_id = $1 AND m.is_active ORDER BY m.id`, [req.params.id]);
  const cats = await pool.query('SELECT id, name, icon FROM mission_categories ORDER BY sort_order');
  res.json({ version: pack.rows[0].version, pack: pack.rows[0], categories: cats.rows, missions: ms.rows.map(toContentMission) });
}));

/** Deterministic daily selection for a user: same answer all day, different tomorrow. */
missionsRouter.get('/daily', requireAuth, asyncHandler(async (req, res) => {
  const user = me(req);
  const date = z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().parse(req.query.date) ?? new Date().toISOString().slice(0, 10);
  const stage = comfortStage(await loadFacts(pool, user.id));
  const r = await pool.query('SELECT * FROM missions WHERE is_active AND comfort_level <= $1 ORDER BY id', [stage + 1]);
  const seed = crypto.createHash('sha256').update(`${user.id}:${date}`).digest();
  const order = ['conversation', 'observation', 'kindness', 'curiosity', 'courage'];
  const picks: Record<string, any>[] = [];
  order.forEach((cat, idx) => {
    const pool_ = r.rows.filter((m) => m.category_id === cat);
    if (pool_.length && picks.length < 4) picks.push(pool_[seed[idx] % pool_.length]);
  });
  res.json({ date, comfortStage: stage, missions: picks.map(toContentMission) });
}));

missionsRouter.get('/prompts', asyncHandler(async (_req, res) => {
  const r = await pool.query('SELECT * FROM conversation_prompts WHERE is_active ORDER BY category, id');
  res.json({ prompts: r.rows.map((p) => ({ id: p.id, category: p.category, categoryName: p.category_name, difficulty: p.difficulty, question: p.question, followUps: p.follow_ups })) });
}));

missionsRouter.post('/:id/complete', requireAuth, asyncHandler(async (req, res) => {
  const body = z.object({ eventId: z.string().uuid(), completedAt: z.string().datetime({ offset: true }), localDate: z.string() }).parse(req.body);
  const out = await processEvents(me(req).id, [{
    eventId: body.eventId, type: 'mission_completed',
    payload: { missionId: String(req.params.id), completedAt: body.completedAt, localDate: body.localDate },
  }]);
  res.json({ result: out.results[0], newAchievements: out.newAchievements });
}));
