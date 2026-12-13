Here is what to put into each field on the GitHub **New release** page:

---

### 1. Tag (`Choose a tag` → `Create new tag on publish`)
```text
v0.1.0-alpha
```
*(Or `v0.1.0` if you prefer a plain tag; `v0.1.0-alpha` follows GitHub's pre-release suggestion since this is the first preview build.)*

- **Target:** `main`
- **Previous tag:** Leave empty (this is the first release)

---

### 2. Release title
```text
SIDEQUEST v0.1.0-alpha — Initial Android Preview
```

---

### 3. Release description (`Describe this release`)
Copy and paste this block:

````markdown
## SIDEQUEST v0.1.0-alpha

> **Collect experiences. Not followers.**

SIDEQUEST is an offline-first, privacy-focused real-world social RPG built with Flutter (Riverpod, GoRouter, Drift/SQLite) and a Node.js + TypeScript + PostgreSQL/PostGIS backend.

### Highlights
- **Offline-first gameplay:** 110 missions across 5 categories (Conversation, Observation, Kindness, Curiosity, Social Courage), XP & leveling, 9 achievements, 6-stage Social Comfort Journey, and personal experience journal.
- **Conversation Companion & Rescue:** 33 conversation prompts across 11 categories, opening lines, and 11 rescue lines — fully offline.
- **Bilingual (English & Malayalam):** UI strings, mission titles, prompt questions, openers, rescue lines, and achievements.
- **Consent- & privacy-first social layer (with backend):** Coarse-cell (`~1.1 km` / `~3 km`) opt-in discovery, mutual-consent encounters, friends, private/public group adventures, social hotspots, and an anonymous Stories Wall.

### Install on Android
1. Download **`app-release.apk`** from **Assets** below (Android 6.0+ / `minSdk 23`).
2. Open the APK on your phone and allow **Install unknown apps** if prompted.
3. All solo features (missions, conversation companion, journal, XP, achievements) work immediately offline without a backend.

### Build & Preview Notes
- **App version:** `0.1.0+1`
- **Signing:** Signed with the debug keystore for sideload preview testing.
- **Backend URL:** Defaults to `http://10.0.2.2:4000` (local dev). To connect to a hosted backend, build with `--dart-define=API_BASE_URL=https://your-api.example.com`.
- **Checks passed before build:** `flutter analyze` (0 errors, 0 warnings) and `flutter test` (10/10 unit & repository tests passed). Backend tests and multi-device online flows are still unverified (see `TESTING.md`).

### Verification
- **SHA-256 (`app-release.apk`):** `a68afddbddd615a4aaa4d6c84306c034a766e42b44f44b01026e847986228673`
````

---

### 4. Attach binaries
Drag and drop or select:
- [app-release.apk](file:///home/mrrobot/Downloads/sidequest/app/build/app/outputs/flutter-apk/app-release.apk) (65.6 MB)

---

### 5. Release label & checkboxes
- **Release label:** Select **Pre-release** (*Label release as non-production ready*)
- **Set as the latest release:** Leave checked (or uncheck if you want to wait until `v1.0.0` before marking a release as "Latest").