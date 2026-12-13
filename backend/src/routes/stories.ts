import { Router } from 'express';
import { z } from 'zod';
import { pool } from '../db/pool.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { checkStoryText } from '../lib/moderation.js';
import { me, requireAuth, requireRegistered } from '../middleware/auth.js';

export const storiesRouter = Router();
storiesRouter.use(requireAuth);

const REACTIONS = ['heart', 'spark', 'smile', 'hug'] as const;
const STORIES_PER_DAY = 3;

storiesRouter.get('/', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const { before } = z.object({ before: z.string().datetime({ offset: true }).optional() }).parse(req.query);
  const r = await pool.query(
    `SELECT s.id, s.body, s.created_at, s.author_id = $1 AS mine,
            COALESCE((SELECT json_object_agg(reaction, n) FROM (SELECT reaction, count(*)::int AS n FROM story_reactions WHERE story_id = s.id GROUP BY reaction) x), '{}') AS reactions,
            COALESCE((SELECT json_agg(reaction) FROM story_reactions WHERE story_id = s.id AND user_id = $1), '[]') AS my_reactions
       FROM stories s
      WHERE s.status = 'visible' AND ($2::timestamptz IS NULL OR s.created_at < $2)
        AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = $1 AND b.blocked_id = s.author_id) OR (b.blocker_id = s.author_id AND b.blocked_id = $1))
      ORDER BY s.created_at DESC LIMIT 30`, [userId, before ?? null]);
  res.json({ stories: r.rows.map((s) => ({ id: s.id, body: s.body, createdAt: s.created_at, mine: s.mine, reactions: s.reactions, myReactions: s.my_reactions })) });
}));

storiesRouter.post('/', requireRegistered, asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const { body } = z.object({ body: z.string() }).parse(req.body);
  const check = checkStoryText(body);
  if (!check.ok) throw new HttpError(422, check.reason, 'Please keep stories about what you learned, without names, contacts or links.');
  const n = await pool.query<{ n: number }>(`SELECT count(*)::int AS n FROM stories WHERE author_id = $1 AND created_at > now() - interval '24 hours'`, [userId]);
  if (n.rows[0].n >= STORIES_PER_DAY) throw new HttpError(429, 'rate_limited', 'You can share up to 3 stories a day');
  const r = await pool.query(`INSERT INTO stories (author_id, body) VALUES ($1,$2) RETURNING id, body, created_at`, [userId, body.trim()]);
  res.status(201).json({ story: { id: r.rows[0].id, body: r.rows[0].body, createdAt: r.rows[0].created_at, mine: true, reactions: {}, myReactions: [] } });
}));

storiesRouter.post('/:id/reactions', asyncHandler(async (req, res) => {
  const { reaction } = z.object({ reaction: z.enum(REACTIONS) }).parse(req.body);
  const userId = me(req).id;
  const s = await pool.query(`SELECT 1 FROM stories WHERE id = $1 AND status = 'visible'`, [req.params.id]);
  if (!s.rowCount) throw new HttpError(404, 'story_not_found');
  const del = await pool.query('DELETE FROM story_reactions WHERE story_id = $1 AND user_id = $2 AND reaction = $3', [req.params.id, userId, reaction]);
  if (!del.rowCount) await pool.query('INSERT INTO story_reactions (story_id, user_id, reaction) VALUES ($1,$2,$3)', [req.params.id, userId, reaction]);
  res.json({ reacted: !del.rowCount });
}));

storiesRouter.delete('/:id', asyncHandler(async (req, res) => {
  await pool.query('DELETE FROM stories WHERE id = $1 AND author_id = $2', [req.params.id, me(req).id]);
  res.status(204).end();
}));
