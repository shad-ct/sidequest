import { Router } from 'express';
import { z } from 'zod';
import { pool } from '../db/pool.js';
import { asyncHandler } from '../lib/errors.js';
import { progressSummary } from '../lib/progression.js';
import { processEvents, syncEventSchema } from '../lib/sync.js';
import { me, requireAuth } from '../middleware/auth.js';

export const syncRouter = Router();
syncRouter.use(requireAuth);

/** Upload a batch of locally recorded events. Safe to retry: duplicates are reported, never double-counted. */
syncRouter.post('/events', asyncHandler(async (req, res) => {
  const { events, todayKey } = z.object({
    events: z.array(syncEventSchema).max(200),
    todayKey: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
  }).parse(req.body);
  const userId = me(req).id;
  const { results, newAchievements } = await processEvents(userId, events);
  res.json({ results, newAchievements, progress: await progressSummary(pool, userId, todayKey) });
}));

/** Pull everything recorded for this user since a timestamp (used after reinstall or on a second device). */
syncRouter.get('/completions', asyncHandler(async (req, res) => {
  const since = z.string().datetime({ offset: true }).optional().parse(req.query.since) ?? '1970-01-01T00:00:00Z';
  const userId = me(req).id;
  const serverTime = new Date().toISOString();
  const completions = await pool.query(
    `SELECT event_id, mission_id, local_date, completed_at, xp_awarded, received_at FROM mission_completions
      WHERE user_id = $1 AND received_at > $2 ORDER BY received_at LIMIT 5000`, [userId, since]);
  const journal = await pool.query(
    `SELECT event_id, mission_id, body, created_at FROM journal_entries WHERE user_id = $1 AND received_at > $2 ORDER BY received_at LIMIT 5000`,
    [userId, since]);
  res.json({
    serverTime,
    completions: completions.rows.map((c) => ({ eventId: c.event_id, missionId: c.mission_id, localDate: c.local_date, completedAt: c.completed_at, xp: c.xp_awarded })),
    journal: journal.rows.map((j) => ({ eventId: j.event_id, missionId: j.mission_id, body: j.body, createdAt: j.created_at })),
  });
}));
