import bcrypt from 'bcryptjs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { pool, withTx } from './pool.js';
import { readContentFile, type ContentMission, type Localized } from '../lib/content.js';

interface MissionsDoc { categories: { id: string; name: Localized; icon: string }[]; missions: ContentMission[] }
interface PromptsDoc { categories: { id: string; name: Localized; prompts: { id: string; difficulty: number; question: Localized; followUps: Localized[] }[] }[] }
interface AchievementDef { id: string; icon: string; title: Localized; description: Localized }

export async function seed(): Promise<void> {
  const missionsDoc = readContentFile<MissionsDoc>('missions.json');
  const promptsDoc = readContentFile<PromptsDoc>('prompts.json');
  const achievements = readContentFile<AchievementDef[]>('achievements.json');

  await withTx(async (c) => {
    for (const [i, cat] of missionsDoc.categories.entries()) {
      await c.query(
        `INSERT INTO mission_categories (id, name, icon, sort_order) VALUES ($1,$2,$3,$4)
         ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, icon = EXCLUDED.icon, sort_order = EXCLUDED.sort_order`,
        [cat.id, cat.name, cat.icon, i]);
    }
    for (const m of missionsDoc.missions) {
      await c.query(
        `INSERT INTO missions (id, category_id, difficulty, est_minutes, xp, comfort_level, title, description, experience, prompts, safety, tags)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
         ON CONFLICT (id) DO UPDATE SET category_id=EXCLUDED.category_id, difficulty=EXCLUDED.difficulty, est_minutes=EXCLUDED.est_minutes,
           xp=EXCLUDED.xp, comfort_level=EXCLUDED.comfort_level, title=EXCLUDED.title, description=EXCLUDED.description,
           experience=EXCLUDED.experience, prompts=EXCLUDED.prompts, safety=EXCLUDED.safety, tags=EXCLUDED.tags, updated_at=now()`,
        [m.id, m.category, m.difficulty, m.minutes, m.xp, m.comfortLevel, m.title, m.description, m.experience,
         JSON.stringify(m.prompts), m.safety, m.tags]);
    }

    const packs: { id: string; name: Localized; description: Localized; filter: (m: ContentMission) => boolean }[] = [
      { id: 'core', name: { en: 'Core adventures', ml: 'പ്രധാന സാഹസങ്ങൾ' }, description: { en: 'The full starter library.' }, filter: () => true },
      { id: 'gentle-start', name: { en: 'Gentle start', ml: 'സൗമ്യമായ തുടക്കം' }, description: { en: 'Easy missions for your first week.' }, filter: (m) => m.difficulty === 1 },
      { id: 'story-hunter', name: { en: 'Story hunter', ml: 'കഥ തേടി' }, description: { en: 'Missions about hearing and collecting stories.' }, filter: (m) => m.tags.includes('story') },
      { id: 'solo-explorer', name: { en: 'Solo explorer', ml: 'ഒറ്റയ്ക്കൊരു യാത്ര' }, description: { en: 'Observation missions. No talking required.' }, filter: (m) => m.category === 'observation' },
    ];
    for (const p of packs) {
      await c.query(
        `INSERT INTO mission_packs (id, name, description) VALUES ($1,$2,$3)
         ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, description = EXCLUDED.description, version = mission_packs.version + 1, updated_at = now()`,
        [p.id, p.name, p.description]);
      await c.query('DELETE FROM mission_pack_items WHERE pack_id = $1', [p.id]);
      for (const m of missionsDoc.missions.filter(p.filter)) {
        await c.query('INSERT INTO mission_pack_items (pack_id, mission_id) VALUES ($1,$2)', [p.id, m.id]);
      }
    }

    for (const cat of promptsDoc.categories) {
      for (const pr of cat.prompts) {
        await c.query(
          `INSERT INTO conversation_prompts (id, category, category_name, difficulty, question, follow_ups) VALUES ($1,$2,$3,$4,$5,$6)
           ON CONFLICT (id) DO UPDATE SET category=EXCLUDED.category, category_name=EXCLUDED.category_name, difficulty=EXCLUDED.difficulty,
             question=EXCLUDED.question, follow_ups=EXCLUDED.follow_ups`,
          [pr.id, cat.id, cat.name, pr.difficulty, pr.question, JSON.stringify(pr.followUps)]);
      }
    }

    for (const [i, a] of achievements.entries()) {
      await c.query(
        `INSERT INTO achievements (id, title, description, icon, sort_order) VALUES ($1,$2,$3,$4,$5)
         ON CONFLICT (id) DO UPDATE SET title=EXCLUDED.title, description=EXCLUDED.description, icon=EXCLUDED.icon, sort_order=EXCLUDED.sort_order`,
        [a.id, a.title, a.description, a.icon, i]);
    }

    const adminEmail = process.env.SEED_ADMIN_EMAIL;
    const adminPassword = process.env.SEED_ADMIN_PASSWORD;
    if (adminEmail && adminPassword) {
      const hash = await bcrypt.hash(adminPassword, 12);
      const existing = await c.query<{ id: string }>('SELECT id FROM users WHERE lower(email) = lower($1)', [adminEmail]);
      if (existing.rowCount) {
        await c.query(`UPDATE users SET role='admin', password_hash=$2, is_guest=false WHERE id=$1`, [existing.rows[0].id, hash]);
      } else {
        const u = await c.query<{ id: string }>(
          `INSERT INTO users (email, password_hash, is_guest, role) VALUES ($1,$2,false,'admin') RETURNING id`, [adminEmail, hash]);
        const id = u.rows[0].id;
        await c.query(`INSERT INTO profiles (user_id, username) VALUES ($1, $2)`, [id, 'admin']);
        await c.query(`INSERT INTO avatars (user_id) VALUES ($1)`, [id]);
        await c.query(`INSERT INTO user_preferences (user_id) VALUES ($1)`, [id]);
      }
      console.log(`[seed] admin account ready: ${adminEmail}`);
    }
  });
  console.log(`[seed] ${missionsDoc.missions.length} missions, ${promptsDoc.categories.reduce((n, c) => n + c.prompts.length, 0)} prompts, ${achievements.length} achievements`);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  seed().then(() => pool.end()).catch((e) => { console.error(e); process.exit(1); });
}
