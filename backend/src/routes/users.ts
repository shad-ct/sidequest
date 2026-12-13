import { Router } from 'express';
import { z } from 'zod';
import { pool, withTx } from '../db/pool.js';
import { requiredLevel, type CosmeticSlot } from '../lib/cosmetics.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { USERNAME_RE } from '../lib/moderation.js';
import { removePresence } from '../lib/presence.js';
import { levelForXp } from '../lib/progression.js';
import { avatarOf } from '../lib/social.js';
import { me, requireAuth } from '../middleware/auth.js';

export const usersRouter = Router();
usersRouter.use(requireAuth);

async function loadMe(userId: string) {
  const r = await pool.query(
    `SELECT u.id, u.email, u.is_guest, u.role, p.username, p.interests, p.languages,
            a.style, a.outfit, a.accessory, a.background,
            up.discoverable, up.share_interests, up.language, up.notifications_muted
       FROM users u JOIN profiles p ON p.user_id = u.id
       LEFT JOIN avatars a ON a.user_id = u.id
       LEFT JOIN user_preferences up ON up.user_id = u.id
      WHERE u.id = $1`, [userId]);
  const row = r.rows[0];
  if (!row) throw new HttpError(404, 'user_not_found');
  return {
    id: row.id, email: row.email, isGuest: row.is_guest, role: row.role, username: row.username,
    interests: row.interests, languages: row.languages, avatar: avatarOf(row),
    preferences: { discoverable: row.discoverable, shareInterests: row.share_interests, language: row.language, notificationsMuted: row.notifications_muted },
  };
}

usersRouter.get('/me', asyncHandler(async (req, res) => { res.json(await loadMe(me(req).id)); }));

const interest = z.string().trim().min(2).max(30);
usersRouter.patch('/me', asyncHandler(async (req, res) => {
  const user = me(req);
  const body = z.object({
    username: z.string().trim().regex(USERNAME_RE).optional(),
    interests: z.array(interest).max(10).optional(),
    languages: z.array(z.string().min(2).max(8)).max(6).optional(),
  }).parse(req.body);
  if (body.username) {
    const r = await pool.query('SELECT user_id FROM profiles WHERE lower(username) = lower($1)', [body.username]);
    if (r.rowCount && r.rows[0].user_id !== user.id) throw new HttpError(409, 'username_taken');
  }
  await pool.query(
    `UPDATE profiles SET username = COALESCE($2, username), interests = COALESCE($3, interests),
       languages = COALESCE($4, languages), updated_at = now() WHERE user_id = $1`,
    [user.id, body.username ?? null, body.interests ?? null, body.languages ?? null]);
  res.json(await loadMe(user.id));
}));

usersRouter.patch('/me/avatar', asyncHandler(async (req, res) => {
  const user = me(req);
  const body = z.object({ style: z.string(), outfit: z.string(), accessory: z.string(), background: z.string() }).partial().parse(req.body);
  const xp = Number((await pool.query<{ xp: string }>('SELECT COALESCE(sum(xp_awarded),0) AS xp FROM mission_completions WHERE user_id = $1', [user.id])).rows[0].xp);
  const level = levelForXp(xp);
  for (const [slot, id] of Object.entries(body) as [CosmeticSlot, string][]) {
    const need = requiredLevel(slot, id);
    if (need === undefined) throw new HttpError(400, 'unknown_cosmetic', `${slot}:${id}`);
    if (need > level) throw new HttpError(403, 'cosmetic_locked', `Unlocks at level ${need}`);
  }
  await pool.query(
    `UPDATE avatars SET style = COALESCE($2, style), outfit = COALESCE($3, outfit), accessory = COALESCE($4, accessory),
       background = COALESCE($5, background), updated_at = now() WHERE user_id = $1`,
    [user.id, body.style ?? null, body.outfit ?? null, body.accessory ?? null, body.background ?? null]);
  res.json(await loadMe(user.id));
}));

usersRouter.patch('/me/preferences', asyncHandler(async (req, res) => {
  const user = me(req);
  const body = z.object({
    discoverable: z.boolean(), shareInterests: z.boolean(), language: z.enum(['en', 'ml']), notificationsMuted: z.boolean(),
  }).partial().parse(req.body);
  if (body.discoverable && user.guest) throw new HttpError(403, 'registration_required');
  await withTx(async (c) => {
    await c.query(
      `UPDATE user_preferences SET discoverable = COALESCE($2, discoverable), share_interests = COALESCE($3, share_interests),
         language = COALESCE($4, language), notifications_muted = COALESCE($5, notifications_muted), updated_at = now()
       WHERE user_id = $1`,
      [user.id, body.discoverable ?? null, body.shareInterests ?? null, body.language ?? null, body.notificationsMuted ?? null]);
    if (body.discoverable === false) {
      await removePresence(c, user.id);
      await c.query(`UPDATE encounter_requests SET status = 'cancelled', responded_at = now()
                      WHERE status = 'pending' AND (from_user_id = $1 OR to_user_id = $1)`, [user.id]);
    }
  });
  res.json(await loadMe(user.id));
}));

/** Right to erasure: deletes the account and everything that cascades from it. Stories become authorless. */
usersRouter.delete('/me', asyncHandler(async (req, res) => {
  await pool.query('DELETE FROM users WHERE id = $1', [me(req).id]);
  res.status(204).end();
}));
