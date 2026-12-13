import type { NextFunction, Request, Response } from 'express';
import { HttpError } from '../lib/errors.js';
import { verifyAccessToken } from '../lib/tokens.js';

export interface AuthUser { id: string; role: 'user' | 'admin'; guest: boolean }

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express { interface Request { user?: AuthUser } }
}

function readUser(req: Request): AuthUser | undefined {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) return undefined;
  try {
    const c = verifyAccessToken(header.slice(7));
    return { id: c.sub, role: c.role, guest: c.guest };
  } catch {
    throw new HttpError(401, 'invalid_token');
  }
}

export function optionalAuth(req: Request, _res: Response, next: NextFunction) {
  try { req.user = readUser(req); next(); } catch (e) { next(e); }
}

export function requireAuth(req: Request, _res: Response, next: NextFunction) {
  try {
    const u = readUser(req);
    if (!u) throw new HttpError(401, 'auth_required');
    req.user = u;
    next();
  } catch (e) { next(e); }
}

/** Social features (discovery, encounters, friends, stories) need a registered account, not a guest. */
export function requireRegistered(req: Request, _res: Response, next: NextFunction) {
  if (!req.user) return next(new HttpError(401, 'auth_required'));
  if (req.user.guest) return next(new HttpError(403, 'registration_required', 'Create an account to use social features'));
  next();
}

export function requireAdmin(req: Request, _res: Response, next: NextFunction) {
  if (req.user?.role !== 'admin') return next(new HttpError(403, 'admin_only'));
  next();
}

export const me = (req: Request): AuthUser => {
  if (!req.user) throw new HttpError(401, 'auth_required');
  return req.user;
};
