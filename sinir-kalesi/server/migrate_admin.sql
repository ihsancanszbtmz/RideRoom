-- run once on a database made before the admin panel
ALTER TABLE players ADD COLUMN notice TEXT NOT NULL DEFAULT '';
ALTER TABLE players ADD COLUMN forced INTEGER NOT NULL DEFAULT 0;
