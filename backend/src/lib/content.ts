import fs from 'node:fs';
import path from 'node:path';
import { config } from '../config.js';

export type Localized = Record<string, string>;

export interface ContentMission {
  id: string; category: string; difficulty: number; minutes: number; xp: number; comfortLevel: number;
  title: Localized; description: Localized; experience: { key: string } & Localized;
  tags: string[]; prompts: Localized[]; safety: Localized | null;
}
export interface AdventureTemplate {
  id: string; title: Localized; description: Localized; minParticipants: number; maxParticipants: number;
  tasks: { title: Localized; scope: 'group' | 'each'; target: number }[];
}

function readJson<T>(file: string): T {
  return JSON.parse(fs.readFileSync(path.join(config.contentDir, file), 'utf8')) as T;
}

let cache: { templates: AdventureTemplate[]; challenges: Localized[] } | null = null;

export function staticContent() {
  if (!cache) {
    cache = {
      templates: readJson<AdventureTemplate[]>('adventure_templates.json'),
      challenges: readJson<Localized[]>('encounter_challenges.json'),
    };
  }
  return cache;
}

export const readContentFile = readJson;
