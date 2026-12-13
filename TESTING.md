# Testing SIDEQUEST

Nothing in this repository has been run yet. Work through this guide top to bottom: **build → automated tests → manual functional tests → edge cases → safety/privacy checks**. Record results in the checklist at the end (or copy it into an issue).

---

## 0. Prerequisites

| Tool | Version |
|---|---|
| Docker + Docker Compose | recent |
| Node.js | 20+ |
| Flutter | 3.27+ (Dart 3.6+) |
| Android Studio + emulator (API 30+) | and ideally **two** devices/emulators for multiplayer tests |

---

## 1. Build checks (do these first: they will catch most problems)

### Backend
```bash
cd backend
npm install
npm run typecheck        # tsc --noEmit: fix any type errors first
npm run build
```

### App
```bash
cd app
flutter create . --platforms=android,ios --project-name sidequest
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # generates lib/data/local/database.g.dart
flutter analyze          # fix errors; warnings/infos are fine at first
flutter build apk --debug
```

If `flutter pub get` complains about versions, run `flutter pub upgrade --major-versions` and re-check `BUILD_LOG.md → Known risks` for APIs that may have moved.

---

## 2. Automated tests

### 2.1 Backend unit tests (no database needed)
```bash
cd backend
npm test -- test/unit.test.ts
```
Covers: level formula, streak, comfort stage, achievements, geo cells, story moderation.

### 2.2 Backend integration tests (needs PostGIS)
Use a **throwaway** database. The suite migrates and seeds it.
```bash
docker compose up -d db
docker compose exec db psql -U sidequest -c "CREATE DATABASE sidequest_test"
docker compose exec db psql -U sidequest -d sidequest_test -c "CREATE EXTENSION postgis"
cd backend
DATABASE_URL=postgres://sidequest:sidequest@localhost:5432/sidequest_test \
JWT_SECRET=test-secret-test-secret-test-secret-123 \
CONTENT_DIR=../content npm test
```
Covers: guest → sync → duplicate replay → upgrade keeps XP; XP once per mission per day; discovery opt-in; nearby response contains no user ids; mutual encounter → friend request → friends; disabling discoverability hides you; group adventure completion → Community Spirit.

### 2.3 Flutter unit tests
```bash
cd app
flutter test
```
Covers: progression parity with backend, streak, comfort stage, computeProgress, geo-cell parity, Drift repository (offline completion → outbox, 0 XP on repeat, markSent/markRejected never lose completions, idempotent applyServer).

> `repository_test.dart` uses `drift/native.dart` (in-memory SQLite). On some desktop hosts you may need `sqlite3` installed (`apt install libsqlite3-dev` / it ships with macOS).

### 2.4 Tests worth adding next
- Widget tests: onboarding → home; mission detail start/complete flow; companion category/difficulty filters; offline banner visibility.
- Backend: admin routes (non-admin gets 403), stories moderation (422 cases, auto-hide at 3 reports), hotspot check-in too far (409), refresh-token rotation & reuse detection, rate limits (429).
- Integration test (`integration_test/`) on a real device: full guest → register → sync path.

---

## 3. API smoke test with curl

```bash
API=http://localhost:4000/v1
# guest session
GUEST=$(curl -s -XPOST $API/auth/guest -H 'content-type: application/json' -d '{}')
TOKEN=$(echo $GUEST | node -pe 'JSON.parse(require("fs").readFileSync(0)).accessToken')
# packs (public)
curl -s $API/missions/packs | head -c 400; echo
# complete a mission via sync (run twice: second time should say "duplicate")
EV=$(node -e 'console.log(crypto.randomUUID())')
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ); TODAY=$(date +%F)
curl -s -XPOST $API/sync/events -H "authorization: Bearer $TOKEN" -H 'content-type: application/json' \
  -d "{\"events\":[{\"eventId\":\"$EV\",\"type\":\"mission_completed\",\"payload\":{\"missionId\":\"s01\",\"completedAt\":\"$NOW\",\"localDate\":\"$TODAY\"}}]}"
curl -s $API/collection/progress -H "authorization: Bearer $TOKEN"
```

---

## 4. Manual functional tests (spec §21)

Run the app on an emulator with the backend running unless the test says "offline".
**Simulate offline:** emulator → turn on Airplane mode, or stop the API container (`docker compose stop api`). Both should be tested: airplane mode exercises connectivity detection; stopping the API exercises "online but server unreachable".

| # | Test | Steps | Expected |
|---|---|---|---|
| F1 | Guest onboarding | Fresh install → swipe 4 pages → pick name/language/avatar → "Start as guest" | Home shows avatar, name, Level 1, 0 XP, 4 daily missions. No account prompt |
| F2 | Malayalam | Onboarding: choose മലയാളം (or Profile → Language) | Nav labels, mission titles, prompts and safety reminder in Malayalam; untranslated descriptions fall back to English |
| F3 | Mission browsing | Quests → All missions → filter each category + difficulty | Lists update; 110 missions total across 5 categories |
| F4 | Mission start | Open a conversation mission → Start | Safety dialog with "Respect boundaries…" + mission-specific warning if any → "In progress" badge |
| F5 | Save / skip | Save a mission; skip a daily mission | Saved appears under "Saved & started"; skipped daily mission is replaced by another of the same category; snackbar "No penalty" |
| F6 | Mission completion | Mark completed → add note → Collect | Celebration with +XP, experience label; XP bar animates; journal gets the note |
| F7 | XP progression | Complete 5 easy missions (5 × 20 XP) | Level 2 at 100 XP with level-up celebration |
| F8 | Same mission twice in a day | Complete the same mission again | Celebration says XP already earned today; XP unchanged; still logged |
| F9 | Achievement unlocking | Complete first conversation mission | "First Contact" unlocked in celebration and Collection → Achievements |
| F10 | Comfort journey | Complete s01 + s02 | Home comfort card moves to Stage 2; Quests → Comfort journey tab marks stage 1 done |
| F11 | Conversation companion | Home → Conversation starter; switch categories, difficulty, language; "Another question"; "Conversation rescue" | Prompt changes; follow-ups shown; rescue sheet shows 5 sections |
| F12 | Offline operation | Airplane mode → do F3-F6 and F11 | Everything works; offline banner visible; Profile → Sync says "Offline · N change(s) saved" |
| F13 | Offline sync | Reconnect | Within seconds (or tap Sync now) pending count goes to 0; journal entries lose "not synced yet" |
| F14 | Registration (guest upgrade) | Profile → Register with email/username | Banner "Your guest progress comes with you"; after register XP/achievements unchanged; Profile shows account |
| F15 | Login on second device | Install on device B → Sign in with same account | Completions, journal and XP from device A appear after sync |
| F16 | User discoverability | Device A (registered) → Explore → allow location → toggle Discoverable | Subtitle shows alias + "~3 km"; map shows a ~3 km square around the approximate area, not a pin on the exact spot |
| F17 | Nearby + encounter request | Device B (another registered account, same area) also discoverable → both refresh | Each sees the other in "Nearby adventurers" with alias/avatar; A taps "Say hi" | B gets a bottom sheet with Accept/Decline/Ignore |
| F18 | Encounter acceptance | B taps Accept | Both see "You both said yes!" with the same challenge; "Add friend" available |
| F19 | Encounter rejection | Repeat, B taps Decline | A gets "They said not this time…" snackbar; no details revealed |
| F20 | Ignore | Repeat, B taps Ignore | A gets nothing; A's request expires after 10 min |
| F21 | Friend requests | After F18, A → Add friend; B → Profile → Friends → accept | Both list each other; mute/remove/block from menu work |
| F22 | Blocking | From an encounter or friend menu → Block | They disappear from nearby, friends, and cannot request encounters again |
| F23 | Reporting | Report from encounter / friend / story | Confirmation snackbar; admin sees it in `GET /admin/reports` |
| F24 | Group adventure (private) | A → Adventures → Story Collectors → Private → share code; B → Code → join | Both see 2 participants; each taps "I did this" → progress updates live on the other device (Socket.IO) → adventure completes → Community Spirit appears after sync |
| F25 | Group adventure offline contribution | B in airplane mode → "I did this" | "Saved on your phone…"; reconnect → progress appears for A |
| F26 | Public adventure | A creates Public nearby; B (discoverable not needed) → Explore → Public adventures → Join | B joins |
| F27 | Hotspots | Import hotspots for your area (README) or add one via admin API → Explore | Markers at real public places; sheet shows popularity "New spot"; Check in works when nearby, 409 "Get a little closer" when far |
| F28 | Stories wall | Collection → Stories wall → Share a story with a phone number | Rejected with friendly message; a normal story posts; reactions toggle; report works |
| F29 | Mission packs | Profile → Mission packs → download "Story hunter" → airplane mode → browse | Pack missions still available offline |
| F30 | Avatar | Profile → Customise avatar | Level-locked items show 🔒; saving updates everywhere |
| F31 | Privacy controls | Profile → Privacy & safety → toggle each | Discoverable off → you vanish from other device's nearby list on its next refresh |
| F32 | Delete account | Profile → Delete my account | Logged out; account gone server-side; local progress still on device |
| F33 | Admin | With an admin token: create/edit/deactivate a mission, create a pack, add a hotspot, resolve a report, hide a story | All succeed; non-admin gets 403 |

---

## 5. Edge cases (spec §21)

| # | Case | How to test | Expected |
|---|---|---|---|
| E1 | Internet disappears during sync | Complete 10 missions offline → reconnect → kill Wi-Fi a second after tapping Sync now | No crash; outbox keeps unsent events; next sync finishes; server has each completion **once** (check `SELECT count(*) FROM mission_completions WHERE user_id=…`) |
| E2 | User declines an encounter | F19 | Clean UI on both sides; request status `declined` |
| E3 | Two players send simultaneous requests | A and B tap "Say hi" on each other at the same time | One encounter, status `accepted` (mutual consent); no duplicate pending rows (unique index) |
| E4 | User disables discoverability | During F17, B turns off discoverability | B's presence row deleted; pending encounters with B become `cancelled`; A's next refresh shows nobody |
| E5 | Duplicate mission completion events | Replay the same `/sync/events` body twice (curl §3) | Second response `duplicate`; XP unchanged |
| E6 | Reinstall | Register, complete missions, uninstall, reinstall, sign in | History restored from `/sync/completions`; no duplicates |
| E7 | Location permission denied | Explore → deny; then "Don't ask again" | Friendly gate screen; "Open app settings" button; rest of app unaffected |
| E8 | No nearby players | Single device, discoverable on | "Quiet around here" empty state; no fake players |
| E9 | Guest upgraded to registered | F14 | Same user id server-side (`users.is_guest` flips to false); progress kept |
| E10 | Token expiry | Set `ACCESS_TOKEN_TTL_SEC=30`, use the app for 2 minutes | Requests keep working (silent refresh); socket reconnects |
| E11 | Server unreachable but online | `docker compose stop api` | App behaves as offline; no error spam |
| E12 | Clock skew | Set device date 3 days ahead, complete a mission, sync | Server rejects `date_mismatch`/`in_future`; local completion kept (parked) |
| E13 | Mission removed server-side | Deactivate a mission in admin, complete it from a downloaded pack | Sync still accepts (mission exists, just inactive); a truly unknown mission id is parked locally |
| E14 | Rate limits | Send 11 encounter requests in an hour | 11th gets 429 with friendly message |
| E15 | Blocked user in stories | A blocks B | A no longer sees B's stories |

---

## 6. Safety & privacy verification

- [ ] Inspect network traffic (Android Studio Network Inspector or a proxy such as mitmproxy): **no request body ever contains latitude/longitude**. Only `cell` values like `"993:7626"`.
- [ ] `presence` table contains no coordinates; rows disappear ≤5 min after leaving Explore or immediately when going invisible.
- [ ] `GET /discovery/nearby` response contains no user ids, emails or cells.
- [ ] App never requests background location (check Android Settings → App → Permissions shows "Allowed only while using the app").
- [ ] Encounters never start without the recipient's explicit Accept.
- [ ] No phone/email/social handle appears anywhere in other users' views.
- [ ] Safety reminder shown before every real-world social mission.
- [ ] Hotspot popularity reads "New spot" when there are no check-ins (no fabricated numbers).

## 7. UX, accessibility & content checks

- [ ] Dark and light themes look right on every screen; empty, loading and error states present.
- [ ] Large font size (Android accessibility → font size max): no clipped text on Home, Mission detail, Explore panel.
- [ ] TalkBack reads buttons meaningfully.
- [ ] Haptics on completion, encounter, nav taps.
- [ ] **Malayalam review by a native speaker**: all titles, prompts, rescue lines, achievement names, UI strings. (Machine-quality risk; see BUILD_LOG.)
- [ ] Mission tone review: nothing coercive, unsafe, or intrusive.

## 8. Results checklist

Copy and fill in:

```
Build:        backend typecheck [ ]  backend build [ ]  flutter analyze [ ]  apk debug [ ]
Automated:    backend unit [ ]  backend integration [ ]  flutter test [ ]
Functional:   F1[ ] F2[ ] F3[ ] F4[ ] F5[ ] F6[ ] F7[ ] F8[ ] F9[ ] F10[ ] F11[ ] F12[ ] F13[ ] F14[ ] F15[ ] F16[ ]
              F17[ ] F18[ ] F19[ ] F20[ ] F21[ ] F22[ ] F23[ ] F24[ ] F25[ ] F26[ ] F27[ ] F28[ ] F29[ ] F30[ ] F31[ ] F32[ ] F33[ ]
Edge cases:   E1[ ] E2[ ] E3[ ] E4[ ] E5[ ] E6[ ] E7[ ] E8[ ] E9[ ] E10[ ] E11[ ] E12[ ] E13[ ] E14[ ] E15[ ]
Privacy:      network [ ] presence [ ] nearby [ ] bg-location [ ] consent [ ] contacts [ ] reminder [ ] popularity [ ]
Notes:
```
