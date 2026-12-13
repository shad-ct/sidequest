import crypto from 'node:crypto';
import type { Db } from '../db/pool.js';
import { config } from '../config.js';
import { neighbourhood } from './cells.js';

const ADJ = ['Lantern', 'Wandering', 'Curious', 'Brave', 'Gentle', 'Sunny', 'Quiet', 'Bright', 'Merry', 'Swift', 'Cosy', 'Starry'];
const NOUN = ['Fox', 'Otter', 'Heron', 'Comet', 'Kite', 'Owl', 'Panda', 'Tiger', 'Firefly', 'Elephant', 'Parrot', 'Turtle'];

export function randomAlias(): string {
  return `${ADJ[crypto.randomInt(ADJ.length)]} ${NOUN[crypto.randomInt(NOUN.length)]}`;
}

export interface PresenceRow { presence_id: string; user_id: string; cell: string; alias: string }

/**
 * Upsert a heartbeat. A new presence id + alias is minted whenever the previous one expired,
 * so aliases cannot be used to follow someone across sessions.
 */
export async function heartbeat(db: Db, userId: string, cell: string): Promise<PresenceRow & { isNew: boolean }> {
  const ttl = String(config.presenceTtlSec);
  const existing = await db.query<PresenceRow>(
    'SELECT presence_id, user_id, cell, alias FROM presence WHERE user_id = $1 AND expires_at > now()', [userId]);
  if (existing.rowCount) {
    const r = await db.query<PresenceRow>(
      `UPDATE presence SET cell = $2, expires_at = now() + ($3 || ' seconds')::interval WHERE user_id = $1
       RETURNING presence_id, user_id, cell, alias`, [userId, cell, ttl]);
    return { ...r.rows[0], isNew: existing.rows[0].cell !== cell };
  }
  await db.query('DELETE FROM presence WHERE user_id = $1', [userId]);
  const r = await db.query<PresenceRow>(
    `INSERT INTO presence (user_id, cell, alias, expires_at) VALUES ($1, $2, $3, now() + ($4 || ' seconds')::interval)
     RETURNING presence_id, user_id, cell, alias`, [userId, cell, randomAlias(), ttl]);
  return { ...r.rows[0], isNew: true };
}

export async function removePresence(db: Db, userId: string): Promise<void> {
  await db.query('DELETE FROM presence WHERE user_id = $1', [userId]);
}

export async function activePresence(db: Db, userId: string): Promise<PresenceRow | undefined> {
  const r = await db.query<PresenceRow>(
    'SELECT presence_id, user_id, cell, alias FROM presence WHERE user_id = $1 AND expires_at > now()', [userId]);
  return r.rows[0];
}

/** Other discoverable, non-blocked users in the ~3 km neighbourhood. Never returns coordinates or user ids. */
export async function nearbyPresence(db: Db, userId: string, cell: string) {
  const r = await db.query(
    `SELECT p.presence_id, p.user_id, p.alias, a.style, a.outfit, a.accessory, a.background,
            CASE WHEN up.share_interests THEN pr.interests ELSE '{}'::text[] END AS interests
       FROM presence p
       JOIN user_preferences up ON up.user_id = p.user_id AND up.discoverable
       JOIN users u ON u.id = p.user_id AND u.status = 'active'
       LEFT JOIN avatars a ON a.user_id = p.user_id
       LEFT JOIN profiles pr ON pr.user_id = p.user_id
      WHERE p.cell = ANY($2::text[]) AND p.expires_at > now() AND p.user_id <> $1
        AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = $1 AND b.blocked_id = p.user_id)
                                                OR (b.blocker_id = p.user_id AND b.blocked_id = $1))
      ORDER BY p.created_at DESC
      LIMIT 30`, [userId, neighbourhood(cell)]);
  return r.rows as {
    presence_id: string; user_id: string; alias: string; style: string; outfit: string; accessory: string; background: string; interests: string[];
  }[];
}

export async function purgeExpiredPresence(db: Db): Promise<void> {
  await db.query('DELETE FROM presence WHERE expires_at < now()');
  await db.query(`UPDATE encounter_requests SET status = 'expired' WHERE status = 'pending' AND expires_at < now()`);
}
