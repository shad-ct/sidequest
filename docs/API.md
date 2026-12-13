# API reference (v1)

Base URL: `http://localhost:4000/v1`. JSON in and out. Auth: `Authorization: Bearer <accessToken>`.

Errors: `{ "error": { "code": "snake_case", "message": "Human text", "details"?: {...} } }` with a matching HTTP status.

Legend: 🔓 public · 🔑 any account (guest or registered) · 👤 registered only · 🛡️ admin.

## Health
| | |
|---|---|
| `GET /health` (no `/v1`) | `{ ok: true }` if DB reachable |

## Auth
| Method | Path | | Body → Response |
|---|---|---|---|
| POST | `/auth/guest` | 🔓 | `{language?}` → `{user, accessToken, refreshToken}` |
| POST | `/auth/register` | 🔓 | `{email, password(8+), username}` → session |
| POST | `/auth/upgrade` | 🔑 guest | `{email, password, username}` → session (same user id, progress kept) |
| POST | `/auth/login` | 🔓 | `{email, password}` → session |
| POST | `/auth/refresh` | 🔓 | `{refreshToken}` → new session (rotation; reuse revokes all tokens) |
| POST | `/auth/logout` | 🔓 | `{refreshToken}` → 204 |

`user = { id, email, isGuest, role, username }`. Access tokens last 15 min by default; refresh tokens 30 days.

## Users
| Method | Path | | Notes |
|---|---|---|---|
| GET | `/users/me` | 🔑 | profile + avatar + preferences |
| PATCH | `/users/me` | 🔑 | `{username?, interests?[≤10], languages?}` |
| PATCH | `/users/me/avatar` | 🔑 | `{style?, outfit?, accessory?, background?}`; 403 `cosmetic_locked` if level too low |
| PATCH | `/users/me/preferences` | 🔑 | `{discoverable?, shareInterests?, language?, notificationsMuted?}`; turning discoverable off deletes presence + cancels pending encounters |
| DELETE | `/users/me` | 🔑 | erase account |

## Missions
| Method | Path | | Notes |
|---|---|---|---|
| GET | `/missions/packs` | 🔓 | `{packs:[{id,name,description,version,missionCount}]}` |
| GET | `/missions/packs/:id` | 🔓 | same shape as `content/missions.json` (+version) |
| GET | `/missions/daily?date=YYYY-MM-DD` | 🔑 | deterministic per user/day, adapted to comfort stage |
| GET | `/missions/prompts` | 🔓 | conversation prompts |
| POST | `/missions/:id/complete` | 🔑 | `{eventId, completedAt, localDate}` → `{result, newAchievements}` |

## Sync
| Method | Path | | Notes |
|---|---|---|---|
| POST | `/sync/events` | 🔑 | `{todayKey?, events:[{eventId(uuid), type, payload}] ≤200}` |
| GET | `/sync/completions?since=ISO` | 🔑 | `{serverTime, completions:[...], journal:[...]}` |

Event types:
- `mission_completed` payload `{missionId, completedAt (ISO with Z/offset), localDate}`
- `journal_entry` payload `{body, missionId?, createdAt}`

Response: `{results:[{eventId, status: accepted|duplicate|rejected, reason?, xpAwarded?}], newAchievements:[ids], progress:{...}}`. Rejection reasons: `in_future`, `too_old`, `date_mismatch`, `unknown_mission`, `event_id_conflict`.

## Collection
`GET /collection/progress?today=` 🔑 → `{xp, level, levelStartXp, nextLevelXp, completions, experiences, adventureDays, streak, comfortStage, achievements:[{id, unlockedAt}]}`
`GET /collection/achievements` · `GET /collection/experiences` · `GET /collection/journal` 🔑

## Discovery 👤
| Method | Path | Notes |
|---|---|---|
| PUT | `/discovery/discoverable` | `{enabled}` |
| PUT | `/discovery/presence` | `{cell:"993:7626"}` heartbeat; 409 `not_discoverable`; rate limit 12/min → `{presenceId, alias, cell}` |
| DELETE | `/discovery/presence` | go invisible now |
| GET | `/discovery/nearby` | `{visible, alias, participants:[{presenceId, alias, avatar, sharedInterests}]}` (no ids, no locations) |

## Encounters 👤
| Method | Path | Notes |
|---|---|---|
| POST | `/encounters` | `{presenceId}` → 201 created / 200 pending or matched (if they already asked you). Max 10/hour |
| GET | `/encounters` | pending + accepted in last 24h |
| POST | `/encounters/:id/respond` | `{action: accept|decline|ignore}` (recipient only) |
| POST | `/encounters/:id/cancel` | requester only |

Encounter object: `{id, status, direction: incoming|outgoing, otherAlias, avatar, sharedInterests, challenge:{en,ml}, createdAt, expiresAt}`.

## Social 👤
| Method | Path | Notes |
|---|---|---|
| POST | `/social/friends/requests` | `{encounterId}` (accepted encounter) or `{adventureId, userId}` (co-participants) |
| GET | `/social/friends/requests` | `{incoming, outgoing}` |
| POST | `/social/friends/requests/:id/respond` | `{action: accept|reject}` |
| GET | `/social/friends` | `{friends:[{userId, username, avatar, muted, since}]}` |
| DELETE | `/social/friends/:userId` | remove |
| POST | `/social/friends/:userId/mute` | `{muted}` |
| POST | `/social/blocks` | `{userId}` or `{encounterId}`; removes friendship + pending encounters |
| GET / DELETE | `/social/blocks`, `/social/blocks/:userId` | list / unblock |
| POST | `/social/reports` | `{targetType: user|story|adventure, targetId? or encounterId?, reason, details?}`; stories auto-hide after 3 reports |

## Hotspots 🔑
`GET /hotspots?cell=&radius=3000` → `{hotspots:[{id,name,description,category,lat,lng,popularity,recentVisitors,challenges,activityInfo,startsAt,endsAt}]}` (public places only)
`POST /hotspots/:id/checkin` `{cell}` → must be in the hotspot's neighbourhood.

## Adventures 🔑 (public listing/joining 👤)
| Method | Path | Notes |
|---|---|---|
| GET | `/adventures/templates` | templates |
| POST | `/adventures` | `{templateId, visibility: private|public, cell? (required for public), durationHours?}` |
| GET | `/adventures` | mine |
| GET | `/adventures/public?cell=` | public, active, nearby |
| GET | `/adventures/:id` | detail with tasks/progress/participants/summary |
| POST | `/adventures/join` | `{code}` |
| POST | `/adventures/:id/join` | public only |
| POST | `/adventures/:id/leave` | |
| POST | `/adventures/:id/progress` | `{eventId, taskIdx, note?}` idempotent; completes adventure when all tasks done |
| POST | `/adventures/:id/invite` | `{userIds}` friends only, respects mute |

## Stories 🔑 (posting 👤)
`GET /stories?before=ISO` · `POST /stories {body}` (10–1000 chars, 3/day, no contacts/links/handles → 422) · `POST /stories/:id/reactions {reaction: heart|spark|smile|hug}` (toggle) · `DELETE /stories/:id` (own)

## Admin 🛡️
Missions: `GET/POST /admin/missions`, `PUT/DELETE /admin/missions/:id` (delete = deactivate)
Categories: `GET /admin/categories`, `PUT /admin/categories/:id`
Packs: `PUT /admin/packs/:id {name, description, missionIds, isActive}` (bumps version)
Hotspots: `GET/POST /admin/hotspots`, `PUT/DELETE /admin/hotspots/:id` (`{name, category, lat, lng, description?, activityInfo?, startsAt?, endsAt?, challengeMissionIds?}`)
Moderation: `GET /admin/reports?status=open`, `POST /admin/reports/:id/resolve {status, suspendUser?, hideStory?}`, `GET /admin/stories?status=pending_review`, `POST /admin/stories/:id/status`, `POST /admin/users/:id/status {active|suspended}`

## Socket.IO
Connect to the API origin with `auth: { token: <accessToken> }`.

Server → client: `discovery:nearby`, `encounter:request {encounter}`, `encounter:update {id, status, encounter?}`, `friend:request {requestId, from}`, `friend:update`, `adventure:progress {adventureId, adventure}`, `adventure:participant {adventureId, participants}`, `adventure:invite {adventureId, title, joinCode, from}`.

Client → server: `adventure:subscribe {adventureId}` (participants only, ack `{ok}`), `adventure:unsubscribe`.

## Rate limits (defaults)
Global 300/min per user/IP · auth 30/15 min · presence 12/min · encounters 10/hour · friend requests 30/day · reports 20/hour · stories 3/day.
