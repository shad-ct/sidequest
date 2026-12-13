import crypto from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { pool, withTx } from '../db/pool.js';
import { neighbourhood, parseCell } from '../lib/cells.js';
import { staticContent } from '../lib/content.js';
import { asyncHandler, HttpError } from '../lib/errors.js';
import { refreshProgress } from '../lib/progression.js';
import { areFriends, publicProfile } from '../lib/social.js';
import { emitToAdventure, emitToUser } from '../realtime.js';
import { me, requireAuth } from '../middleware/auth.js';

export const adventuresRouter = Router();
adventuresRouter.use(requireAuth);

const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const joinCode = () => Array.from({ length: 6 }, () => CODE_ALPHABET[crypto.randomInt(CODE_ALPHABET.length)]).join('');

async function isParticipant(adventureId: string, userId: string) {
  const r = await pool.query('SELECT 1 FROM adventure_participants WHERE adventure_id = $1 AND user_id = $2 AND left_at IS NULL', [adventureId, userId]);
  return (r.rowCount ?? 0) > 0;
}

async function detail(adventureId: string, viewerId: string) {
  const a = await pool.query('SELECT * FROM group_adventures WHERE id = $1', [adventureId]);
  if (!a.rowCount) throw new HttpError(404, 'adventure_not_found');
  const adv = a.rows[0];
  const tasks = (await pool.query('SELECT idx, title, scope, target FROM adventure_tasks WHERE adventure_id = $1 ORDER BY idx', [adventureId])).rows;
  const participants = (await pool.query(
    'SELECT user_id, joined_at FROM adventure_participants WHERE adventure_id = $1 AND left_at IS NULL ORDER BY joined_at', [adventureId])).rows;
  const progress = (await pool.query(
    'SELECT event_id, task_idx, user_id, note, created_at FROM adventure_progress WHERE adventure_id = $1 ORDER BY created_at', [adventureId])).rows;
  const ids = participants.map((p) => p.user_id);
  const taskState = tasks.map((t) => {
    const entries = progress.filter((p) => p.task_idx === t.idx);
    const perUser = Object.fromEntries(ids.map((id) => [id, entries.filter((e) => e.user_id === id).length]));
    const complete = t.scope === 'group' ? entries.length >= t.target : ids.length > 0 && ids.every((id) => perUser[id] >= t.target);
    const done = t.scope === 'group' ? Math.min(entries.length, t.target) : ids.filter((id) => perUser[id] >= t.target).length;
    const total = t.scope === 'group' ? t.target : ids.length;
    return { idx: t.idx, title: t.title, scope: t.scope, target: t.target, done, total, complete, mine: perUser[viewerId] ?? 0 };
  });
  return {
    id: adv.id, templateId: adv.template_id, title: adv.title, description: adv.description, visibility: adv.visibility,
    joinCode: ids.includes(viewerId) ? adv.join_code : undefined, status: adv.status, maxParticipants: adv.max_participants,
    createdAt: adv.created_at, completedAt: adv.completed_at, endsAt: adv.ends_at, isCreator: adv.creator_id === viewerId,
    participants: await Promise.all(participants.map(async (p) => ({ ...(await publicProfile(pool, p.user_id)), joinedAt: p.joined_at }))),
    tasks: taskState,
    // Completion summary (no third-party details; notes are the participants' own words).
    summary: adv.status === 'completed' ? {
      contributions: progress.length,
      notes: progress.filter((p) => p.note).slice(-10).map((p) => ({ note: p.note, at: p.created_at })),
    } : undefined,
  };
}

adventuresRouter.get('/templates', (_req, res) => { res.json({ templates: staticContent().templates }); });

adventuresRouter.post('/', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const body = z.object({
    templateId: z.string(), visibility: z.enum(['public', 'private']).default('private'), cell: z.string().max(16).optional(),
    durationHours: z.number().int().min(1).max(24 * 14).default(48),
  }).parse(req.body);
  if (body.visibility === 'public') {
    if (me(req).guest) throw new HttpError(403, 'registration_required');
    if (!body.cell) throw new HttpError(400, 'cell_required_for_public');
    parseCell(body.cell);
  }
  const tpl = staticContent().templates.find((t) => t.id === body.templateId);
  if (!tpl) throw new HttpError(404, 'template_not_found');
  const id = await withTx(async (c) => {
    let code = joinCode();
    for (let i = 0; i < 5; i++) {
      const ex = await c.query('SELECT 1 FROM group_adventures WHERE join_code = $1', [code]);
      if (!ex.rowCount) break;
      code = joinCode();
    }
    const r = await c.query<{ id: string }>(
      `INSERT INTO group_adventures (template_id, title, description, creator_id, visibility, join_code, cell, max_participants, ends_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8, now() + ($9 || ' hours')::interval) RETURNING id`,
      [tpl.id, tpl.title, tpl.description, userId, body.visibility, code, body.visibility === 'public' ? body.cell : null, tpl.maxParticipants, String(body.durationHours)]);
    for (const [idx, t] of tpl.tasks.entries()) {
      await c.query('INSERT INTO adventure_tasks (adventure_id, idx, title, scope, target) VALUES ($1,$2,$3,$4,$5)', [r.rows[0].id, idx, t.title, t.scope, t.target]);
    }
    await c.query('INSERT INTO adventure_participants (adventure_id, user_id) VALUES ($1,$2)', [r.rows[0].id, userId]);
    return r.rows[0].id;
  });
  res.status(201).json({ adventure: await detail(id, userId) });
}));

adventuresRouter.get('/', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const r = await pool.query(
    `SELECT a.id FROM group_adventures a JOIN adventure_participants p ON p.adventure_id = a.id AND p.user_id = $1 AND p.left_at IS NULL
      ORDER BY (a.status = 'active') DESC, a.created_at DESC LIMIT 50`, [userId]);
  res.json({ adventures: await Promise.all(r.rows.map((row) => detail(row.id, userId))) });
}));

adventuresRouter.get('/public', asyncHandler(async (req, res) => {
  const { cell } = z.object({ cell: z.string().max(16) }).parse(req.query);
  const userId = me(req).id;
  const r = await pool.query(
    `SELECT a.id, a.template_id, a.title, a.description, a.max_participants, a.ends_at,
            (SELECT count(*) FROM adventure_participants p WHERE p.adventure_id = a.id AND p.left_at IS NULL)::int AS participants
       FROM group_adventures a
      WHERE a.visibility = 'public' AND a.status = 'active' AND a.ends_at > now() AND a.cell = ANY($1::text[])
        AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = $2 AND b.blocked_id = a.creator_id) OR (b.blocker_id = a.creator_id AND b.blocked_id = $2))
      ORDER BY a.created_at DESC LIMIT 20`, [neighbourhood(cell), userId]);
  res.json({ adventures: r.rows.map((a) => ({ id: a.id, templateId: a.template_id, title: a.title, description: a.description, participants: a.participants, maxParticipants: a.max_participants, endsAt: a.ends_at })) });
}));

adventuresRouter.get('/:id', asyncHandler(async (req, res) => {
  const userId = me(req).id;
  const d = await detail(String(req.params.id), userId);
  if (d.visibility === 'private' && !(await isParticipant(d.id, userId))) throw new HttpError(404, 'adventure_not_found');
  res.json({ adventure: d });
}));

async function join(adventureId: string, userId: string) {
  await withTx(async (c) => {
    const a = await c.query('SELECT status, max_participants, ends_at FROM group_adventures WHERE id = $1 FOR UPDATE', [adventureId]);
    if (!a.rowCount) throw new HttpError(404, 'adventure_not_found');
    if (a.rows[0].status !== 'active' || new Date(a.rows[0].ends_at) < new Date()) throw new HttpError(409, 'adventure_closed');
    const n = await c.query<{ n: number }>('SELECT count(*)::int AS n FROM adventure_participants WHERE adventure_id = $1 AND left_at IS NULL', [adventureId]);
    if (n.rows[0].n >= a.rows[0].max_participants) throw new HttpError(409, 'adventure_full');
    await c.query(`INSERT INTO adventure_participants (adventure_id, user_id) VALUES ($1,$2)
                   ON CONFLICT (adventure_id, user_id) DO UPDATE SET left_at = NULL`, [adventureId, userId]);
  });
  const d = await detail(adventureId, userId);
  emitToAdventure(adventureId, 'adventure:participant', { adventureId, participants: d.participants });
  return d;
}

adventuresRouter.post('/join', asyncHandler(async (req, res) => {
  const { code } = z.object({ code: z.string().trim().toUpperCase().length(6) }).parse(req.body);
  const r = await pool.query('SELECT id FROM group_adventures WHERE join_code = $1', [code]);
  if (!r.rowCount) throw new HttpError(404, 'invalid_code', 'No adventure with that code');
  res.json({ adventure: await join(r.rows[0].id, me(req).id) });
}));

adventuresRouter.post('/:id/join', asyncHandler(async (req, res) => {
  const r = await pool.query(`SELECT visibility FROM group_adventures WHERE id = $1`, [req.params.id]);
  if (r.rows[0]?.visibility !== 'public') throw new HttpError(404, 'adventure_not_found');
  if (me(req).guest) throw new HttpError(403, 'registration_required');
  res.json({ adventure: await join(String(req.params.id), me(req).id) });
}));

adventuresRouter.post('/:id/leave', asyncHandler(async (req, res) => {
  const id = String(req.params.id);
  await pool.query('UPDATE adventure_participants SET left_at = now() WHERE adventure_id = $1 AND user_id = $2', [id, me(req).id]);
  const d = await detail(id, me(req).id);
  emitToAdventure(id, 'adventure:participant', { adventureId: id, participants: d.participants });
  res.status(204).end();
}));

/** Contribute progress. eventId comes from the device so offline contributions can be retried safely. */
adventuresRouter.post('/:id/progress', asyncHandler(async (req, res) => {
  const id = String(req.params.id);
  const userId = me(req).id;
  const body = z.object({ eventId: z.string().uuid(), taskIdx: z.number().int().min(0), note: z.string().trim().max(280).optional() }).parse(req.body);
  if (!(await isParticipant(id, userId))) throw new HttpError(403, 'not_participant');
  const a = await pool.query('SELECT status FROM group_adventures WHERE id = $1', [id]);
  if (a.rows[0]?.status !== 'active') throw new HttpError(409, 'adventure_closed');
  const t = await pool.query('SELECT 1 FROM adventure_tasks WHERE adventure_id = $1 AND idx = $2', [id, body.taskIdx]);
  if (!t.rowCount) throw new HttpError(404, 'task_not_found');
  const ins = await pool.query(
    `INSERT INTO adventure_progress (event_id, adventure_id, task_idx, user_id, note) VALUES ($1,$2,$3,$4,$5) ON CONFLICT (event_id) DO NOTHING`,
    [body.eventId, id, body.taskIdx, userId, body.note ?? null]);

  let d = await detail(id, userId);
  if (d.status === 'active' && d.tasks.every((x) => x.complete)) {
    await pool.query(`UPDATE group_adventures SET status = 'completed', completed_at = now() WHERE id = $1 AND status = 'active'`, [id]);
    for (const p of d.participants) if (p.userId) await refreshProgress(pool, p.userId);
    d = await detail(id, userId);
  }
  emitToAdventure(id, 'adventure:progress', { adventureId: id, adventure: d });
  res.status(ins.rowCount ? 201 : 200).json({ duplicate: !ins.rowCount, adventure: d });
}));

adventuresRouter.post('/:id/invite', asyncHandler(async (req, res) => {
  const id = String(req.params.id);
  const userId = me(req).id;
  const { userIds } = z.object({ userIds: z.array(z.string().uuid()).min(1).max(10) }).parse(req.body);
  if (!(await isParticipant(id, userId))) throw new HttpError(403, 'not_participant');
  const d = await detail(id, userId);
  const from = await publicProfile(pool, userId);
  let sent = 0;
  for (const friendId of userIds) {
    if (!(await areFriends(pool, userId, friendId))) continue;
    const muted = await pool.query(
      `SELECT 1 FROM friendships WHERE status='accepted' AND ((requester_id=$1 AND addressee_id=$2 AND addressee_muted) OR (addressee_id=$1 AND requester_id=$2 AND requester_muted))`,
      [userId, friendId]);
    if (muted.rowCount) continue;
    emitToUser(friendId, 'adventure:invite', { adventureId: id, title: d.title, joinCode: d.joinCode, from });
    sent++;
  }
  res.json({ sent });
}));
