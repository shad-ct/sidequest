/**
 * Lightweight, dependency-free text checks. This is a first line of defence only;
 * reports + the admin review queue are the real moderation mechanism.
 */
const PHONE = /(\+?\d[\d\s().-]{7,}\d)/;
const EMAIL = /[\w.+-]+@[\w-]+\.[\w.-]+/;
const URL = /(https?:\/\/|www\.)\S+/i;
const HANDLE = /(^|\s)@[A-Za-z0-9_.]{2,}/;
// Deliberately short; extend via admin tooling or a proper list for your locale.
const BLOCKLIST = ['kill yourself', 'kys', 'nazi', 'rape'];

export function checkStoryText(body: string): { ok: true } | { ok: false; reason: string } {
  const text = body.trim();
  if (text.length < 10) return { ok: false, reason: 'too_short' };
  if (text.length > 1000) return { ok: false, reason: 'too_long' };
  if (PHONE.test(text) || EMAIL.test(text)) return { ok: false, reason: 'contains_contact_details' };
  if (URL.test(text)) return { ok: false, reason: 'contains_link' };
  if (HANDLE.test(text)) return { ok: false, reason: 'contains_social_handle' };
  const lower = text.toLowerCase();
  if (BLOCKLIST.some((w) => lower.includes(w))) return { ok: false, reason: 'inappropriate_language' };
  return { ok: true };
}

export const USERNAME_RE = /^[\p{L}\p{N}_.-]{3,24}$/u;
