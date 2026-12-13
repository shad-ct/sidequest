import { Router } from 'express';
import { z } from 'zod';
import { pool, withTx } from '../db/pool.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { limiter } from '../lib/rateLimit.js';
import { isBlockedEitherWay, notificationsMuted, publicProfile } from '../lib/social.js';
import { emitToUser } from '../realtime.js';
import { me, requireAuth, requireRegistered } from '../middleware/auth.js';

export const socialRouter = Router();
socialRouter.use(requireAuth, requireRegistered);

/** Resolve "the other person" from an accepted encounter without ever exposing their id first. */
async function counterpartFromEncounter(userId: string, encounterId: string): Promise<string> {
  const r = await pool.query(`SELECT from_user_id, to_user_id FROM encounter_requests WHERE id = $1 AND (from_user_id = $2 OR to_user_id = $2)`, [encounterId, userId]);
  if (!r.rowCount) throw new HttpError(404, 'encounter_not_found');
  const row = r.rows[0];
  return row.from_user_id === userId ? row.to_user_id : row.from_user_id;
}

// ---------- Friends ----------
socialRouter.post('/friends/requests', limiter('friendreq', 24 * 3600_000, 30), asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const body = z.union([
    z.object({ encounterId: z.string().uuid() }),
    z.object({ adventureId: z.string().uuid(), userId: z.string().uuid() }),
  ]).parse(req.body);

  let target: string;
  if ('encounterId' in body) {
    const r = await pool.query(`SELECT status FROM encounter_requests WHERE id = $1`, [body.encounterId]);
    if (r.rows[0]?.status !== 'accepted') throw new HttpError(409, 'encounter_not_accepted');
    target = await counterpartFromEncounter(userId, body.encounterId);
  } else {
    const r = await pool.query(
      `SELECT count(*)::int AS n FROM adventure_participants WHERE adventure_id = $1 AND user_id = ANY($2::uuid[])`, [body.adventureId, [userId, body.userId]]);
    if (r.rows[0].n !== 2) throw new HttpError(403, 'not_adventure_companions');
    target = body.userId;
  }
  if (target === userId) throw new HttpError(400, 'cannot_friend_self');
  if (await isBlockedEitherWay(pool, userId, target)) throw new HttpError(404, 'user_not_found');

  const existing = await pool.query(
    `SELECT id, status, requester_id FROM friendships WHERE status IN ('pending','accepted')
       AND LEAST(requester_id, addressee_id) = LEAST($1::uuid, $2::uuid) AND GREATEST(requester_id, addressee_id) = GREATEST($1::uuid, $2::uuid)`,
    [userId, target]);
  if (existing.rowCount) {
    const f = existing.rows[0];
    if (f.status === 'accepted') return res.json({ status: 'already_friends' });
    if (f.requester_id === target) {
      // They already asked us: accept.
      await pool.query(`UPDATE friendships SET status='accepted', responded_at=now() WHERE id=$1`, [f.id]);
      emitToUser(target, 'friend:update', { requestId: f.id, status: 'accepted' });
      return res.json({ status: 'accepted', requestId: f.id });
    }
    return res.json({ status: 'pending', requestId: f.id });
  }
  const r = await pool.query(`INSERT INTO friendships (requester_id, addressee_id) VALUES ($1,$2) RETURNING id`, [userId, target]);
  if (!(await notificationsMuted(pool, target))) {
    emitToUser(target, 'friend:request', { requestId: r.rows[0].id, from: await publicProfile(pool, userId) });
  }
  res.status(201).json({ status: 'pending', requestId: r.rows[0].id });
}));

socialRouter.get('/friends/requests', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const r = await pool.query(
    `SELECT f.id, f.requester_id, f.addressee_id, f.created_at FROM friendships f WHERE f.status = 'pending' AND (f.requester_id = $1 OR f.addressee_id = $1)
      ORDER BY f.created_at DESC`, [userId]);
  const incoming = [], outgoing = [];
  for (const f of r.rows) {
    const other = f.requester_id === userId ? f.addressee_id : f.requester_id;
    const item = { requestId: f.id, user: await publicProfile(pool, other), createdAt: f.created_at };
    (f.requester_id === userId ? outgoing : incoming).push(item);
  }
  res.json({ incoming, outgoing });
}));

socialRouter.post('/friends/requests/:id/respond', asyncHandler(async (req, res) => {
  const { action } = z.object({ action: z.enum(['accept', 'reject']) }).parse(req.body);
  const r = await pool.query(
    `UPDATE friendships SET status = $3, responded_at = now() WHERE id = $1 AND addressee_id = $2 AND status = 'pending' RETURNING requester_id`,
    [req.params.id, me(req).id, action === 'accept' ? 'accepted' : 'rejected']);
  if (!r.rowCount) throw new HttpError(404, 'request_not_found');
  if (action === 'accept') emitToUser(r.rows[0].requester_id, 'friend:update', { requestId: req.params.id, status: 'accepted' });
  res.json({ status: action === 'accept' ? 'accepted' : 'rejected' });
}));

socialRouter.get('/friends', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const r = await pool.query(
    `SELECT id, requester_id, addressee_id, requester_muted, addressee_muted, responded_at FROM friendships
      WHERE status = 'accepted' AND (requester_id = $1 OR addressee_id = $1) ORDER BY responded_at DESC`, [userId]);
  const friends = await Promise.all(r.rows.map(async (f) => {
    const mine = f.requester_id === userId;
    return { ...(await publicProfile(pool, mine ? f.addressee_id : f.requester_id)), muted: mine ? f.requester_muted : f.addressee_muted, since: f.responded_at };
  }));
  res.json({ friends });
}));

socialRouter.delete('/friends/:userId', asyncHandler(async (req, res) => {
  await pool.query(
    `DELETE FROM friendships WHERE status IN ('pending','accepted') AND
      ((requester_id = $1 AND addressee_id = $2) OR (requester_id = $2 AND addressee_id = $1))`, [me(req).id, req.params.userId]);
  res.status(204).end();
}));

socialRouter.post('/friends/:userId/mute', asyncHandler(async (req, res) => {
  const { muted } = z.object({ muted: z.boolean() }).parse(req.body);
  const userId = me(req).id;
  await pool.query(
    `UPDATE friendships SET requester_muted = CASE WHEN requester_id = $1 THEN $3 ELSE requester_muted END,
                            addressee_muted = CASE WHEN addressee_id = $1 THEN $3 ELSE addressee_muted END
      WHERE status = 'accepted' AND ((requester_id = $1 AND addressee_id = $2) OR (requester_id = $2 AND addressee_id = $1))`,
    [userId, req.params.userId, muted]);
  res.json({ muted });
}));

// ---------- Blocks ----------
socialRouter.post('/blocks', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const body = z.union([z.object({ userId: z.string().uuid() }), z.object({ encounterId: z.string().uuid() })]).parse(req.body);
  const target = 'userId' in body ? body.userId : await counterpartFromEncounter(userId, body.encounterId);
  if (target === userId) throw new HttpError(400, 'cannot_block_self');
  await withTx(async (c) => {
    await c.query('INSERT INTO blocks (blocker_id, blocked_id) VALUES ($1,$2) ON CONFLICT DO NOTHING', [userId, target]);
    await c.query(`DELETE FROM friendships WHERE (requester_id = $1 AND addressee_id = $2) OR (requester_id = $2 AND addressee_id = $1)`, [userId, target]);
    await c.query(`UPDATE encounter_requests SET status='cancelled', responded_at=now() WHERE status='pending' AND
                    ((from_user_id=$1 AND to_user_id=$2) OR (from_user_id=$2 AND to_user_id=$1))`, [userId, target]);
  });
  res.status(201).json({ blocked: true });
}));

socialRouter.get('/blocks', asyncHandler(async (req, res) => {
  const r = await pool.query('SELECT blocked_id, created_at FROM blocks WHERE blocker_id = $1 ORDER BY created_at DESC', [me(req).id]);
  res.json({ blocks: await Promise.all(r.rows.map(async (b) => ({ ...(await publicProfile(pool, b.blocked_id)), blockedAt: b.created_at }))) });
}));

socialRouter.delete('/blocks/:userId', asyncHandler(async (req, res) => {
  await pool.query('DELETE FROM blocks WHERE blocker_id = $1 AND blocked_id = $2', [me(req).id, req.params.userId]);
  res.status(204).end();
}));

// ---------- Reports ----------
socialRouter.post('/reports', limiter('reports', 3600_000, 20), asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const body = z.object({
    targetType: z.enum(['user', 'story', 'adventure']),
    targetId: z.string().max(64).optional(),
    encounterId: z.string().uuid().optional(),
    reason: z.enum(['harassment', 'inappropriate', 'spam', 'safety', 'impersonation', 'other']),
    details: z.string().max(1000).optional(),
  }).parse(req.body);
  let targetId = body.targetId;
  if (body.targetType === 'user' && body.encounterId) targetId = await counterpartFromEncounter(userId, body.encounterId);
  if (!targetId) throw new HttpError(400, 'target_required');
  const r = await pool.query(
    `INSERT INTO reports (reporter_id, target_type, target_id, reason, details) VALUES ($1,$2,$3,$4,$5) RETURNING id`,
    [userId, body.targetType, targetId, body.reason, body.details ?? null]);
  if (body.targetType === 'story') {
    // Auto-hide stories pending review after 3 reports.
    await pool.query(`UPDATE stories SET report_count = report_count + 1,
                        status = CASE WHEN report_count + 1 >= 3 AND status = 'visible' THEN 'pending_review' ELSE status END
                      WHERE id::text = $1`, [targetId]);
  }
  res.status(201).json({ reportId: r.rows[0].id, message: 'Thanks. Our moderators will review this.' });
}));
