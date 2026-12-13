import { Router } from 'express';
import { z } from 'zod';
import { pool, withTx } from '../db/pool.js';
import { cellFor } from '../lib/cells.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { me, requireAdmin, requireAuth } from '../middleware/auth.js';
import { toContentMission } from './missions.js';

export const adminRouter = Router();
adminRouter.use(requireAuth, requireAdmin);

const localized = z.record(z.string().min(2).max(8), z.string().max(2000)).refine((o) => typeof o.en === 'string' && o.en.length > 0, 'English text required');

const missionSchema = z.object({
  id: z.string().regex(/^[a-z0-9_-]{2,64}$/),
  category: z.string(),
  difficulty: z.number().int().min(1).max(3),
  minutes: z.number().int().min(1).max(600),
  xp: z.number().int().min(0).max(500),
  comfortLevel: z.number().int().min(1).max(6),
  title: localized, description: localized,
  experience: z.object({ key: z.string().regex(/^[a-z0-9_]{2,80}$/), en: z.string() }).passthrough(),
  tags: z.array(z.string().max(30)).max(10).default([]),
  prompts: z.array(localized).max(10).default([]),
  safety: localized.nullable().default(null),
  isActive: z.boolean().default(true),
});

// ---------- Missions ----------
adminRouter.get('/missions', asyncHandler(async (_req, res) => {
  const r = await pool.query('SELECT * FROM missions ORDER BY category_id, id');
  res.json({ missions: r.rows.map((m) => ({ ...toContentMission(m), isActive: m.is_active })) });
}));

adminRouter.post('/missions', asyncHandler(async (req, res) => {
  const m = missionSchema.parse(req.body);
  await pool.query(
    `INSERT INTO missions (id, category_id, difficulty, est_minutes, xp, comfort_level, title, description, experience, prompts, safety, tags, is_active)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)`,
    [m.id, m.category, m.difficulty, m.minutes, m.xp, m.comfortLevel, m.title, m.description, m.experience, JSON.stringify(m.prompts), m.safety, m.tags, m.isActive]);
  res.status(201).json({ id: m.id });
}));

adminRouter.put('/missions/:id', asyncHandler(async (req, res) => {
  const m = missionSchema.omit({ id: true }).parse(req.body);
  const r = await pool.query(
    `UPDATE missions SET category_id=$2, difficulty=$3, est_minutes=$4, xp=$5, comfort_level=$6, title=$7, description=$8, experience=$9,
       prompts=$10, safety=$11, tags=$12, is_active=$13, updated_at=now() WHERE id=$1`,
    [req.params.id, m.category, m.difficulty, m.minutes, m.xp, m.comfortLevel, m.title, m.description, m.experience, JSON.stringify(m.prompts), m.safety, m.tags, m.isActive]);
  if (!r.rowCount) throw new HttpError(404, 'mission_not_found');
  res.json({ id: req.params.id });
}));

/** Soft delete (deactivate) so historical completions stay valid. */
adminRouter.delete('/missions/:id', asyncHandler(async (req, res) => {
  await pool.query('UPDATE missions SET is_active = false, updated_at = now() WHERE id = $1', [req.params.id]);
  res.status(204).end();
}));

// ---------- Categories ----------
adminRouter.get('/categories', asyncHandler(async (_req, res) => {
  res.json({ categories: (await pool.query('SELECT * FROM mission_categories ORDER BY sort_order')).rows });
}));
adminRouter.put('/categories/:id', asyncHandler(async (req, res) => {
  const b = z.object({ name: localized, icon: z.string().max(30).optional(), sortOrder: z.number().int().default(0) }).parse(req.body);
  await pool.query(
    `INSERT INTO mission_categories (id, name, icon, sort_order) VALUES ($1,$2,$3,$4)
     ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, icon=EXCLUDED.icon, sort_order=EXCLUDED.sort_order`,
    [req.params.id, b.name, b.icon ?? null, b.sortOrder]);
  res.json({ id: req.params.id });
}));

// ---------- Packs ----------
adminRouter.put('/packs/:id', asyncHandler(async (req, res) => {
  const b = z.object({ name: localized, description: z.record(z.string(), z.string()).default({}), missionIds: z.array(z.string()).max(500), isActive: z.boolean().default(true) }).parse(req.body);
  await withTx(async (c) => {
    await c.query(
      `INSERT INTO mission_packs (id, name, description, is_active) VALUES ($1,$2,$3,$4)
       ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, description=EXCLUDED.description, is_active=EXCLUDED.is_active,
         version = mission_packs.version + 1, updated_at = now()`, [req.params.id, b.name, b.description, b.isActive]);
    await c.query('DELETE FROM mission_pack_items WHERE pack_id = $1', [req.params.id]);
    for (const mid of b.missionIds) await c.query('INSERT INTO mission_pack_items (pack_id, mission_id) VALUES ($1,$2)', [req.params.id, mid]);
  });
  res.json({ id: req.params.id });
}));

// ---------- Hotspots ----------
const hotspotSchema = z.object({
  name: z.string().min(2).max(120), description: z.string().max(1000).default(''),
  category: z.enum(['park', 'library', 'museum', 'square', 'campus', 'community_centre', 'event', 'other']),
  lat: z.number().min(-90).max(90), lng: z.number().min(-180).max(180),
  activityInfo: z.string().max(500).optional(), startsAt: z.string().datetime({ offset: true }).optional(), endsAt: z.string().datetime({ offset: true }).optional(),
  challengeMissionIds: z.array(z.string()).max(10).default([]), isActive: z.boolean().default(true),
});

adminRouter.get('/hotspots', asyncHandler(async (_req, res) => {
  const r = await pool.query(`SELECT id, name, description, category, ST_Y(location::geometry) AS lat, ST_X(location::geometry) AS lng, source, is_active FROM social_hotspots ORDER BY created_at DESC LIMIT 500`);
  res.json({ hotspots: r.rows });
}));

adminRouter.post('/hotspots', asyncHandler(async (req, res) => {
  const h = hotspotSchema.parse(req.body);
  const id = await withTx(async (c) => {
    const r = await c.query<{ id: string }>(
      `INSERT INTO social_hotspots (name, description, category, location, cell, activity_info, starts_at, ends_at, is_active, created_by)
       VALUES ($1,$2,$3, ST_SetSRID(ST_MakePoint($4,$5),4326)::geography, $6, $7, $8, $9, $10, $11) RETURNING id`,
      [h.name, h.description, h.category, h.lng, h.lat, cellFor(h.lat, h.lng), h.activityInfo ?? null, h.startsAt ?? null, h.endsAt ?? null, h.isActive, me(req).id]);
    for (const mid of h.challengeMissionIds) await c.query('INSERT INTO hotspot_challenges (hotspot_id, mission_id) VALUES ($1,$2)', [r.rows[0].id, mid]);
    return r.rows[0].id;
  });
  res.status(201).json({ id });
}));

adminRouter.put('/hotspots/:id', asyncHandler(async (req, res) => {
  const h = hotspotSchema.parse(req.body);
  await withTx(async (c) => {
    const r = await c.query(
      `UPDATE social_hotspots SET name=$2, description=$3, category=$4, location=ST_SetSRID(ST_MakePoint($5,$6),4326)::geography, cell=$7,
         activity_info=$8, starts_at=$9, ends_at=$10, is_active=$11, updated_at=now() WHERE id=$1`,
      [req.params.id, h.name, h.description, h.category, h.lng, h.lat, cellFor(h.lat, h.lng), h.activityInfo ?? null, h.startsAt ?? null, h.endsAt ?? null, h.isActive]);
    if (!r.rowCount) throw new HttpError(404, 'hotspot_not_found');
    await c.query('DELETE FROM hotspot_challenges WHERE hotspot_id = $1', [req.params.id]);
    for (const mid of h.challengeMissionIds) await c.query('INSERT INTO hotspot_challenges (hotspot_id, mission_id) VALUES ($1,$2)', [req.params.id, mid]);
  });
  res.json({ id: req.params.id });
}));

adminRouter.delete('/hotspots/:id', asyncHandler(async (req, res) => {
  await pool.query('UPDATE social_hotspots SET is_active = false, updated_at = now() WHERE id = $1', [req.params.id]);
  res.status(204).end();
}));

// ---------- Moderation ----------
adminRouter.get('/reports', asyncHandler(async (req, res) => {
  const { status } = z.object({ status: z.enum(['open', 'reviewed', 'actioned', 'dismissed']).default('open') }).parse(req.query);
  const r = await pool.query(
    `SELECT r.*, s.body AS story_body FROM reports r LEFT JOIN stories s ON r.target_type = 'story' AND s.id::text = r.target_id
      WHERE r.status = $1 ORDER BY r.created_at LIMIT 200`, [status]);
  res.json({ reports: r.rows });
}));

adminRouter.post('/reports/:id/resolve', asyncHandler(async (req, res) => {
  const b = z.object({ status: z.enum(['reviewed', 'actioned', 'dismissed']), suspendUser: z.boolean().default(false), hideStory: z.boolean().default(false) }).parse(req.body);
  await withTx(async (c) => {
    const r = await c.query(`UPDATE reports SET status=$2, reviewed_by=$3, reviewed_at=now() WHERE id=$1 RETURNING target_type, target_id`, [req.params.id, b.status, me(req).id]);
    if (!r.rowCount) throw new HttpError(404, 'report_not_found');
    const { target_type, target_id } = r.rows[0];
    if (b.suspendUser && target_type === 'user') {
      await c.query(`UPDATE users SET status='suspended' WHERE id::text = $1`, [target_id]);
      await c.query(`UPDATE refresh_tokens SET revoked_at = now() WHERE user_id::text = $1 AND revoked_at IS NULL`, [target_id]);
      await c.query(`DELETE FROM presence WHERE user_id::text = $1`, [target_id]);
    }
    if (b.hideStory && target_type === 'story') await c.query(`UPDATE stories SET status='hidden' WHERE id::text = $1`, [target_id]);
  });
  res.json({ ok: true });
}));

adminRouter.get('/stories', asyncHandler(async (req, res) => {
  const { status } = z.object({ status: z.enum(['visible', 'pending_review', 'hidden']).default('pending_review') }).parse(req.query);
  const r = await pool.query('SELECT id, body, status, report_count, created_at FROM stories WHERE status = $1 ORDER BY created_at DESC LIMIT 200', [status]);
  res.json({ stories: r.rows });
}));

adminRouter.post('/stories/:id/status', asyncHandler(async (req, res) => {
  const { status } = z.object({ status: z.enum(['visible', 'pending_review', 'hidden']) }).parse(req.body);
  await pool.query('UPDATE stories SET status = $2 WHERE id = $1', [req.params.id, status]);
  res.json({ status });
}));

adminRouter.post('/users/:id/status', asyncHandler(async (req, res) => {
  const { status } = z.object({ status: z.enum(['active', 'suspended']) }).parse(req.body);
  await pool.query('UPDATE users SET status = $2 WHERE id = $1', [req.params.id, status]);
  if (status === 'suspended') {
    await pool.query('UPDATE refresh_tokens SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL', [req.params.id]);
    await pool.query('DELETE FROM presence WHERE user_id = $1', [req.params.id]);
  }
  res.json({ status });
}));
