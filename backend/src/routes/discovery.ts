import { Router } from 'express';
import { z } from 'zod';
import { pool, withTx } from '../db/pool.js';
import { neighbourhood, parseCell } from '../lib/cells.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { limiter } from '../lib/rateLimit.js';
import { activePresence, heartbeat, nearbyPresence, removePresence } from '../lib/presence.js';
import { avatarOf } from '../lib/social.js';
import { emitToUser } from '../realtime.js';
import { me, requireAuth, requireRegistered } from '../middleware/auth.js';

export const discoveryRouter = Router();
discoveryRouter.use(requireAuth, requireRegistered);

async function isDiscoverable(userId: string): Promise<boolean> {
  const r = await pool.query<{ discoverable: boolean }>('SELECT discoverable FROM user_preferences WHERE user_id = $1', [userId]);
  return r.rows[0]?.discoverable ?? false;
}

discoveryRouter.put('/discoverable', asyncHandler(async (req, res) => {
  const { enabled } = z.object({ enabled: z.boolean() }).parse(req.body);
  const userId = me(req).id;
  await withTx(async (c) => {
    await c.query('UPDATE user_preferences SET discoverable = $2, updated_at = now() WHERE user_id = $1', [userId, enabled]);
    if (!enabled) {
      await removePresence(c, userId);
      await c.query(`UPDATE encounter_requests SET status='cancelled', responded_at=now()
                      WHERE status='pending' AND (from_user_id=$1 OR to_user_id=$1)`, [userId]);
    }
  });
  res.json({ discoverable: enabled });
}));

/**
 * Heartbeat while the Explore screen is open. Body carries ONLY a coarse cell id computed on the device.
 * No coordinates are ever received or stored.
 */
discoveryRouter.put('/presence', limiter('presence', 60_000, 12), asyncHandler(async (req, res) => {
  const { cell } = z.object({ cell: z.string().max(16) }).parse(req.body);
  parseCell(cell);
  const userId = me(req).id;
  if (!(await isDiscoverable(userId))) throw new HttpError(409, 'not_discoverable', 'Turn on discoverability first');
  const p = await heartbeat(pool, userId, cell);
  if (p.isNew) {
    const others = await nearbyPresence(pool, userId, cell);
    for (const o of others) emitToUser(o.user_id, 'discovery:nearby', { message: 'A new adventurer is exploring nearby!' });
  }
  res.json({ presenceId: p.presence_id, alias: p.alias, cell: p.cell });
}));

/** Instant invisibility. */
discoveryRouter.delete('/presence', asyncHandler(async (req, res) => {
  await removePresence(pool, me(req).id);
  res.status(204).end();
}));

discoveryRouter.get('/nearby', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const mine = await activePresence(pool, userId);
  if (!mine) return res.json({ visible: false, participants: [] });
  const myInterests = (await pool.query<{ interests: string[] }>('SELECT interests FROM profiles WHERE user_id = $1', [userId])).rows[0]?.interests ?? [];
  const mineLower = new Set(myInterests.map((i) => i.toLowerCase()));
  const rows = await nearbyPresence(pool, userId, mine.cell);
  res.json({
    visible: true,
    alias: mine.alias,
    areaCells: neighbourhood(mine.cell).length,
    participants: rows.map((r) => ({
      presenceId: r.presence_id,
      alias: r.alias,
      avatar: avatarOf(r),
      sharedInterests: r.interests.filter((i) => mineLower.has(i.toLowerCase())),
    })),
  });
}));
