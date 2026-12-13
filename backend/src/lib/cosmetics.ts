/** Cosmetic unlocks by level. Mirrored in lib/core/cosmetics.dart. Purely cosmetic: no purchases, no social gating. */
export const COSMETICS = {
  style: { explorer: 1, scout: 1, dreamer: 1, sage: 3, voyager: 5, legend: 8 },
  outfit: { basic: 1, hoodie: 2, cloak: 4, starlight: 6 },
  accessory: { none: 1, cap: 2, headphones: 3, lantern: 4, map: 5, crown: 10 },
  background: { dusk: 1, forest: 2, ocean: 3, ember: 5, aurora: 7 },
} as const;

export type CosmeticSlot = keyof typeof COSMETICS;

export function requiredLevel(slot: CosmeticSlot, id: string): number | undefined {
  return (COSMETICS[slot] as Record<string, number>)[id];
}
