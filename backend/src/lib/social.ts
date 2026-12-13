import type { Db } from '../db/pool.js';

export async function isBlockedEitherWay(db: Db, a: string, b: string): Promise<boolean> {
  const r = await db.query(
    `SELECT 1 FROM blocks WHERE (blocker_id = $1 AND blocked_id = $2) OR (blocker_id = $2 AND blocked_id = $1) LIMIT 1`, [a, b]);
  return (r.rowCount ?? 0) > 0;
}

export async function areFriends(db: Db, a: string, b: string): Promise<boolean> {
  const r = await db.query(
    `SELECT 1 FROM friendships WHERE status = 'accepted' AND
       ((requester_id = $1 AND addressee_id = $2) OR (requester_id = $2 AND addressee_id = $1)) LIMIT 1`, [a, b]);
  return (r.rowCount ?? 0) > 0;
}

export async function notificationsMuted(db: Db, userId: string): Promise<boolean> {
  const r = await db.query<{ notifications_muted: boolean }>('SELECT notifications_muted FROM user_preferences WHERE user_id = $1', [userId]);
  return r.rows[0]?.notifications_muted ?? false;
}

export async function publicProfile(db: Db, userId: string) {
  const r = await db.query(
    `SELECT p.username, a.style, a.outfit, a.accessory, a.background
       FROM profiles p LEFT JOIN avatars a ON a.user_id = p.user_id WHERE p.user_id = $1`, [userId]);
  const row = r.rows[0];
  if (!row) return null;
  return { userId, username: row.username, avatar: avatarOf(row) };
}

export function avatarOf(row: { style?: string; outfit?: string; accessory?: string; background?: string }) {
  return {
    style: row.style ?? 'explorer', outfit: row.outfit ?? 'basic',
    accessory: row.accessory ?? 'none', background: row.background ?? 'dusk',
  };
}

export function todayKey(): string { return new Date().toISOString().slice(0, 10); }
