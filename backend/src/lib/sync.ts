import { z } from 'zod';
import { pool, withTx } from '../db/pool.js';
import { refreshProgress } from './progression.js';

const isoDate = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);

export const syncEventSchema = z.discriminatedUnion('type', [
  z.object({
    eventId: z.string().uuid(),
    type: z.literal('mission_completed'),
    payload: z.object({ missionId: z.string().min(1).max(64), completedAt: z.string().datetime({ offset: true }), localDate: isoDate }),
  }),
  z.object({
    eventId: z.string().uuid(),
    type: z.literal('journal_entry'),
    payload: z.object({ body: z.string().trim().min(1).max(4000), missionId: z.string().max(64).nullable().optional(), createdAt: z.string().datetime({ offset: true }) }),
  }),
]);
export type SyncEvent = z.infer<typeof syncEventSchema>;

export interface SyncResult { eventId: string; status: 'accepted' | 'duplicate' | 'rejected'; reason?: string; xpAwarded?: number }

const DAY = 86_400_000;

/**
 * Idempotent, order-independent processing of device events.
 *  - eventId is the primary key => replaying a batch is safe (duplicate).
 *  - XP is awarded at most once per mission per local day; ties are broken by completedAt then eventId
 *    so every device and the server reach the same answer (deterministic conflict resolution).
 *  - A per-user advisory lock serialises concurrent batches from several devices.
 */
export async function processEvents(userId: string, events: SyncEvent[]): Promise<{ results: SyncResult[]; newAchievements: string[] }> {
  const sorted = [...events].sort((a, b) => {
    const ta = a.type === 'mission_completed' ? a.payload.completedAt : a.payload.createdAt;
    const tb = b.type === 'mission_completed' ? b.payload.completedAt : b.payload.createdAt;
    return ta === tb ? a.eventId.localeCompare(b.eventId) : Date.parse(ta) - Date.parse(tb);
  });

  const results = await withTx(async (c) => {
    await c.query('SELECT pg_advisory_xact_lock(hashtext($1))', [userId]);
    const out: SyncResult[] = [];
    for (const ev of sorted) {
      if (ev.type === 'mission_completed') {
        const { missionId, completedAt, localDate } = ev.payload;
        const at = Date.parse(completedAt);
        if (at > Date.now() + DAY) { out.push({ eventId: ev.eventId, status: 'rejected', reason: 'in_future' }); continue; }
        if (at < Date.now() - 400 * DAY) { out.push({ eventId: ev.eventId, status: 'rejected', reason: 'too_old' }); continue; }
        if (Math.abs(Date.parse(`${localDate}T12:00:00Z`) - at) > 2 * DAY) { out.push({ eventId: ev.eventId, status: 'rejected', reason: 'date_mismatch' }); continue; }
        const m = await c.query<{ xp: number }>('SELECT xp FROM missions WHERE id = $1', [missionId]);
        if (!m.rowCount) { out.push({ eventId: ev.eventId, status: 'rejected', reason: 'unknown_mission' }); continue; }

        const prior = await c.query(
          `SELECT 1 FROM mission_completions WHERE user_id = $1 AND mission_id = $2 AND local_date = $3 AND xp_awarded > 0 LIMIT 1`,
          [userId, missionId, localDate]);
        const xp = prior.rowCount ? 0 : m.rows[0].xp;
        const ins = await c.query(
          `INSERT INTO mission_completions (event_id, user_id, mission_id, local_date, completed_at, xp_awarded)
           VALUES ($1,$2,$3,$4,$5,$6) ON CONFLICT (event_id) DO NOTHING`,
          [ev.eventId, userId, missionId, localDate, completedAt, xp]);
        if (ins.rowCount) out.push({ eventId: ev.eventId, status: 'accepted', xpAwarded: xp });
        else {
          const ex = await c.query<{ user_id: string; xp_awarded: number }>('SELECT user_id, xp_awarded FROM mission_completions WHERE event_id = $1', [ev.eventId]);
          if (ex.rows[0]?.user_id !== userId) out.push({ eventId: ev.eventId, status: 'rejected', reason: 'event_id_conflict' });
          else out.push({ eventId: ev.eventId, status: 'duplicate', xpAwarded: ex.rows[0].xp_awarded });
        }
      } else {
        const { body, missionId, createdAt } = ev.payload;
        let mission: string | null = missionId ?? null;
        if (mission) {
          const m = await c.query('SELECT 1 FROM missions WHERE id = $1', [mission]);
          if (!m.rowCount) mission = null;
        }
        const ins = await c.query(
          `INSERT INTO journal_entries (event_id, user_id, mission_id, body, created_at) VALUES ($1,$2,$3,$4,$5)
           ON CONFLICT (event_id) DO NOTHING`, [ev.eventId, userId, mission, body, createdAt]);
        out.push({ eventId: ev.eventId, status: ins.rowCount ? 'accepted' : 'duplicate' });
      }
    }
    return out;
  });

  const newAchievements = results.some((r) => r.status === 'accepted') ? await refreshProgress(pool, userId) : [];
  return { results, newAchievements };
}
