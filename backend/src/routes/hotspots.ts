import { Router } from 'express';
import { z } from 'zod';
import { pool } from '../db/pool.js';
import { cellCenter, neighbourhood, parseCell } from '../lib/cells.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { refreshProgress } from '../lib/progression.js';
import { todayKey } from '../lib/social.js';
import { me, requireAuth } from '../middleware/auth.js';
import { toContentMission } from './missions.js';

export const hotspotsRouter = Router();
hotspotsRouter.use(requireAuth);

/** Popularity is a real aggregate of check-ins in the last 7 days, bucketed. Never fabricated. */
function popularity(n: number): 'new' | 'quiet' | 'active' | 'busy' {
  if (n === 0) return 'new';
  if (n < 5) return 'quiet';
  if (n < 20) return 'active';
  return 'busy';
}

hotspotsRouter.get('/', asyncHandler(async (req, res) => {
  const { cell, radius } = z.object({ cell: z.string().max(16), radius: z.coerce.number().min(500).max(10000).default(3000) }).parse(req.query);
  parseCell(cell);
  const c = cellCenter(cell);
  const r = await pool.query(
    `SELECT h.id, h.name, h.description, h.category, h.activity_info, h.starts_at, h.ends_at,
            ST_Y(h.location::geometry) AS lat, ST_X(h.location::geometry) AS lng,
            (SELECT count(DISTINCT v.user_id) FROM hotspot_visits v WHERE v.hotspot_id = h.id AND v.visit_date > current_date - 7)::int AS recent_visitors,
            COALESCE((SELECT json_agg(m.*) FROM hotspot_challenges hc JOIN missions m ON m.id = hc.mission_id WHERE hc.hotspot_id = h.id AND m.is_active), '[]') AS challenges
       FROM social_hotspots h
      WHERE h.is_active AND (h.ends_at IS NULL OR h.ends_at > now())
        AND ST_DWithin(h.location, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography, $3)
      ORDER BY h.location <-> ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography
      LIMIT 50`, [c.lng, c.lat, radius]);
  res.json({
    hotspots: r.rows.map((h) => ({
      id: h.id, name: h.name, description: h.description, category: h.category, activityInfo: h.activity_info,
      startsAt: h.starts_at, endsAt: h.ends_at, lat: h.lat, lng: h.lng,
      popularity: popularity(h.recent_visitors), recentVisitors: h.recent_visitors,
      challenges: (h.challenges as Record<string, any>[]).map(toContentMission),
    })),
  });
}));

/** Check in at a public hotspot. Requires the device's current coarse cell to be next to the hotspot. */
hotspotsRouter.post('/:id/checkin', asyncHandler(async (req, res) => {
  const { cell } = z.object({ cell: z.string().max(16) }).parse(req.body);
  const userId = me(req).id;
  const h = await pool.query<{ cell: string }>('SELECT cell FROM social_hotspots WHERE id = $1 AND is_active', [req.params.id]);
  if (!h.rowCount) throw new HttpError(404, 'hotspot_not_found');
  if (!neighbourhood(cell).includes(h.rows[0].cell)) throw new HttpError(409, 'too_far', 'Get a little closer to check in');
  await pool.query('INSERT INTO hotspot_visits (hotspot_id, user_id, visit_date) VALUES ($1,$2,$3) ON CONFLICT DO NOTHING', [req.params.id, userId, todayKey()]);
  const newAchievements = await refreshProgress(pool, userId);
  res.json({ checkedIn: true, newAchievements });
}));
