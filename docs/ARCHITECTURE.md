# Architecture

## Overview

```
┌──────────────────────────── Flutter app ────────────────────────────┐
│ features/*  (screens)                                                │
│     │ watch/read                                                     │
│ state/*  Riverpod: settings · auth · sync · providers                │
│     │                                                                │
│ data/*                                                               │
│   ContentRepository ── assets/content/*.json  (bundled core pack)    │
│                     └─ Drift: downloaded_packs                       │
│   ProgressRepository ─ Drift: completions, journal_entries,          │
│                               mission_states, outbox_events          │
│   ApiClient (HTTP+JWT, auto-refresh) · SocialApi · RealtimeService   │
└───────────────────────────────┬──────────────────────────────────────┘
                                │ HTTPS /v1/*  +  Socket.IO (registered users)
┌───────────────────────────────▼──────────────────────────────────────┐
│ Express app (routes/*) → lib/* (sync, progression, presence, …)      │
│ PostgreSQL + PostGIS        Redis (optional: rate limiting)          │
└──────────────────────────────────────────────────────────────────────┘
```

Layering in the app follows a repository pattern: **presentation** (`features/`, `widgets/`) → **state** (`state/`, Riverpod) → **data** (`data/`: repositories, local DB, remote clients). Pure business rules live in `core/progression.dart` and are mirrored 1:1 in `backend/src/lib/progression.ts`.

## Account model

| Mode | How | Can do |
|---|---|---|
| Local guest | No account at all (default) | Everything offline: missions, prompts, journal, XP, achievements, comfort journey |
| Server guest | Created silently the first time the device is online (`POST /auth/guest`, no personal data) | Backup + sync, mission packs, browse stories, private group adventures |
| Registered | Email + password, or upgrade of the guest account in place (`POST /auth/upgrade`) | All social features: discovery, encounters, friends, public adventures, posting stories |

Social features require a registered account by design: it gives moderation something to act on (suspension, report history) without asking for phone numbers or photos.

## Offline-first synchronisation

1. Every local action (mission completed, journal entry, adventure contribution) is written to SQLite **and** to `outbox_events` in one transaction, with a **device-generated UUID** (`eventId`).
2. `SyncController` runs on start, on reconnect, after each completion and every 5 minutes:
   - **Push:** batches of ≤100 outbox events → `POST /v1/sync/events` (adventure contributions go to `POST /v1/adventures/:id/progress` with the same eventId).
     - `accepted` / `duplicate` → removed from outbox, row marked `synced`.
     - `rejected` (e.g. unknown mission) → parked (`attempts = 999`, `lastError` kept). **The local completion is never deleted.**
     - Network error → attempts++ and stop; retried later.
   - **Pull:** `GET /v1/sync/completions?since=<lastPullAt>` → upserted by eventId (handles reinstall and multiple devices).
   - **Refresh:** `GET /v1/collection/progress` → server-only achievements (e.g. Community Spirit, hotspot-based Local Explorer).
3. **Idempotency:** `event_id` is the primary key server-side; `INSERT … ON CONFLICT DO NOTHING`. Replaying a batch is always safe.
4. **Deterministic conflict resolution:** completions form an append-only set keyed by eventId (union). The one rule that needs ordering, "XP for a mission at most once per local day", is applied server-side in a fixed order (completedAt, then eventId) under a per-user advisory lock. The server's `xpAwarded` is written back to the device, so all devices converge.
5. Single-flight token refresh prevents refresh-token reuse detection from logging users out when several requests 401 at once.

## Privacy model

- **Location** is read only on the Explore screen (or when creating a public adventure), once, at `LocationAccuracy.low`, in the foreground. On the device it is converted to a **grid cell of 0.01° (~1.1 km)** and the raw coordinates are discarded. Only the cell id (e.g. `993:7626`) is ever sent.
- **Discovery** is off by default. When on, the device sends a presence heartbeat every 2 minutes only while the app is in the foreground. Presence rows live in an `UNLOGGED` table with a 5-minute TTL and are deleted immediately when discoverability is turned off (instant invisibility).
- Nearby results cover the 3×3 neighbourhood (~3 km square). The response contains **no user ids, no cells and no coordinates**: only a transient `presenceId`, a random alias that changes each session, the avatar, and *shared* interests (only if that person enabled sharing).
- The map shows the *user's own* approximate area and public hotspots, never other players' positions.
- **Encounters** need both sides to agree. If both request each other simultaneously, it counts as mutual consent. Requests expire after 10 minutes; "Ignore" is silent to the requester. Block/report work from the encounter without ever revealing the other user's id.
- **Experiences** are stored as personal achievements ("Heard a childhood story"), never as records of other people. Journal prompts and story guidance discourage identifying third parties; stories reject phone numbers, emails, links and @handles.
- **Popularity** of hotspots is a real count of check-ins in the last 7 days, bucketed (`new`/`quiet`/`active`/`busy`). Nothing is fabricated and no simulated players exist anywhere in the code.
- No background location permission is requested. Android manifest uses `ACCESS_COARSE_LOCATION` only.
- Account deletion (`DELETE /v1/users/me`) cascades all personal data; stories become authorless.

## Progression rules (shared)

- XP by difficulty: easy 20, medium 40, challenging 70. At most once per mission per local day.
- Level `n` starts at `50·n·(n−1)` XP (L2 = 100, L3 = 300, L5 = 1000).
- Streak is informational only. Nothing is ever removed for a break; the *Seven Sunrises* achievement counts distinct days, not consecutive ones.
- Comfort stage (1–6): advance by completing two distinct conversation/courage missions at the current stage. All stages stay open; nothing is locked.
- Achievements: First Contact, Curious Mind, Local Explorer, Story Collector, Brave Beginning, Community Spirit, Kind Soul, Seven Sunrises, Seasoned Adventurer.
- No reward depends on the raw number of strangers approached; there are no global leaderboards.

## Real-time

Socket.IO with JWT handshake auth. Each user joins `user:<id>`; adventure participants can join `adventure:<id>`. Events are listed in `docs/API.md`. If the socket is down, everything still works through REST + polling on refresh. Multi-instance deployments need the Socket.IO Redis adapter (see BUILD_LOG TODOs).

## Database

See `backend/migrations/001_init.sql`. Main entities: users, profiles, avatars, user_preferences, refresh_tokens, mission_categories, missions, mission_packs, mission_pack_items, conversation_prompts, mission_completions, journal_entries, user_experiences, achievements, user_achievements, presence (unlogged), encounter_requests, friendships, blocks, reports, social_hotspots (geography + GIST), hotspot_challenges, hotspot_visits, group_adventures, adventure_tasks, adventure_participants, adventure_progress, stories, story_reactions.

Notable constraints: unique pending encounter per pair (`LEAST/GREATEST` partial index), unique active friendship per pair, idempotent `event_id` primary keys, soft-delete of missions so history stays valid.
