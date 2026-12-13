import { HttpError } from './errors.js';

/**
 * Coarse location grid. A cell is ~1.1 km tall (and up to ~1.1 km wide).
 * Devices compute the cell locally and send ONLY the cell id, never coordinates.
 * The Flutter app implements the identical formula in lib/core/geo_cells.dart.
 */
export const CELL_SIZE_DEG = 0.01;
const CELL_RE = /^-?\d{1,5}:-?\d{1,5}$/;

export function cellFor(lat: number, lng: number): string {
  return `${Math.floor(lat / CELL_SIZE_DEG)}:${Math.floor(lng / CELL_SIZE_DEG)}`;
}

export function parseCell(cell: string): { i: number; j: number } {
  if (!CELL_RE.test(cell)) throw new HttpError(400, 'invalid_cell');
  const [i, j] = cell.split(':').map(Number);
  if (Math.abs(i * CELL_SIZE_DEG) > 90 || Math.abs(j * CELL_SIZE_DEG) > 180) throw new HttpError(400, 'invalid_cell');
  return { i, j };
}

/** The cell plus its 8 neighbours (a ~3 km square). */
export function neighbourhood(cell: string): string[] {
  const { i, j } = parseCell(cell);
  const out: string[] = [];
  for (let di = -1; di <= 1; di++) for (let dj = -1; dj <= 1; dj++) out.push(`${i + di}:${j + dj}`);
  return out;
}

export function cellCenter(cell: string): { lat: number; lng: number } {
  const { i, j } = parseCell(cell);
  return { lat: (i + 0.5) * CELL_SIZE_DEG, lng: (j + 0.5) * CELL_SIZE_DEG };
}
