-- SIDEQUEST initial schema
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------- Users & profiles ----------
CREATE TABLE users (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email         text,
  password_hash text,
  is_guest      boolean NOT NULL DEFAULT true,
  role          text NOT NULL DEFAULT 'user' CHECK (role IN ('user','admin')),
  status        text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended')),
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  CHECK (is_guest OR (email IS NOT NULL AND password_hash IS NOT NULL))
);
CREATE UNIQUE INDEX users_email_lower_uq ON users (lower(email)) WHERE email IS NOT NULL;

CREATE TABLE profiles (
  user_id    uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  username   text NOT NULL,
  interests  text[] NOT NULL DEFAULT '{}',
  languages  text[] NOT NULL DEFAULT '{en}',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX profiles_username_lower_uq ON profiles (lower(username));

CREATE TABLE avatars (
  user_id    uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  style      text NOT NULL DEFAULT 'explorer',
  outfit     text NOT NULL DEFAULT 'basic',
  accessory  text NOT NULL DEFAULT 'none',
  background text NOT NULL DEFAULT 'dusk',
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE user_preferences (
  user_id             uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  discoverable        boolean NOT NULL DEFAULT false,
  share_interests     boolean NOT NULL DEFAULT false,
  language            text NOT NULL DEFAULT 'en',
  notifications_muted boolean NOT NULL DEFAULT false,
  updated_at          timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE refresh_tokens (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX refresh_tokens_user_idx ON refresh_tokens (user_id);

-- ---------- Missions & content ----------
CREATE TABLE mission_categories (
  id         text PRIMARY KEY,
  name       jsonb NOT NULL,
  icon       text,
  sort_order int NOT NULL DEFAULT 0
);

CREATE TABLE missions (
  id            text PRIMARY KEY,
  category_id   text NOT NULL REFERENCES mission_categories(id),
  difficulty    smallint NOT NULL CHECK (difficulty BETWEEN 1 AND 3),
  est_minutes   int NOT NULL CHECK (est_minutes > 0),
  xp            int NOT NULL CHECK (xp >= 0),
  comfort_level smallint NOT NULL CHECK (comfort_level BETWEEN 1 AND 6),
  title         jsonb NOT NULL,
  description   jsonb NOT NULL,
  experience    jsonb NOT NULL,
  prompts       jsonb NOT NULL DEFAULT '[]',
  safety        jsonb,
  tags          text[] NOT NULL DEFAULT '{}',
  is_active     boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX missions_category_idx ON missions (category_id) WHERE is_active;

CREATE TABLE mission_packs (
  id          text PRIMARY KEY,
  name        jsonb NOT NULL,
  description jsonb NOT NULL DEFAULT '{}',
  version     int NOT NULL DEFAULT 1,
  is_active   boolean NOT NULL DEFAULT true,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE mission_pack_items (
  pack_id    text NOT NULL REFERENCES mission_packs(id) ON DELETE CASCADE,
  mission_id text NOT NULL REFERENCES missions(id) ON DELETE CASCADE,
  PRIMARY KEY (pack_id, mission_id)
);

CREATE TABLE conversation_prompts (
  id         text PRIMARY KEY,
  category   text NOT NULL,
  category_name jsonb NOT NULL,
  difficulty smallint NOT NULL CHECK (difficulty BETWEEN 1 AND 3),
  question   jsonb NOT NULL,
  follow_ups jsonb NOT NULL DEFAULT '[]',
  is_active  boolean NOT NULL DEFAULT true
);

-- ---------- Progress ----------
-- event_id is generated on the device; it makes offline sync idempotent.
CREATE TABLE mission_completions (
  event_id     uuid PRIMARY KEY,
  user_id      uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  mission_id   text NOT NULL REFERENCES missions(id),
  local_date   date NOT NULL,
  completed_at timestamptz NOT NULL,
  xp_awarded   int NOT NULL DEFAULT 0,
  received_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX mission_completions_user_idx ON mission_completions (user_id, completed_at DESC);
CREATE INDEX mission_completions_user_mission_day_idx ON mission_completions (user_id, mission_id, local_date);
CREATE INDEX mission_completions_received_idx ON mission_completions (user_id, received_at);

CREATE TABLE journal_entries (
  event_id    uuid PRIMARY KEY,
  user_id     uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  mission_id  text REFERENCES missions(id),
  body        text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 4000),
  created_at  timestamptz NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX journal_entries_user_idx ON journal_entries (user_id, created_at DESC);

-- Personal experiences: never identify other people.
CREATE TABLE user_experiences (
  user_id            uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  experience_key     text NOT NULL,
  label              jsonb NOT NULL,
  first_collected_at timestamptz NOT NULL,
  times              int NOT NULL DEFAULT 1,
  PRIMARY KEY (user_id, experience_key)
);

CREATE TABLE achievements (
  id          text PRIMARY KEY,
  title       jsonb NOT NULL,
  description jsonb NOT NULL,
  icon        text,
  sort_order  int NOT NULL DEFAULT 0
);

CREATE TABLE user_achievements (
  user_id        uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  achievement_id text NOT NULL REFERENCES achievements(id),
  unlocked_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, achievement_id)
);

-- ---------- Discovery (transient, no coordinates stored) ----------
-- Only a coarse grid cell (~1 km) is stored, with a short expiry.
CREATE UNLOGGED TABLE presence (
  presence_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  cell        text NOT NULL,
  alias       text NOT NULL,
  expires_at  timestamptz NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX presence_cell_idx ON presence (cell, expires_at);

CREATE TABLE encounter_requests (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user_id  uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  to_user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  from_alias    text NOT NULL,
  to_alias      text NOT NULL,
  challenge     jsonb NOT NULL,
  status        text NOT NULL DEFAULT 'pending'
                CHECK (status IN ('pending','accepted','declined','ignored','cancelled','expired')),
  created_at    timestamptz NOT NULL DEFAULT now(),
  responded_at  timestamptz,
  expires_at    timestamptz NOT NULL,
  CHECK (from_user_id <> to_user_id)
);
-- At most one pending request per pair, regardless of direction.
CREATE UNIQUE INDEX encounter_pending_pair_uq ON encounter_requests
  (LEAST(from_user_id, to_user_id), GREATEST(from_user_id, to_user_id)) WHERE status = 'pending';
CREATE INDEX encounter_to_idx ON encounter_requests (to_user_id, status);
CREATE INDEX encounter_from_idx ON encounter_requests (from_user_id, created_at DESC);

-- ---------- Social ----------
CREATE TABLE friendships (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  addressee_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status          text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','rejected')),
  requester_muted boolean NOT NULL DEFAULT false,
  addressee_muted boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now(),
  responded_at    timestamptz,
  CHECK (requester_id <> addressee_id)
);
CREATE UNIQUE INDEX friendships_pair_uq ON friendships
  (LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id)) WHERE status IN ('pending','accepted');
CREATE INDEX friendships_addressee_idx ON friendships (addressee_id, status);

CREATE TABLE blocks (
  blocker_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);
CREATE INDEX blocks_blocked_idx ON blocks (blocked_id);

CREATE TABLE reports (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id uuid REFERENCES users(id) ON DELETE SET NULL,
  target_type text NOT NULL CHECK (target_type IN ('user','story','adventure')),
  target_id   text NOT NULL,
  reason      text NOT NULL CHECK (reason IN ('harassment','inappropriate','spam','safety','impersonation','other')),
  details     text CHECK (char_length(details) <= 1000),
  status      text NOT NULL DEFAULT 'open' CHECK (status IN ('open','reviewed','actioned','dismissed')),
  reviewed_by uuid REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX reports_status_idx ON reports (status, created_at);

-- ---------- Hotspots (public places only) ----------
CREATE TABLE social_hotspots (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name        text NOT NULL,
  description text NOT NULL DEFAULT '',
  category    text NOT NULL CHECK (category IN ('park','library','museum','square','campus','community_centre','event','other')),
  location    geography(Point, 4326) NOT NULL,
  cell        text NOT NULL,
  source      text NOT NULL DEFAULT 'admin' CHECK (source IN ('admin','osm')),
  external_id text UNIQUE,
  activity_info text,
  starts_at   timestamptz,
  ends_at     timestamptz,
  is_active   boolean NOT NULL DEFAULT true,
  created_by  uuid REFERENCES users(id) ON DELETE SET NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX social_hotspots_location_gix ON social_hotspots USING GIST (location);
CREATE INDEX social_hotspots_cell_idx ON social_hotspots (cell) WHERE is_active;

CREATE TABLE hotspot_challenges (
  hotspot_id uuid NOT NULL REFERENCES social_hotspots(id) ON DELETE CASCADE,
  mission_id text NOT NULL REFERENCES missions(id) ON DELETE CASCADE,
  PRIMARY KEY (hotspot_id, mission_id)
);

-- Used only for honest, aggregate popularity. One row per user per day.
CREATE TABLE hotspot_visits (
  hotspot_id uuid NOT NULL REFERENCES social_hotspots(id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  visit_date date NOT NULL,
  PRIMARY KEY (hotspot_id, user_id, visit_date)
);
CREATE INDEX hotspot_visits_date_idx ON hotspot_visits (hotspot_id, visit_date);

-- ---------- Group adventures ----------
CREATE TABLE group_adventures (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  template_id      text NOT NULL,
  title            jsonb NOT NULL,
  description      jsonb NOT NULL,
  creator_id       uuid REFERENCES users(id) ON DELETE SET NULL,
  visibility       text NOT NULL DEFAULT 'private' CHECK (visibility IN ('public','private')),
  join_code        text NOT NULL UNIQUE,
  cell             text,
  status           text NOT NULL DEFAULT 'active' CHECK (status IN ('active','completed','cancelled')),
  max_participants int NOT NULL DEFAULT 8,
  created_at       timestamptz NOT NULL DEFAULT now(),
  completed_at     timestamptz,
  ends_at          timestamptz NOT NULL
);
CREATE INDEX group_adventures_public_idx ON group_adventures (cell, status) WHERE visibility = 'public';

CREATE TABLE adventure_tasks (
  adventure_id uuid NOT NULL REFERENCES group_adventures(id) ON DELETE CASCADE,
  idx          smallint NOT NULL,
  title        jsonb NOT NULL,
  scope        text NOT NULL CHECK (scope IN ('group','each')),
  target       int NOT NULL CHECK (target > 0),
  PRIMARY KEY (adventure_id, idx)
);

CREATE TABLE adventure_participants (
  adventure_id uuid NOT NULL REFERENCES group_adventures(id) ON DELETE CASCADE,
  user_id      uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  joined_at    timestamptz NOT NULL DEFAULT now(),
  left_at      timestamptz,
  PRIMARY KEY (adventure_id, user_id)
);
CREATE INDEX adventure_participants_user_idx ON adventure_participants (user_id);

-- event_id from the device: idempotent, supports offline/asynchronous participation.
CREATE TABLE adventure_progress (
  event_id     uuid PRIMARY KEY,
  adventure_id uuid NOT NULL REFERENCES group_adventures(id) ON DELETE CASCADE,
  task_idx     smallint NOT NULL,
  user_id      uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  note         text CHECK (char_length(note) <= 280),
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX adventure_progress_adv_idx ON adventure_progress (adventure_id, task_idx);

-- ---------- Stories ----------
CREATE TABLE stories (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  author_id    uuid REFERENCES users(id) ON DELETE SET NULL,
  body         text NOT NULL CHECK (char_length(body) BETWEEN 10 AND 1000),
  status       text NOT NULL DEFAULT 'visible' CHECK (status IN ('visible','pending_review','hidden')),
  report_count int NOT NULL DEFAULT 0,
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX stories_feed_idx ON stories (status, created_at DESC);
CREATE INDEX stories_author_idx ON stories (author_id, created_at DESC);

CREATE TABLE story_reactions (
  story_id   uuid NOT NULL REFERENCES stories(id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reaction   text NOT NULL CHECK (reaction IN ('heart','spark','smile','hug')),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (story_id, user_id, reaction)
);
