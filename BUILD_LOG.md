# Build log: SIDEQUEST v0.1.0

**Date:** 13 Dec 2026
**Built by:** AWS Quick (AI assistant), from `readme.md` (the SIDEQUEST spec)
**Instruction from owner:** build all phases at once; **do not run tests**; document how to test and what was done.

> ### ⚠️ Honest status
> All code was **written but never compiled, analysed, run or tested**. The build environment had no Flutter SDK, Android SDK, Node runtime or PostgreSQL. Expect a round of compile fixes (mostly small) before things run. The most likely ones are listed under [Known risks](#known-risks--likely-first-errors).

---

## 1. What was built

| Area | Delivered |
|---|---|
| **Content** | `content/`: 110 missions (22 each: conversation, observation, kindness, curiosity, social courage; 47 easy / 47 medium / 16 challenging), Malayalam titles for all; 33 conversation prompts in 11 categories with EN + ML questions and EN follow-ups; 4 openers + 11 rescue lines (EN + ML); 9 achievements (EN + ML titles); 4 group adventure templates; 5 encounter challenges (EN + ML) |
| **Database** | `backend/migrations/001_init.sql`: 27 tables covering every entity in spec §17, PostGIS geography + GIST index, partial unique indexes for pending encounters / active friendships, idempotent event-id primary keys, unlogged presence table |
| **Backend** | Express + TypeScript API with ~60 endpoints across 12 routers (auth, users, missions, sync, collection, discovery, encounters, social, hotspots, adventures, stories, admin); Socket.IO real-time; JWT access + rotating refresh tokens with reuse detection; zod validation; rate limiting (Redis-backed if `REDIS_URL`); migration runner; seed script; OSM Overpass hotspot importer; Dockerfile + docker-compose |
| **App** | Flutter app with 5-tab bottom navigation and 17 screens: onboarding, home, explore (map), quests (4 tabs incl. comfort journey), mission detail, conversation companion + rescue, encounter sheet, group adventures list + detail, collection (experiences/achievements/journal), stories wall, profile, auth, friends, privacy & safety, avatar editor, mission packs |
| **Offline** | Drift (SQLite) local-first storage with outbox; full offline play; background sync with retry, idempotency, parking of rejected events, pull for reinstall/multi-device |
| **Tests (written, not run)** | `backend/test/unit.test.ts`, `backend/test/api.test.ts` (integration), `app/test/progression_test.dart`, `app/test/repository_test.dart` |
| **Docs** | `README.md`, `docs/ARCHITECTURE.md`, `docs/API.md`, `TESTING.md`, this file |

Size: 101 files, ~16,000 lines (≈7,000 of which are content JSON, mirrored in two places).

### Definition of Done (spec §23): status

| Criterion | Status |
|---|---|
| Open as guest | ✅ implemented, untested |
| Download and access missions | ✅ bundled core pack + downloadable packs |
| Complete missions without internet | ✅ |
| Conversation companion offline | ✅ |
| Earn XP, unlock achievements | ✅ (local + server parity) |
| Personal experience journal | ✅ |
| Register and synchronise progress | ✅ guest upgrade in place + outbox sync |
| Optionally discover other users | ✅ opt-in, coarse cells |
| Two consenting users initiate an encounter | ✅ |
| Friend requests | ✅ |
| Create and join group adventures | ✅ private (code) + public nearby |
| Users control privacy | ✅ |
| Handles network failures gracefully | ✅ designed for; **must be verified** (TESTING E1, E11) |
| Feels like a coherent, polished RPG | 🟡 coherent dark-first design with animations; needs real-device polish pass and custom illustrations |

---

## 2. Key decisions (and deviations from the spec)

1. **Coarse location computed on the device.** The spec says "use coarse geographic cells". I went one step further: the app turns GPS into a 0.01° cell locally and **only sends the cell id**. The server never sees coordinates. Same formula in `core/geo_cells.dart` and `lib/cells.ts`.
2. **Nearby players are never drawn at positions.** The map shows only *your own* approximate 3 km area and public hotspots. Nearby players are a list. This avoids any triangulation of other people.
3. **Social features need a registered account**; guests (local or server) get everything else. This gives moderation something to act on without phone/photo verification.
4. **Silent anonymous server guest.** When the device first goes online, a no-PII guest account is created so progress is backed up. If you prefer explicit opt-in, remove the `ensureGuestSession()` call in `state/sync.dart` (sync then starts after registration only).
5. **Streaks are informational only.** To honour "never punish breaks", nothing is lost when a streak ends, and the day-based achievement (*Seven Sunrises*) counts distinct days, not consecutive ones.
6. **XP once per mission per local day.** Prevents grinding by repeatedly tapping "complete". It is deterministic across devices.
7. **No global leaderboards** were built (spec says avoid; "friends' challenges" are covered by group adventures).
8. **Admin = protected API, no web UI.** The spec allows "basic administrative interface or protected admin API".
9. **Presence in Postgres (unlogged table), not Redis.** Simpler, always works; Redis is used for rate limiting when available. Moving presence to Redis is a TODO for scale.
10. **Malayalam scope:** all mission *titles*, all prompt *questions*, openers, rescue lines, achievement titles, challenges and core UI strings are in Malayalam. Mission *descriptions* and follow-up questions fall back to English. The l10n is a small built-in map (`core/l10n.dart`) rather than ARB/intl codegen, to keep the build simple. Architecture supports more languages (add a key to every map).
11. **Drift** as specified; this needs a code-generation step (`build_runner`).
12. **Hotspots are not seeded with fake data.** Use the OSM importer for real public places, or add them via the admin API. Popularity is real check-in counts only.

---

## 3. Known risks / likely first errors

These are the places I'd look first when it doesn't compile:

| Risk | Where | Fix if it breaks |
|---|---|---|
| Drift generated code missing | `app/lib/data/local/database.dart` (`part 'database.g.dart'`) | Run `dart run build_runner build --delete-conflicting-outputs` |
| No `android/` / `ios/` folders | `app/` | Run `flutter create . --platforms=android,ios --project-name sidequest` (keeps `lib/`) |
| Package API drift (versions newer than written against) | `flutter_map` 7 (`Polygon`, `RichAttributionWidget`), `geolocator` 13 (`LocationSettings`), `socket_io_client` 2 (`OptionBuilder`, `onConnectError`), `connectivity_plus` 6 (list results), `go_router` 14 (`StatefulShellRoute`) | Pin the versions in `pubspec.yaml`, or adjust calls per the package changelog |
| Flutter version | `CardThemeData`, `Color.withValues`, `WidgetStateProperty` need Flutter ≥ 3.27 | Upgrade Flutter, or replace with `CardTheme` / `withOpacity` / `MaterialStateProperty` |
| `express-rate-limit` v8 (if `npm` resolves it) changes key-generator validation | `backend/src/lib/rateLimit.ts` | Keep `^7.x`, or use `ipKeyGenerator` helper |
| `rate-limit-redis` `sendCommand` typing | `rateLimit.ts` | Adjust cast; behaviour is standard ioredis usage |
| TS strictness on `pg` row typing | various routes | Add explicit row generics / `as` casts |
| Dart `switch` case-scoped variables | `shell_scaffold.dart`, `friends_screen.dart` | Variables were renamed to be unique; wrap case bodies in `{}` if the analyzer still complains |
| Socket.IO across multiple API instances | `realtime.ts` | Needs `@socket.io/redis-adapter` (TODO) |
| OSM tile usage policy | `AppConfig.tileUrl` | The public OSM tile server is fine for development only. Use your own tiles or a provider for production |

---

## 4. What still has to be done

### Must do before anyone uses it
1. **Compile & fix**: run every step in `TESTING.md §1` and fix errors.
2. **Run automated tests** (`TESTING.md §2`) and the **manual test plan** (`§4–§6`) on two real Android devices.
3. **Native-speaker review of all Malayalam** text (`content/*.json`, `app/lib/core/l10n.dart`).
4. **Safety review** of mission wording with someone experienced in community/social-anxiety work.
5. **Production config**: HTTPS, real `JWT_SECRET`, `CORS_ORIGINS` locked down, remove `usesCleartextTraffic`, own tile server, Android signing.
6. **Privacy policy & terms**, age gate (recommended 18+ for discovery/encounters), and an in-app "emergency / get help" link per region.

### Should do next
7. Socket.IO Redis adapter + move presence to Redis for horizontal scaling.
8. Push notifications (FCM) for encounter/friend/adventure events when the app is backgrounded (currently only in-app via Socket.IO).
9. A small web admin dashboard on top of the admin API.
10. Malayalam for mission descriptions + follow-ups; move l10n to ARB files.
11. Journal entry edit/delete with sync (currently add-only, to keep sync simple).
12. Widget + integration tests (`TESTING.md §2.4`).
13. Account email verification + password reset (needs an email provider; provide a dev fallback).
14. Pagination ("load more") on the stories wall (API already supports `before=`).
15. Better moderation: a larger blocklist / pluggable classifier, admin audit log, appeal flow.
16. Analytics that respect the philosophy: measure "conversations started", not screen time. Opt-in only.

### Nice to have
17. Custom illustrations and icon set; Lottie animations for level-up and encounter discovery.
18. Vector map tiles with a game-styled dark theme.
19. "Friends' challenges" (cooperative leaderboard among friends only).
20. Event hotspots with start/end times surfaced on Home.
21. iOS build verification.

---

## 5. Tests to run (summary)

Full details and steps are in [`TESTING.md`](TESTING.md).

- **Build checks:** backend typecheck/build; `flutter analyze`; debug APK.
- **Automated:** backend unit (no DB), backend integration (PostGIS), Flutter unit (progression + Drift repository).
- **Functional (33 cases, F1–F33):** onboarding, Malayalam, browsing, start/save/skip/complete, XP & level-up, achievements, comfort journey, companion, offline play, offline sync, guest upgrade, second device, discoverability, encounters (accept/decline/ignore), friends, block, report, group adventures (live + offline), public adventures, hotspots, stories, packs, avatar, privacy, delete account, admin.
- **Edge cases (15, E1–E15):** network loss mid-sync, simultaneous encounter requests, disabling discoverability mid-flow, duplicate events, reinstall, denied location, no nearby players, guest upgrade, token expiry, server down, clock skew, removed missions, rate limits, blocked authors.
- **Privacy verification:** confirm no coordinates on the wire, no ids in nearby responses, no background location, consent always required.

---

## 6. Session log

Chronological record of this build session (times are approximate, IST). No commands were executed against the code; "check" means a read-through review.

```
[17:16] Received instruction: build all phases at once, no testing, deliver docs + build log.
[17:16] Read spec readme.md in full (23 sections, ~25 KB).
[17:17] Phase 0  Content
        - Wrote 110 missions (5 × 22) with difficulty/duration/XP/comfort level/experience/tags/prompts/safety.
        - Balance: easy 47, medium 47, challenging 16. Asserted 110 unique ids.
        - Wrote 33 prompts / 11 categories, openers, rescue lines, achievements, adventure templates, encounter challenges.
        - Wrote to content/ and mirrored to app/assets/content/.
[17:20] Phase 1  Backend foundation
        - package.json, tsconfig, .env.example, Dockerfile, docker-compose (PostGIS 16-3.4, Redis 7).
        - 001_init.sql (27 tables), migrate runner, seed (categories, missions, 4 packs, prompts, achievements, optional admin).
        - lib: config, pool (DATE as string), errors, tokens (rotation + reuse detection), cells, progression,
          moderation, rateLimit (optional Redis), presence (transient aliases), social helpers, cosmetics.
[17:27] Phase 2  Backend API
        - Routers: auth, users, missions, sync, collection, discovery, encounters, social, hotspots,
          adventures, stories, admin. Socket.IO realtime with JWT handshake and adventure rooms.
        - lib/sync.ts: idempotent, ordered, advisory-locked event processing.
        - scripts/import-hotspots.ts (OSM Overpass).
        - Tests written: unit.test.ts, api.test.ts.
[17:35] Phase 3  App foundation
        - pubspec, main, app (theme modes, ml locale), config, theme, l10n (EN/ML), geo cells, cosmetics,
          models, progression (mirrors backend), Drift schema (5 tables), content & progress repositories,
          API client (timeouts, typed errors, auto refresh), token store (secure storage), SocialApi,
          RealtimeService, settings/auth/sync controllers, providers.
[17:43] Phase 4  App screens, part 1
        - Router (StatefulShellRoute, 5 tabs), shell (custom nav bar, offline banner, realtime event handling),
          onboarding, home, quests (4 tabs), mission detail, conversation companion + rescue, shared widgets.
[17:50] Phase 5  App screens, part 2
        - Explore (location gate, map, discoverability, nearby, hotspots, public adventures), encounter sheet,
          adventures list/detail (live + offline contributions), collection, stories wall.
[17:53] Review fixes
        - adventure detail: stopped using ref in dispose (cached RealtimeService); simplified user-id provider.
        - explore: typed strings param (S) instead of dynamic.
[17:57] Phase 6  Remaining screens + tests
        - Profile, auth, friends, privacy, avatar editor, mission packs.
        - Flutter tests written: progression_test.dart, repository_test.dart.
        - Android manifest snippet (coarse location only, no background location).
[17:59] Review fixes
        - presence.ts: '{}' -> '{}'::text[] in CASE expression (Postgres type error).
        - admin.ts: pack description default no longer fails its own refine.
        - shell_scaffold.dart: unique variable names across switch cases.
        - explore: removed const on RichAttributionWidget (constructor may not be const).
        - Drift: renamed column 'json' -> 'body' (avoid clashes with generated toJson/fromJson).
[18:00] Inventory: 101 files, ~16,000 lines.
[18:01] Phase 7  Docs: README, ARCHITECTURE, API, TESTING, BUILD_LOG. Packaged sidequest.zip.
```
