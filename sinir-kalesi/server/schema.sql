-- Sınır Kalesi online data.
-- players: one row per commander. A row starts anonymous (random id + token
-- kept on the device); with a password it becomes an account that can be
-- opened on any device (APK or web) and carries the cloud save.
CREATE TABLE IF NOT EXISTS players (
  id         TEXT PRIMARY KEY,
  token      TEXT NOT NULL,
  name       TEXT NOT NULL,
  name_lc    TEXT,                         -- unique for accounts (lower-case name)
  pass_hash  TEXT,                         -- PBKDF2-SHA256, hex
  salt       TEXT,
  fails      INTEGER NOT NULL DEFAULT 0,   -- wrong passwords in a row
  fail_t     INTEGER NOT NULL DEFAULT 0,
  save       TEXT,                         -- the game's save (JSON)
  save_secs  INTEGER NOT NULL DEFAULT 0,   -- play time inside that save
  save_t     INTEGER NOT NULL DEFAULT 0,
  stars      INTEGER NOT NULL DEFAULT 0,   -- stars owned
  stars_secs INTEGER NOT NULL DEFAULT 0,   -- play time when that star count was reached (tie-break: less is better)
  level      INTEGER NOT NULL DEFAULT 0,   -- highest level completed
  level_secs INTEGER NOT NULL DEFAULT 0,
  hero_pts   INTEGER NOT NULL DEFAULT 0,   -- best single commander's points (experience)
  hero       TEXT NOT NULL DEFAULT '',     -- which commander
  hero_secs  INTEGER NOT NULL DEFAULT 0,
  play_secs  INTEGER NOT NULL DEFAULT 0,
  platform   TEXT NOT NULL DEFAULT '',
  seen       INTEGER NOT NULL DEFAULT 0,   -- last heartbeat (ms)
  state      TEXT NOT NULL DEFAULT '',     -- menu | lobby | match | watch
  room       TEXT NOT NULL DEFAULT '',
  updated    INTEGER NOT NULL DEFAULT 0,
  notice     TEXT NOT NULL DEFAULT '',     -- a message for the player (an admin's change)
  forced     INTEGER NOT NULL DEFAULT 0    -- 1: the cloud save was edited; the device must take it
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_name ON players (name_lc);
CREATE INDEX IF NOT EXISTS idx_stars ON players (stars DESC, stars_secs ASC);
CREATE INDEX IF NOT EXISTS idx_level ON players (level DESC, level_secs ASC);
CREATE INDEX IF NOT EXISTS idx_hero  ON players (hero_pts DESC, hero_secs ASC);

-- Friends are mutual: adding someone puts a row each way.
CREATE TABLE IF NOT EXISTS friends (
  a TEXT NOT NULL,
  b TEXT NOT NULL,
  t INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (a, b)
);

-- "Come to my room": delivered with the next heartbeat, then deleted.
CREATE TABLE IF NOT EXISTS invites (
  to_id     TEXT NOT NULL,
  from_name TEXT NOT NULL,
  room      TEXT NOT NULL,
  t         INTEGER NOT NULL,
  PRIMARY KEY (to_id, from_name)
);
