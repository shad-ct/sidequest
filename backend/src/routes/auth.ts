import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { z } from 'zod';
import type pg from 'pg';
import crypto from 'node:crypto';
import { pool, withTx } from '../db/pool.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { limiter } from '../lib/rateLimit.js';
import { USERNAME_RE } from '../lib/moderation.js';
import { issueRefreshToken, revokeRefreshToken, rotateRefreshToken, signAccessToken } from '../lib/tokens.js';
import { me, requireAuth } from '../middleware/auth.js';

export const authRouter = Router();
const authLimiter = limiter('auth', 15 * 60_000, 30);

const username = z.string().trim().regex(USERNAME_RE, 'Username must be 3-24 letters, numbers, _ . or -');
const credentials = z.object({ email: z.string().trim().email().max(254), password: z.string().min(8).max(128) });
const registerSchema = credentials.extend({ username });

interface UserRow { id: string; email: string | null; is_guest: boolean; role: 'user' | 'admin'; status: string; username: string }

async function loadUser(db: pg.Pool | pg.PoolClient, id: string): Promise<UserRow> {
  const r = await db.query<UserRow>(
    `SELECT u.id, u.email, u.is_guest, u.role, u.status, p.username FROM users u JOIN profiles p ON p.user_id = u.id WHERE u.id = $1`, [id]);
  if (!r.rowCount) throw new HttpError(404, 'user_not_found');
  return r.rows[0];
}

async function session(db: pg.Pool | pg.PoolClient, user: UserRow) {
  return {
    user: { id: user.id, email: user.email, isGuest: user.is_guest, role: user.role, username: user.username },
    accessToken: signAccessToken({ sub: user.id, role: user.role, guest: user.is_guest }),
    refreshToken: await issueRefreshToken(db, user.id),
  };
}

async function guestName(c: pg.PoolClient): Promise<string> {
  for (let i = 0; i < 10; i++) {
    const name = `Wanderer${crypto.randomInt(1000, 999999)}`;
    const r = await c.query('SELECT 1 FROM profiles WHERE lower(username) = lower($1)', [name]);
    if (!r.rowCount) return name;
  }
  return `Wanderer${crypto.randomUUID().slice(0, 8)}`;
}

async function assertUsernameFree(db: pg.Pool | pg.PoolClient, name: string, exceptUserId?: string) {
  const r = await db.query('SELECT user_id FROM profiles WHERE lower(username) = lower($1)', [name]);
  if (r.rowCount && r.rows[0].user_id !== exceptUserId) throw new HttpError(409, 'username_taken');
}

async function assertEmailFree(db: pg.Pool | pg.PoolClient, email: string) {
  const r = await db.query('SELECT 1 FROM users WHERE lower(email) = lower($1)', [email]);
  if (r.rowCount) throw new HttpError(409, 'email_taken');
}

async function createUser(c: pg.PoolClient, opts: { email?: string; passwordHash?: string; username: string; language?: string }) {
  const u = await c.query<{ id: string }>(
    `INSERT INTO users (email, password_hash, is_guest) VALUES ($1,$2,$3) RETURNING id`,
    [opts.email ?? null, opts.passwordHash ?? null, !opts.email]);
  const id = u.rows[0].id;
  await c.query('INSERT INTO profiles (user_id, username) VALUES ($1,$2)', [id, opts.username]);
  await c.query('INSERT INTO avatars (user_id) VALUES ($1)', [id]);
  await c.query('INSERT INTO user_preferences (user_id, language) VALUES ($1,$2)', [id, opts.language === 'ml' ? 'ml' : 'en']);
  return id;
}

/** Anonymous guest account (no personal data). Used for backup/sync before registering. */
authRouter.post('/guest', authLimiter, asyncHandler(async (req, res) => {
  const body = z.object({ language: z.enum(['en', 'ml']).optional() }).parse(req.body ?? {});
  const result = await withTx(async (c) => {
    const id = await createUser(c, { username: await guestName(c), language: body.language });
    return session(c, await loadUser(c, id));
  });
  res.status(201).json(result);
}));

authRouter.post('/register', authLimiter, asyncHandler(async (req, res) => {
  const body = registerSchema.parse(req.body);
  const result = await withTx(async (c) => {
    await assertEmailFree(c, body.email);
    await assertUsernameFree(c, body.username);
    const id = await createUser(c, { email: body.email, passwordHash: await bcrypt.hash(body.password, 12), username: body.username });
    return session(c, await loadUser(c, id));
  });
  res.status(201).json(result);
}));

/** Guest account migration: converts the CURRENT guest account in place, so all synced progress is kept. */
authRouter.post('/upgrade', authLimiter, requireAuth, asyncHandler(async (req, res) => {
  const user = me(req);
  const body = registerSchema.parse(req.body);
  const result = await withTx(async (c) => {
    const current = await loadUser(c, user.id);
    if (!current.is_guest) throw new HttpError(409, 'already_registered');
    await assertEmailFree(c, body.email);
    await assertUsernameFree(c, body.username, user.id);
    await c.query(`UPDATE users SET email=$2, password_hash=$3, is_guest=false, updated_at=now() WHERE id=$1`,
      [user.id, body.email, await bcrypt.hash(body.password, 12)]);
    await c.query(`UPDATE profiles SET username=$2, updated_at=now() WHERE user_id=$1`, [user.id, body.username]);
    await c.query('UPDATE refresh_tokens SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL', [user.id]);
    return session(c, await loadUser(c, user.id));
  });
  res.json(result);
}));

authRouter.post('/login', authLimiter, asyncHandler(async (req, res) => {
  const body = credentials.parse(req.body);
  const r = await pool.query<{ id: string; password_hash: string; status: string }>(
    'SELECT id, password_hash, status FROM users WHERE lower(email) = lower($1)', [body.email]);
  const row = r.rows[0];
  // Constant-ish time: always run a bcrypt compare.
  const ok = await bcrypt.compare(body.password, row?.password_hash ?? '$2a$12$invalidinvalidinvalidinvalidinvalidinvalidinvalidinva');
  if (!row || !ok) throw new HttpError(401, 'invalid_credentials', 'Email or password is incorrect');
  if (row.status !== 'active') throw new HttpError(403, 'account_suspended');
  res.json(await session(pool, await loadUser(pool, row.id)));
}));

authRouter.post('/refresh', authLimiter, asyncHandler(async (req, res) => {
  const { refreshToken } = z.object({ refreshToken: z.string().min(20) }).parse(req.body);
  const result = await withTx(async (c) => {
    const { userId, refreshToken: next } = await rotateRefreshToken(c, refreshToken);
    const user = await loadUser(c, userId);
    if (user.status !== 'active') throw new HttpError(403, 'account_suspended');
    return {
      user: { id: user.id, email: user.email, isGuest: user.is_guest, role: user.role, username: user.username },
      accessToken: signAccessToken({ sub: user.id, role: user.role, guest: user.is_guest }),
      refreshToken: next,
    };
  });
  res.json(result);
}));

authRouter.post('/logout', asyncHandler(async (req, res) => {
  const { refreshToken } = z.object({ refreshToken: z.string().min(20) }).parse(req.body);
  await revokeRefreshToken(pool, refreshToken);
  res.status(204).end();
}));
