# SIDEQUEST

> **Collect experiences. Not followers.**

SIDEQUEST is a real-world social RPG. It gives people a reason to step outside, explore their neighbourhood, get curious and talk to someone new, at their own pace and with full control over their privacy.

You can play it **solo and offline** (missions, conversation prompts, journal, XP), **with friends** (group adventures by join code) or **with opted-in strangers nearby** (coarse-area discovery and consent-first encounters).

| | |
|---|---|
| App | Flutter (Android-first, iOS-ready), Riverpod, GoRouter, Drift (SQLite), Geolocator, flutter_map (OpenStreetMap) |
| Backend | Node.js 20, TypeScript, Express, PostgreSQL 16 + PostGIS, Socket.IO, Redis (optional), JWT |
| Content | 110 missions (5 categories × 22), 33 conversation prompts + openers + rescue lines, 9 achievements, 4 group adventure templates. English + Malayalam |

> ⚠️ **Status:** the full codebase is written but has **never been compiled or run**. Read [`BUILD_LOG.md`](BUILD_LOG.md) before you start, and follow [`TESTING.md`](TESTING.md) to verify it.

---

## Repository layout

```
sidequest/
├── README.md               ← you are here
├── BUILD_LOG.md            ← what was built, decisions, known gaps, TODOs, build log
├── TESTING.md              ← how to test everything (automated + manual + edge cases)
├── docker-compose.yml      ← PostGIS + Redis + API for local development
├── content/                ← single source of truth for missions/prompts/achievements (JSON)
├── docs/
│   ├── ARCHITECTURE.md     ← system design, offline sync, privacy model
│   └── API.md              ← REST + Socket.IO reference
├── backend/
│   ├── migrations/         ← SQL migrations (001_init.sql)
│   ├── scripts/            ← import-hotspots.ts (OpenStreetMap Overpass import)
│   ├── src/
│   │   ├── app.ts, index.ts, config.ts, realtime.ts
│   │   ├── db/             ← pool, migrate, seed
│   │   ├── lib/            ← cells, progression, sync, presence, moderation, tokens, …
│   │   ├── middleware/     ← auth (requireAuth / requireRegistered / requireAdmin)
│   │   └── routes/         ← auth, users, missions, sync, collection, discovery,
│   │                         encounters, social, hotspots, adventures, stories, admin
│   └── test/               ← unit.test.ts, api.test.ts (vitest + supertest)
└── app/
    ├── pubspec.yaml
    ├── assets/content/     ← copy of /content bundled into the app (offline core pack)
    ├── android_setup/      ← AndroidManifest permission snippet
    ├── lib/
    │   ├── core/           ← theme, router, l10n, progression, geo cells, cosmetics
    │   ├── data/           ← Drift DB, repositories, API client, realtime
    │   ├── state/          ← Riverpod providers: settings, auth, sync
    │   ├── features/       ← home, explore, quests, conversation, encounters,
    │   │                     adventures, collection, stories, profile, auth, onboarding
    │   └── widgets/        ← shared UI (avatar, XP bar, mission card, celebration…)
    └── test/               ← progression_test.dart, repository_test.dart
```

---

## Quick start

### 1. Backend (Docker, easiest)

```bash
docker compose up --build              # PostGIS + Redis + API on :4000 (runs migrations)
docker compose exec api npx tsx src/db/seed.ts   # load missions, prompts, packs, achievements
curl http://localhost:4000/health      # -> {"ok":true}
```

### 1b. Backend (without Docker for the API)

```bash
docker compose up -d db redis          # or your own PostgreSQL 16 + PostGIS 3
cd backend
cp .env.example .env                   # set JWT_SECRET to a long random string
npm install
npm run migrate
npm run seed                           # set SEED_ADMIN_EMAIL/PASSWORD in .env for an admin account
npm run dev                            # http://localhost:4000
```

Optional: import real public places (parks, libraries, museums…) from OpenStreetMap for your area:

```bash
HOTSPOT_BBOX=9.90,76.20,10.10,76.40 npm run import:hotspots   # south,west,north,east
```

### 2. Flutter app

Requires Flutter 3.27+ (Dart 3.6+).

```bash
cd app
flutter create . --platforms=android,ios --project-name sidequest   # generates android/ and ios/ (keeps lib/)
flutter pub get
dart run build_runner build --delete-conflicting-outputs           # REQUIRED: generates Drift code (database.g.dart)
```

Then add permissions:

- **Android:** copy the lines from `app/android_setup/AndroidManifest_additions.xml` into `android/app/src/main/AndroidManifest.xml`. For local HTTP development add `android:usesCleartextTraffic="true"` to `<application>`. Set `minSdkVersion` to at least 21 (23 recommended) in `android/app/build.gradle`.
- **iOS:** add `NSLocationWhenInUseUsageDescription` to `ios/Runner/Info.plist` ("SideQuest uses your approximate area only while you explore.").

Run:

```bash
# Android emulator (10.0.2.2 = your computer)
flutter run
# Physical device on the same Wi-Fi
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:4000
```

The app is fully usable **without the backend**: onboarding, missions, conversation companion, journal, XP, achievements and the comfort journey all work offline. Online features show friendly offline states.

### 3. Android release build

```bash
cd app
flutter build apk --release --dart-define=API_BASE_URL=https://api.your-domain.com
# or an App Bundle for Play Store:
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.your-domain.com
```

Configure signing first (`android/key.properties` + `signingConfigs` in `android/app/build.gradle`). See https://docs.flutter.dev/deployment/android. Use HTTPS in production and remove `usesCleartextTraffic`.

---

## Feature map (spec → code)

| Spec section | Where |
|---|---|
| Home dashboard, daily adventure, quick actions | `app/lib/features/home/` · `core/progression.dart#dailyMissions` |
| Offline mode, 5 mission categories, mission packs | `content/missions.json`, `data/content_repository.dart`, `features/profile/packs_screen.dart`, `backend/src/routes/missions.ts` |
| Mission interface (start/save/skip/complete, safety) | `features/quests/mission_detail_screen.dart` |
| Conversation Companion + Rescue (offline, EN/ML) | `features/conversation/companion_screen.dart`, `content/prompts.json` |
| Map, opt-in discovery, coarse cells, invisibility | `features/explore/explore_screen.dart`, `core/geo_cells.dart`, `backend/src/routes/discovery.ts`, `lib/presence.ts` |
| Encounters (accept/decline/ignore/block/report) | `features/encounters/encounter_sheet.dart`, `backend/src/routes/encounters.ts` |
| Friends (request/accept/reject/remove/block/mute) | `features/profile/friends_screen.dart`, `backend/src/routes/social.ts` |
| Social hotspots (public places, honest popularity) | `backend/src/routes/hotspots.ts`, `scripts/import-hotspots.ts` |
| Multiplayer adventures (Socket.IO, async/offline) | `features/adventures/`, `backend/src/routes/adventures.ts`, `realtime.ts` |
| XP, levels, avatar cosmetics, achievements, experiences | `core/progression.dart`, `core/cosmetics.dart`, `backend/src/lib/progression.ts` |
| Anonymous Stories Wall + moderation | `features/stories/`, `backend/src/routes/stories.ts`, `lib/moderation.ts` |
| Social Comfort Journey (6 stages) | `core/progression.dart#comfortStageFor`, Quests → "Comfort journey" tab |
| Guest mode, registration, guest migration | `state/auth.dart`, `backend/src/routes/auth.ts` (`/auth/guest`, `/auth/upgrade`) |
| Safety, privacy, moderation | `features/profile/privacy_screen.dart`, `docs/ARCHITECTURE.md#privacy-model` |
| Offline synchronisation | `state/sync.dart`, `data/progress_repository.dart`, `backend/src/lib/sync.ts` |
| Admin & content management | `backend/src/routes/admin.ts` (protected admin API) |

---

## Configuration

| Variable | Where | Purpose |
|---|---|---|
| `DATABASE_URL` | backend | PostgreSQL + PostGIS connection |
| `JWT_SECRET` | backend | ≥32 chars in production |
| `REDIS_URL` | backend | Optional: distributed rate limiting. Empty = in-memory |
| `CORS_ORIGINS` | backend | Comma list or `*` |
| `PRESENCE_TTL_SEC` | backend | Discovery heartbeat lifetime (default 300s) |
| `SEED_ADMIN_EMAIL` / `SEED_ADMIN_PASSWORD` | backend | Creates an admin on `npm run seed` |
| `HOTSPOT_BBOX`, `OVERPASS_URL` | backend | OSM hotspot import |
| `API_BASE_URL` | app (`--dart-define`) | Backend URL |
| `TILE_URL` | app (`--dart-define`) | OSM-compatible tile server. Respect its usage policy; for production use your own or a provider |

No paid APIs are required. No secrets are hard-coded.

## Docs

- [Architecture & privacy model](docs/ARCHITECTURE.md)
- [API reference](docs/API.md)
- [Testing guide](TESTING.md)
- [Build log, decisions and TODOs](BUILD_LOG.md)
