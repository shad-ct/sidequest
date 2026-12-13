/**
 * Integration tests. Require a running PostGIS database:
 *   DATABASE_URL=postgres://sidequest:sidequest@localhost:5432/sidequest_test JWT_SECRET=... npm test
 * The suite migrates + seeds the database it is pointed at. Use a throwaway database.
 */
import crypto from 'node:crypto';
import request from 'supertest';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

const hasDb = Boolean(process.env.DATABASE_URL);
const d = hasDb ? describe : describe.skip;

d('SideQuest API', async () => {
  const { createApp } = await import('../src/app.js');
  const { migrate } = await import('../src/db/migrate.js');
  const { seed } = await import('../src/db/seed.js');
  const { pool } = await import('../src/db/pool.js');
  const app = createApp();
  const today = new Date().toISOString().slice(0, 10);

  async function registered(name: string) {
    const email = `${name}-${crypto.randomUUID().slice(0, 6)}@test.dev`;
    const r = await request(app).post('/v1/auth/register').send({ email, password: 'password123', username: `${name}${crypto.randomInt(1e6)}` });
    expect(r.status).toBe(201);
    return r.body as { accessToken: string; refreshToken: string; user: { id: string } };
  }

  beforeAll(async () => { await migrate(); await seed(); });
  afterAll(async () => { await pool.end(); });

  it('guest -> sync -> upgrade keeps progress', async () => {
    const g = (await request(app).post('/v1/auth/guest').send({})).body;
    const ev = { eventId: crypto.randomUUID(), type: 'mission_completed', payload: { missionId: 's01', completedAt: new Date().toISOString(), localDate: today } };
    const s1 = await request(app).post('/v1/sync/events').set('Authorization', `Bearer ${g.accessToken}`).send({ events: [ev] });
    expect(s1.body.results[0].status).toBe('accepted');
    // Duplicate replay is safe
    const s2 = await request(app).post('/v1/sync/events').set('Authorization', `Bearer ${g.accessToken}`).send({ events: [ev] });
    expect(s2.body.results[0].status).toBe('duplicate');
    expect(s2.body.progress.xp).toBe(20);
    const up = await request(app).post('/v1/auth/upgrade').set('Authorization', `Bearer ${g.accessToken}`)
      .send({ email: `g-${crypto.randomUUID().slice(0, 6)}@test.dev`, password: 'password123', username: `guest${crypto.randomInt(1e6)}` });
    expect(up.status).toBe(200);
    expect(up.body.user.isGuest).toBe(false);
    const p = await request(app).get('/v1/collection/progress').set('Authorization', `Bearer ${up.body.accessToken}`);
    expect(p.body.xp).toBe(20);
  });

  it('same mission twice in a day only awards XP once', async () => {
    const u = await registered('xp');
    const mk = () => ({ eventId: crypto.randomUUID(), type: 'mission_completed', payload: { missionId: 'c01', completedAt: new Date().toISOString(), localDate: today } });
    const r = await request(app).post('/v1/sync/events').set('Authorization', `Bearer ${u.accessToken}`).send({ events: [mk(), mk()] });
    expect(r.body.progress.xp).toBe(20);
    expect(r.body.newAchievements).toContain('first_contact');
  });

  it('discovery requires opt-in and encounters need mutual consent', async () => {
    const a = await registered('alice');
    const b = await registered('bob');
    const auth = (t: string) => ({ Authorization: `Bearer ${t}` });
    const notYet = await request(app).put('/v1/discovery/presence').set(auth(a.accessToken)).send({ cell: '993:7626' });
    expect(notYet.status).toBe(409);
    await request(app).put('/v1/discovery/discoverable').set(auth(a.accessToken)).send({ enabled: true });
    await request(app).put('/v1/discovery/discoverable').set(auth(b.accessToken)).send({ enabled: true });
    await request(app).put('/v1/discovery/presence').set(auth(a.accessToken)).send({ cell: '993:7626' });
    const pb = await request(app).put('/v1/discovery/presence').set(auth(b.accessToken)).send({ cell: '993:7627' });
    const nearby = await request(app).get('/v1/discovery/nearby').set(auth(a.accessToken));
    expect(nearby.body.participants).toHaveLength(1);
    expect(JSON.stringify(nearby.body)).not.toContain(b.user.id); // no user ids leak
    const req1 = await request(app).post('/v1/encounters').set(auth(a.accessToken)).send({ presenceId: pb.body.presenceId });
    expect(req1.status).toBe(201);
    const resp = await request(app).post(`/v1/encounters/${req1.body.encounter.id}/respond`).set(auth(b.accessToken)).send({ action: 'accept' });
    expect(resp.body.encounter.status).toBe('accepted');
    const fr = await request(app).post('/v1/social/friends/requests').set(auth(a.accessToken)).send({ encounterId: req1.body.encounter.id });
    expect(fr.status).toBe(201);
    await request(app).post(`/v1/social/friends/requests/${fr.body.requestId}/respond`).set(auth(b.accessToken)).send({ action: 'accept' });
    const friends = await request(app).get('/v1/social/friends').set(auth(a.accessToken));
    expect(friends.body.friends).toHaveLength(1);
    // Disabling discoverability removes presence immediately
    await request(app).put('/v1/discovery/discoverable').set(auth(b.accessToken)).send({ enabled: false });
    const after = await request(app).get('/v1/discovery/nearby').set(auth(a.accessToken));
    expect(after.body.participants).toHaveLength(0);
  });

  it('group adventure completes and unlocks community spirit', async () => {
    const a = await registered('adv1');
    const b = await registered('adv2');
    const c = await request(app).post('/v1/adventures').set('Authorization', `Bearer ${a.accessToken}`).send({ templateId: 'story_collectors' });
    expect(c.status).toBe(201);
    const code = c.body.adventure.joinCode;
    const j = await request(app).post('/v1/adventures/join').set('Authorization', `Bearer ${b.accessToken}`).send({ code });
    expect(j.body.adventure.participants).toHaveLength(2);
    const id = c.body.adventure.id;
    for (const t of [a, b]) {
      await request(app).post(`/v1/adventures/${id}/progress`).set('Authorization', `Bearer ${t.accessToken}`).send({ eventId: crypto.randomUUID(), taskIdx: 0 });
    }
    const dres = await request(app).get(`/v1/adventures/${id}`).set('Authorization', `Bearer ${a.accessToken}`);
    expect(dres.body.adventure.status).toBe('completed');
    const ach = await request(app).get('/v1/collection/achievements').set('Authorization', `Bearer ${a.accessToken}`);
    expect(ach.body.achievements.find((x: any) => x.id === 'community_spirit').unlockedAt).toBeTruthy();
  });
});
