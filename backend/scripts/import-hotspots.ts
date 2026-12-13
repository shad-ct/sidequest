/**
 * Imports PUBLIC places (parks, libraries, museums, squares, community centres, universities)
 * from OpenStreetMap via the free Overpass API into social_hotspots.
 *
 *   HOTSPOT_BBOX=south,west,north,east npm run import:hotspots
 *
 * Re-running is safe (upsert on osm external_id). Please respect Overpass usage policy.
 */
import 'dotenv/config';
import { pool } from '../src/db/pool.js';
import { cellFor } from '../src/lib/cells.js';

const bbox = process.env.HOTSPOT_BBOX;
const url = process.env.OVERPASS_URL ?? 'https://overpass-api.de/api/interpreter';
if (!bbox) { console.error('Set HOTSPOT_BBOX=south,west,north,east'); process.exit(1); }

const query = `[out:json][timeout:60];
(
  nwr["leisure"="park"]["name"](${bbox});
  nwr["amenity"="library"]["name"](${bbox});
  nwr["tourism"="museum"]["name"](${bbox});
  nwr["place"="square"]["name"](${bbox});
  nwr["amenity"="community_centre"]["name"](${bbox});
  nwr["amenity"="university"]["name"](${bbox});
);
out center tags;`;

function categoryOf(tags: Record<string, string>): string {
  if (tags.leisure === 'park') return 'park';
  if (tags.amenity === 'library') return 'library';
  if (tags.tourism === 'museum') return 'museum';
  if (tags.place === 'square') return 'square';
  if (tags.amenity === 'community_centre') return 'community_centre';
  if (tags.amenity === 'university') return 'campus';
  return 'other';
}

const res = await fetch(url, { method: 'POST', body: new URLSearchParams({ data: query }), headers: { 'User-Agent': 'sidequest-hotspot-import/0.1' } });
if (!res.ok) { console.error('Overpass error', res.status, await res.text()); process.exit(1); }
const data = (await res.json()) as { elements: { type: string; id: number; lat?: number; lon?: number; center?: { lat: number; lon: number }; tags?: Record<string, string> }[] };

let n = 0;
for (const el of data.elements) {
  const lat = el.lat ?? el.center?.lat;
  const lng = el.lon ?? el.center?.lon;
  if (lat === undefined || lng === undefined || !el.tags?.name) continue;
  await pool.query(
    `INSERT INTO social_hotspots (name, description, category, location, cell, source, external_id)
     VALUES ($1, $2, $3, ST_SetSRID(ST_MakePoint($4,$5),4326)::geography, $6, 'osm', $7)
     ON CONFLICT (external_id) DO UPDATE SET name = EXCLUDED.name, category = EXCLUDED.category, location = EXCLUDED.location, cell = EXCLUDED.cell, updated_at = now()`,
    [el.tags.name, el.tags.description ?? '', categoryOf(el.tags), lng, lat, cellFor(lat, lng), `osm:${el.type}/${el.id}`]);
  n++;
}
console.log(`[hotspots] imported/updated ${n} public places`);
await pool.end();
