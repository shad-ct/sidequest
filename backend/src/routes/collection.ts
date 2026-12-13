import { Router } from 'express';
import { z } from 'zod';
import { pool } from '../db/pool.js';
import { asyncHandler } from '../lib/errors.js';
import { progressSummary } from '../lib/progression.js';
import { me, requireAuth } from '../middleware/auth.js';

export const collectionRouter = Router();
collectionRouter.use(requireAuth);

collectionRouter.get('/progress', asyncHandler(async (req, res) => {
  const today = z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().parse(req.query.today);
  res.json(await progressSummary(pool, me(req).id, today));
}));

collectionRouter.get('/achievements', asyncHandler(async (req, res) => {
  const r = await pool.query(
    `SELECT a.id, a.title, a.description, a.icon, ua.unlocked_at
       FROM achievements a LEFT JOIN user_achievements ua ON ua.achievement_id = a.id AND ua.user_id = $1
      ORDER BY a.sort_order`, [me(req).id]);
  res.json({ achievements: r.rows.map((a) => ({ id: a.id, title: a.title, description: a.description, icon: a.icon, unlockedAt: a.unlocked_at })) });
}));

collectionRouter.get('/experiences', asyncHandler(async (req, res) => {
  const r = await pool.query(
    'SELECT experience_key, label, first_collected_at, times FROM user_experiences WHERE user_id = $1 ORDER BY first_collected_at DESC', [me(req).id]);
  res.json({ experiences: r.rows.map((e) => ({ key: e.experience_key, label: e.label, firstCollectedAt: e.first_collected_at, times: e.times })) });
}));

collectionRouter.get('/journal', asyncHandler(async (req, res) => {
  const r = await pool.query('SELECT event_id, mission_id, body, created_at FROM journal_entries WHERE user_id = $1 ORDER BY created_at DESC LIMIT 500', [me(req).id]);
  res.json({ entries: r.rows.map((j) => ({ eventId: j.event_id, missionId: j.mission_id, body: j.body, createdAt: j.created_at })) });
}));
