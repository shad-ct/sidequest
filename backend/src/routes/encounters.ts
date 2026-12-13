import crypto from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { pool, withTx } from '../db/pool.js';
import { neighbourhood } from '../lib/cells.js';
import { staticContent } from '../lib/content.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { activePresence } from '../lib/presence.js';
import { avatarOf, isBlockedEitherWay, notificationsMuted } from '../lib/social.js';
import { emitToUser } from '../realtime.js';
import { me, requireAuth, requireRegistered } from '../middleware/auth.js';

export const encountersRouter = Router();
encountersRouter.use(requireAuth, requireRegistered);

const MAX_REQUESTS_PER_HOUR = 10;
const EXPIRY_MIN = 10;

async function describeFor(viewerId: string, row: Record<string, any>) {
  const otherId = row.from_user_id === viewerId ? row.to_user_id : row.from_user_id;
  const otherAlias = row.from_user_id === viewerId ? row.to_alias : row.from_alias;
  const a = await pool.query('SELECT style, outfit, accessory, background FROM avatars WHERE user_id = $1', [otherId]);
  const prefs = await pool.query('SELECT share_interests FROM user_preferences WHERE user_id = $1', [otherId]);
  let shared: string[] = [];
  if (prefs.rows[0]?.share_interests) {
    const r = await pool.query<{ interests: string[] }>('SELECT user_id, interests FROM profiles WHERE user_id = ANY($1::uuid[])', [[viewerId, otherId]]);
    const mine = new Set((r.rows.find((x: any) => x.user_id === viewerId)?.interests ?? []).map((s) => s.toLowerCase()));
    shared = (r.rows.find((x: any) => x.user_id === otherId)?.interests ?? []).filter((s) => mine.has(s.toLowerCase()));
  }
  return {
    id: row.id, status: row.status, direction: row.from_user_id === viewerId ? 'outgoing' : 'incoming',
    otherAlias, avatar: avatarOf(a.rows[0] ?? {}), sharedInterests: shared, challenge: row.challenge,
    createdAt: row.created_at, expiresAt: row.expires_at,
  };
}

/** Request an encounter with a nearby, discoverable adventurer (by their transient presence id). */
encountersRouter.post('/', asyncHandler(async (req, res) => {
  const { presenceId } = z.object({ presenceId: z.string().uuid() }).parse(req.body);
  const userId = me(req).id;

  const mine = await activePresence(pool, userId);
  if (!mine) throw new HttpError(409, 'not_visible', 'You need to be discoverable to start an encounter');
  const target = await pool.query(
    `SELECT p.user_id, p.cell, p.alias FROM presence p JOIN user_preferences up ON up.user_id = p.user_id AND up.discoverable
      WHERE p.presence_id = $1 AND p.expires_at > now()`, [presenceId]);
  const t = target.rows[0];
  if (!t || t.user_id === userId) throw new HttpError(404, 'adventurer_not_found', 'That adventurer is no longer nearby');
  if (!neighbourhood(mine.cell).includes(t.cell)) throw new HttpError(409, 'not_nearby');
  if (await isBlockedEitherWay(pool, userId, t.user_id)) throw new HttpError(404, 'adventurer_not_found');

  const recent = await pool.query<{ n: string }>(
    `SELECT count(*) AS n FROM encounter_requests WHERE from_user_id = $1 AND created_at > now() - interval '1 hour'`, [userId]);
  if (Number(recent.rows[0].n) >= MAX_REQUESTS_PER_HOUR) throw new HttpError(429, 'rate_limited', 'Take a breather before sending more requests');

  const challenges = staticContent().challenges;
  const challenge = challenges[crypto.randomInt(challenges.length)];

  const outcome = await withTx(async (c) => {
    await c.query(`UPDATE encounter_requests SET status='expired' WHERE status='pending' AND expires_at < now()
                    AND (LEAST(from_user_id,to_user_id), GREATEST(from_user_id,to_user_id)) = (LEAST($1::uuid,$2::uuid), GREATEST($1::uuid,$2::uuid))`,
      [userId, t.user_id]);
    // Simultaneous requests: if they already asked us, treat ours as acceptance (both consented).
    const reverse = await c.query(
      `SELECT * FROM encounter_requests WHERE from_user_id = $1 AND to_user_id = $2 AND status = 'pending' FOR UPDATE`, [t.user_id, userId]);
    if (reverse.rowCount) {
      const r = await c.query(`UPDATE encounter_requests SET status='accepted', responded_at=now() WHERE id=$1 RETURNING *`, [reverse.rows[0].id]);
      return { kind: 'matched' as const, row: r.rows[0] };
    }
    const existing = await c.query(`SELECT * FROM encounter_requests WHERE from_user_id = $1 AND to_user_id = $2 AND status = 'pending'`, [userId, t.user_id]);
    if (existing.rowCount) return { kind: 'pending' as const, row: existing.rows[0] };
    const r = await c.query(
      `INSERT INTO encounter_requests (from_user_id, to_user_id, from_alias, to_alias, challenge, expires_at)
       VALUES ($1,$2,$3,$4,$5, now() + ($6 || ' minutes')::interval) RETURNING *`,
      [userId, t.user_id, mine.alias, t.alias, challenge, String(EXPIRY_MIN)]);
    return { kind: 'created' as const, row: r.rows[0] };
  });

  if (outcome.kind === 'matched') {
    emitToUser(t.user_id, 'encounter:update', { id: outcome.row.id, status: 'accepted', encounter: await describeFor(t.user_id, outcome.row) });
  } else if (outcome.kind === 'created' && !(await notificationsMuted(pool, t.user_id))) {
    emitToUser(t.user_id, 'encounter:request', { encounter: await describeFor(t.user_id, outcome.row) });
  }
  res.status(outcome.kind === 'created' ? 201 : 200).json({ encounter: await describeFor(userId, outcome.row) });
}));

encountersRouter.get('/', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  await pool.query(`UPDATE encounter_requests SET status='expired' WHERE status='pending' AND expires_at < now() AND (from_user_id=$1 OR to_user_id=$1)`, [userId]);
  const r = await pool.query(
    `SELECT * FROM encounter_requests e
      WHERE (from_user_id = $1 OR to_user_id = $1)
        AND (status = 'pending' OR (status = 'accepted' AND responded_at > now() - interval '24 hours'))
        AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = e.from_user_id AND b.blocked_id = e.to_user_id)
                                                OR (b.blocker_id = e.to_user_id AND b.blocked_id = e.from_user_id))
      ORDER BY created_at DESC LIMIT 20`, [userId]);
  res.json({ encounters: await Promise.all(r.rows.map((row) => describeFor(userId, row))) });
}));

encountersRouter.post('/:id/respond', asyncHandler(async (req, res) => {
  const { action } = z.object({ action: z.enum(['accept', 'decline', 'ignore']) }).parse(req.body);
  const userId = me(req).id;
  const status = action === 'accept' ? 'accepted' : action === 'decline' ? 'declined' : 'ignored';
  const r = await pool.query(
    `UPDATE encounter_requests SET status = $3, responded_at = now()
      WHERE id = $1 AND to_user_id = $2 AND status = 'pending' AND expires_at > now() RETURNING *`,
    [req.params.id, userId, status]);
  if (!r.rowCount) throw new HttpError(404, 'encounter_not_pending', 'This request is no longer available');
  const row = r.rows[0];
  // "Ignore" stays silent for the requester; it simply expires on their side.
  if (status === 'accepted') emitToUser(row.from_user_id, 'encounter:update', { id: row.id, status, encounter: await describeFor(row.from_user_id, row) });
  if (status === 'declined') emitToUser(row.from_user_id, 'encounter:update', { id: row.id, status });
  res.json({ encounter: await describeFor(userId, row) });
}));

encountersRouter.post('/:id/cancel', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const r = await pool.query(
    `UPDATE encounter_requests SET status='cancelled', responded_at=now() WHERE id=$1 AND from_user_id=$2 AND status='pending' RETURNING to_user_id`,
    [req.params.id, userId]);
  if (r.rowCount) emitToUser(r.rows[0].to_user_id, 'encounter:update', { id: req.params.id, status: 'cancelled' });
  res.status(204).end();
}));
