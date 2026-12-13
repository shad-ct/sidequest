import crypto from 'node:crypto';
import jwt from 'jsonwebtoken';
import { config } from '../config.js';
import type { Db } from '../db/pool.js';
import { HttpError } from './errors.js';

export interface AccessClaims { sub: string; role: 'user' | 'admin'; guest: boolean }

export function signAccessToken(claims: AccessClaims): string {
  return jwt.sign(claims, config.jwtSecret, { expiresIn: config.accessTtlSec });
}

export function verifyAccessToken(token: string): AccessClaims {
  const decoded = jwt.verify(token, config.jwtSecret) as jwt.JwtPayload;
  return { sub: String(decoded.sub), role: decoded.role === 'admin' ? 'admin' : 'user', guest: Boolean(decoded.guest) };
}

const hash = (t: string) => crypto.createHash('sha256').update(t).digest('hex');

export async function issueRefreshToken(db: Db, userId: string): Promise<string> {
  const token = crypto.randomBytes(48).toString('base64url');
  await db.query(
    `INSERT INTO refresh_tokens (user_id, token_hash, expires_at) VALUES ($1, $2, now() + ($3 || ' days')::interval)`,
    [userId, hash(token), String(config.refreshTtlDays)]);
  return token;
}

/** Rotates a refresh token. Reuse of a revoked token revokes the whole family for that user. */
export async function rotateRefreshToken(db: Db, token: string): Promise<{ userId: string; refreshToken: string }> {
  const r = await db.query<{ id: string; user_id: string; revoked_at: Date | null; expires_at: Date }>(
    'SELECT id, user_id, revoked_at, expires_at FROM refresh_tokens WHERE token_hash = $1', [hash(token)]);
  const row = r.rows[0];
  if (!row) throw new HttpError(401, 'invalid_refresh_token');
  if (row.revoked_at) {
    await db.query('UPDATE refresh_tokens SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL', [row.user_id]);
    throw new HttpError(401, 'refresh_token_reused');
  }
  if (row.expires_at.getTime() < Date.now()) throw new HttpError(401, 'refresh_token_expired');
  await db.query('UPDATE refresh_tokens SET revoked_at = now() WHERE id = $1', [row.id]);
  return { userId: row.user_id, refreshToken: await issueRefreshToken(db, row.user_id) };
}

export async function revokeRefreshToken(db: Db, token: string): Promise<void> {
  await db.query('UPDATE refresh_tokens SET revoked_at = now() WHERE token_hash = $1 AND revoked_at IS NULL', [hash(token)]);
}
