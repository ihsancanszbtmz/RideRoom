// Sınır Kalesi online services, one Cloudflare Worker:
//   /api/register, /api/login, /api/save, /api/load, /api/rename, /api/check-name   accounts + cloud save (D1)
//   /api/score, /api/board                                              global leaderboard (D1)
//   /api/presence, /api/friends, /api/friends/add|remove, /api/invite    friends, who is where, invites
//   /api/room, /api/room/:code/ws                                       co-op rooms (one Durable Object per room)
//   everything else                                                     the web build of the game (static assets)
//
// Co-op model: every player simulates their own map on their own device.
// The room relays messages (map snapshots, gold, spells, chat) and is the
// authority for what the players share: the waves (every map gets the same
// wave at the same moment), the castle's lives, the gates and the end of the
// battle.

import { cleanName, nameProblem, cleanChat } from "./names.js";

const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MAX_FIGHTERS = 6;     // players in one battle
const MAX_MEMBERS = 10;     // people in a room (the rest wait or watch)
const MAX_STARS = 48;       // 12 levels x 3 stars + 12 heroic stars
const MAX_LEVEL = 12;
const ROOM_TTL_MS = 3 * 3600 * 1000;
const LOST_MS = 6000;          // a fighter silent this long has lost the connection
const VOTE_AFTER_MS = 10000;   // then, after this long, the others may vote to go on without them
const ALL_LOST_MS = 120000;    // everyone gone this long: the battle is over
const ONLINE_MS = 75 * 1000; // a heartbeat this recent means "online"
const MAX_SAVE = 256 * 1024;
const PBKDF2_ITER = 100000;

const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "content-type",
  "access-control-allow-methods": "GET, POST, OPTIONS",
  "cache-control": "no-store",
};

function json(data, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: JSON_HEADERS });
}

function int(v, lo, hi) {
  const n = Math.floor(Number(v));
  if (!Number.isFinite(n)) return lo;
  return Math.max(lo, Math.min(hi, n));
}

async function body(req) {
  try {
    const b = await req.json();
    return b && typeof b === "object" ? b : null;
  } catch {
    return null;
  }
}

const ID_RE = /^[a-zA-Z0-9_-]{8,64}$/;

// The player's row when id and token match, else null.
async function auth(env, b) {
  const id = String(b?.id ?? "");
  const token = String(b?.token ?? "");
  if (!ID_RE.test(id) || !ID_RE.test(token)) return null;
  const row = await env.DB.prepare("SELECT * FROM players WHERE id = ?").bind(id).first();
  if (!row || row.token !== token) return null;
  return row;
}

function hex(buf) {
  return [...new Uint8Array(buf)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

function unhex(s) {
  const out = new Uint8Array(s.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(s.slice(i * 2, i * 2 + 2), 16);
  return out;
}

async function hashPass(pass, saltHex) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(pass), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: unhex(saltHex), iterations: PBKDF2_ITER }, key, 256);
  return hex(bits);
}

function sameText(a, b) {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  if (x.length !== y.length) return false;
  if (crypto.subtle.timingSafeEqual) return crypto.subtle.timingSafeEqual(x, y);
  let d = 0;
  for (let i = 0; i < x.length; i++) d |= x[i] ^ y[i];
  return d === 0;
}

function lc(name) {
  return cleanName(name).toLocaleLowerCase("tr");
}

// ---------------------------------------------------------------- accounts

async function checkName(req, env) {
  const b = await body(req);
  const name = cleanName(b?.name);
  const problem = nameProblem(name);
  if (problem) return json({ ok: false, error: problem });
  const row = await env.DB.prepare("SELECT id FROM players WHERE name_lc = ?").bind(lc(name)).first();
  if (row && row.id !== String(b?.id ?? "")) return json({ ok: false, error: "Bu ad alınmış. Başka bir ad dene." });
  return json({ ok: true, name });
}

function readSave(b) {
  const save = typeof b.save === "string" ? b.save : JSON.stringify(b.save ?? null);
  if (save.length > MAX_SAVE) return null;
  return save;
}

// An install's anonymous row becomes an account: name + password, and its save goes to the cloud.
async function register(req, env) {
  const b = await body(req);
  if (!b) return json({ ok: false, error: "Geçersiz istek." }, 400);
  const id = String(b.id ?? "");
  const token = String(b.token ?? "");
  if (!ID_RE.test(id) || !ID_RE.test(token)) return json({ ok: false, error: "Geçersiz kimlik." }, 400);
  const name = cleanName(b.name);
  const problem = nameProblem(name);
  if (problem) return json({ ok: false, error: problem });
  const pass = String(b.pass ?? "");
  if (pass.length < 6 || pass.length > 64) return json({ ok: false, error: "Şifre 6-64 karakter olmalı." });
  const save = readSave(b);
  if (save === null) return json({ ok: false, error: "Kayıt çok büyük." }, 413);
  const old = await env.DB.prepare("SELECT * FROM players WHERE id = ?").bind(id).first();
  if (old && old.token !== token) return json({ ok: false, error: "Geçersiz kimlik." }, 403);
  if (old && old.pass_hash) return json({ ok: false, error: "Bu cihazda zaten bir hesap var. Giriş yap." });
  const taken = await env.DB.prepare("SELECT id FROM players WHERE name_lc = ?").bind(lc(name)).first();
  if (taken && taken.id !== id) return json({ ok: false, error: "Bu ad alınmış. Başka bir ad dene." });
  const salt = hex(crypto.getRandomValues(new Uint8Array(16)));
  const hash = await hashPass(pass, salt);
  const now = Date.now();
  try {
    await env.DB.prepare(
      `INSERT INTO players (id, token, name, name_lc, pass_hash, salt, save, save_secs, save_t, updated)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?9)
       ON CONFLICT(id) DO UPDATE SET name = ?3, name_lc = ?4, pass_hash = ?5, salt = ?6, save = ?7, save_secs = ?8,
         save_t = ?9, updated = ?9`
    ).bind(id, token, name, lc(name), hash, salt, save, int(b.secs, 0, 1e9), now).run();
  } catch {
    return json({ ok: false, error: "Bu ad alınmış. Başka bir ad dene." });
  }
  return json({ ok: true, id, token, name });
}

async function login(req, env) {
  const b = await body(req);
  if (!b) return json({ ok: false, error: "Geçersiz istek." }, 400);
  const name = cleanName(b.name);
  const pass = String(b.pass ?? "");
  const row = await env.DB.prepare("SELECT * FROM players WHERE name_lc = ?").bind(lc(name)).first();
  if (!row || !row.pass_hash) return json({ ok: false, error: "Ad ya da şifre yanlış." });
  const now = Date.now();
  if (row.fails >= 8 && now - row.fail_t < 10 * 60 * 1000) {
    return json({ ok: false, error: "Çok fazla yanlış deneme. 10 dakika sonra tekrar dene." });
  }
  const hash = await hashPass(pass, row.salt);
  if (!sameText(hash, row.pass_hash)) {
    const fails = now - row.fail_t > 10 * 60 * 1000 ? 1 : row.fails + 1;
    await env.DB.prepare("UPDATE players SET fails = ?, fail_t = ? WHERE id = ?").bind(fails, now, row.id).run();
    return json({ ok: false, error: "Ad ya da şifre yanlış." });
  }
  await env.DB.prepare("UPDATE players SET fails = 0 WHERE id = ?").bind(row.id).run();
  return json({ ok: true, id: row.id, token: row.token, name: row.name, save: row.save ?? "", secs: row.save_secs,
    admin: isAdmin(env, row) });
}

async function saveGame(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  if (!row.pass_hash) return json({ ok: false, error: "Hesap yok." }, 403);
  const save = readSave(b);
  if (save === null) return json({ ok: false, error: "Kayıt çok büyük." }, 413);
  const secs = int(b.secs, 0, 1e9);
  // never let a fresh device wipe a longer save by accident
  // an admin edited this save: the device must take it before writing again
  if (row.forced) return json({ ok: false, error: "forced" });
  if (secs + 120 < row.save_secs && !b.force) return json({ ok: false, error: "older", secs: row.save_secs });
  await env.DB.prepare("UPDATE players SET save = ?, save_secs = ?, save_t = ? WHERE id = ?")
    .bind(save, secs, Date.now(), row.id).run();
  return json({ ok: true });
}

async function loadGame(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  return json({ ok: true, save: row.save ?? "", secs: row.save_secs, name: row.name,
    admin: isAdmin(env, row), notice: row.notice ?? "", forced: !!row.forced });
}

// ---------------------------------------------------------------- admin

// Admins are named in the worker's ADMINS variable (account names, comma
// separated); they sign in with their own account like everyone else.
function isAdmin(env, row) {
  if (!row?.pass_hash) return false;
  return String(env.ADMINS ?? "").split(",").map((x) => lc(x.trim())).filter(Boolean).includes(row.name_lc);
}

async function adminRow(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row || !isAdmin(env, row)) return [b, null];
  return [b, row];
}

async function noticeAck(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  await env.DB.prepare("UPDATE players SET notice = '', forced = 0 WHERE id = ?").bind(row.id).run();
  return json({ ok: true });
}

async function adminPlayers(req, env) {
  const [, me] = await adminRow(req, env);
  if (!me) return json({ ok: false, error: "Yetki yok." }, 403);
  const r = await env.DB.prepare(
    "SELECT id, name, stars, level, hero_pts, hero, play_secs, seen, state, platform, pass_hash IS NOT NULL AS account " +
    "FROM players ORDER BY play_secs DESC LIMIT 1000").all();
  return json({ ok: true, players: r.results ?? [] });
}

async function adminPlayer(req, env) {
  const [b, me] = await adminRow(req, env);
  if (!me) return json({ ok: false, error: "Yetki yok." }, 403);
  const t = await env.DB.prepare("SELECT * FROM players WHERE id = ?").bind(String(b.target ?? "")).first();
  if (!t) return json({ ok: false, error: "Oyuncu yok." });
  return json({ ok: true, player: { id: t.id, name: t.name, stars: t.stars, level: t.level, hero_pts: t.hero_pts,
    hero: t.hero, play_secs: t.play_secs, seen: t.seen, state: t.state, platform: t.platform,
    account: !!t.pass_hash, save: t.save ?? "", save_secs: t.save_secs } });
}

async function adminEdit(req, env) {
  const [b, me] = await adminRow(req, env);
  if (!me) return json({ ok: false, error: "Yetki yok." }, 403);
  const t = await env.DB.prepare("SELECT * FROM players WHERE id = ?").bind(String(b.target ?? "")).first();
  if (!t) return json({ ok: false, error: "Oyuncu yok." });
  const notes = [];
  let name = t.name;
  if (b.name !== undefined && cleanName(b.name) !== t.name) {
    name = cleanName(b.name);
    const problem = nameProblem(name);
    if (problem) return json({ ok: false, error: problem });
    const taken = await env.DB.prepare("SELECT id FROM players WHERE name_lc = ? AND id != ?").bind(lc(name), t.id).first();
    if (taken) return json({ ok: false, error: "Bu ad alınmış." });
    notes.push(`Komutan adın "${name}" olarak değiştirildi.`);
  }
  let save = t.save, forced = t.forced;
  if (b.save !== undefined) {
    save = readSave(b);
    if (save === null) return json({ ok: false, error: "Kayıt çok büyük." }, 413);
    forced = 1;
    notes.push(String(b.note ?? "Oyun kaydın düzenlendi."));
  }
  if (!notes.length) return json({ ok: true, changed: false });
  const stars = b.stars !== undefined ? int(b.stars, 0, 1000) : t.stars;
  const level = b.level !== undefined ? int(b.level, 0, 1000) : t.level;
  const notice = ("Yönetici: " + notes.join(" ")).slice(0, 400);
  await env.DB.prepare("UPDATE players SET name = ?, name_lc = ?, save = ?, forced = ?, notice = ?, stars = ?, level = ? WHERE id = ?")
    .bind(name, t.pass_hash || t.name_lc ? lc(name) : t.name_lc, save, forced, notice, stars, level, t.id).run();
  return json({ ok: true, changed: true, name });
}


async function rename(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  const name = cleanName(b.name);
  const problem = nameProblem(name);
  if (problem) return json({ ok: false, error: problem });
  const taken = await env.DB.prepare("SELECT id FROM players WHERE name_lc = ?").bind(lc(name)).first();
  if (taken && taken.id !== row.id) return json({ ok: false, error: "Bu ad alınmış. Başka bir ad dene." });
  try {
    await env.DB.prepare("UPDATE players SET name = ?, name_lc = ? WHERE id = ?")
      .bind(name, row.pass_hash ? lc(name) : null, row.id).run();
  } catch {
    return json({ ok: false, error: "Bu ad alınmış. Başka bir ad dene." });
  }
  return json({ ok: true, name });
}

// ---------------------------------------------------------------- leaderboard

const BOARDS = {
  stars: { col: "stars", secs: "stars_secs" },
  level: { col: "level", secs: "level_secs" },
  hero: { col: "hero_pts", secs: "hero_secs" },
};

async function submitScore(req, env) {
  const b = await body(req);
  if (!b) return json({ ok: false, error: "bad json" }, 400);
  const id = String(b.id ?? "");
  const token = String(b.token ?? "");
  if (!ID_RE.test(id) || !ID_RE.test(token)) return json({ ok: false, error: "bad id" }, 400);
  const row = {
    stars: int(b.stars, 0, MAX_STARS),
    stars_secs: int(b.stars_secs, 0, 1e9),
    level: int(b.level, 0, MAX_LEVEL),
    level_secs: int(b.level_secs, 0, 1e9),
    hero_pts: int(b.hero_pts, 0, 1e8),
    hero: String(b.hero ?? "").slice(0, 16).replace(/[^a-z]/g, ""),
    hero_secs: int(b.hero_secs, 0, 1e9),
    play_secs: int(b.play_secs, 0, 1e9),
    platform: String(b.platform ?? "").slice(0, 12).replace(/[^a-zA-Z]/g, ""),
  };
  const old = await env.DB.prepare("SELECT token, name, pass_hash FROM players WHERE id = ?").bind(id).first();
  if (old && old.token !== token) return json({ ok: false, error: "token" }, 403);
  // accounts keep the name they registered; a guest's name must pass the rules
  let name = old?.name ?? "";
  if (!old?.pass_hash) {
    const want = cleanName(b.name);
    if (!nameProblem(want)) name = want;
  }
  if (!name) name = "Komutan";
  await env.DB.prepare(
    `INSERT INTO players (id, token, name, stars, stars_secs, level, level_secs, hero_pts, hero, hero_secs, play_secs, platform, updated)
     VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13)
     ON CONFLICT(id) DO UPDATE SET name = ?3, stars = ?4, stars_secs = ?5, level = ?6, level_secs = ?7, hero_pts = ?8,
       hero = ?9, hero_secs = ?10, play_secs = ?11, platform = ?12, updated = ?13`
  ).bind(id, token, name, row.stars, row.stars_secs, row.level, row.level_secs, row.hero_pts, row.hero, row.hero_secs,
    row.play_secs, row.platform, Date.now()).run();
  return json({ ok: true, ranks: await ranksOf(env, id) });
}

async function ranksOf(env, id) {
  const me = await env.DB.prepare("SELECT * FROM players WHERE id = ?").bind(id).first();
  const out = {};
  for (const [k, b] of Object.entries(BOARDS)) {
    if (!me || !(me[b.col] > 0)) {
      out[k] = 0;
      continue;
    }
    const r = await env.DB.prepare(
      `SELECT COUNT(*) AS n FROM players WHERE ${b.col} > ?1 OR (${b.col} = ?1 AND ${b.secs} < ?2)`
    ).bind(me[b.col], me[b.secs]).first();
    out[k] = Number(r.n) + 1;
  }
  return out;
}

async function board(url, env) {
  const id = url.searchParams.get("id") ?? "";
  const out = { ok: true, top: {}, ranks: {}, total: 0 };
  for (const [k, b] of Object.entries(BOARDS)) {
    const rs = await env.DB.prepare(
      `SELECT id, name, ${b.col} AS v, ${b.secs} AS secs, hero FROM players WHERE ${b.col} > 0
       ORDER BY ${b.col} DESC, ${b.secs} ASC LIMIT 5`
    ).all();
    out.top[k] = rs.results.map((r, i) => ({ rank: i + 1, name: r.name, v: r.v, secs: r.secs, hero: r.hero, me: r.id === id }));
  }
  const c = await env.DB.prepare("SELECT COUNT(*) AS n FROM players WHERE stars > 0 OR level > 0").first();
  out.total = Number(c.n);
  if (id) out.ranks = await ranksOf(env, id);
  return json(out);
}

// ---------------------------------------------------------------- friends and presence

const STATES = ["menu", "lobby", "match", "watch"];

async function presence(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  const state = STATES.includes(b.state) ? b.state : "menu";
  const room = /^[A-Z0-9]{4}$/.test(String(b.room ?? "")) ? String(b.room) : "";
  const now = Date.now();
  await env.DB.prepare("UPDATE players SET seen = ?, state = ?, room = ? WHERE id = ?").bind(now, state, room, row.id).run();
  const inv = await env.DB.prepare("SELECT from_name, room, t FROM invites WHERE to_id = ? AND t > ?")
    .bind(row.id, now - 10 * 60 * 1000).all();
  if (inv.results.length) await env.DB.prepare("DELETE FROM invites WHERE to_id = ?").bind(row.id).run();
  return json({ ok: true, invites: inv.results.map((x) => ({ from: x.from_name, room: x.room })) });
}

async function friends(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  const rs = await env.DB.prepare(
    `SELECT p.name, p.seen, p.state, p.room, p.hero, p.level, p.stars FROM friends f JOIN players p ON p.id = f.b
     WHERE f.a = ? ORDER BY p.seen DESC LIMIT 100`
  ).bind(row.id).all();
  const now = Date.now();
  return json({
    ok: true,
    friends: rs.results.map((x) => {
      const online = now - x.seen < ONLINE_MS;
      return { name: x.name, online, state: online ? x.state || "menu" : "off", room: online ? x.room : "",
        hero: x.hero, level: x.level, stars: x.stars, ago: Math.floor((now - x.seen) / 1000) };
    }),
  });
}

async function friendAdd(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  const other = await env.DB.prepare("SELECT id, name FROM players WHERE name_lc = ?").bind(lc(b.name)).first();
  if (!other) return json({ ok: false, error: "Bu adda bir komutan bulunamadı." });
  if (other.id === row.id) return json({ ok: false, error: "Kendini ekleyemezsin." });
  const n = await env.DB.prepare("SELECT COUNT(*) AS n FROM friends WHERE a = ?").bind(row.id).first();
  if (Number(n.n) >= 100) return json({ ok: false, error: "En fazla 100 arkadaş." });
  const t = Date.now();
  await env.DB.batch([
    env.DB.prepare("INSERT OR IGNORE INTO friends (a, b, t) VALUES (?, ?, ?)").bind(row.id, other.id, t),
    env.DB.prepare("INSERT OR IGNORE INTO friends (a, b, t) VALUES (?, ?, ?)").bind(other.id, row.id, t),
  ]);
  return json({ ok: true, name: other.name });
}

async function friendRemove(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  const other = await env.DB.prepare("SELECT id FROM players WHERE name_lc = ?").bind(lc(b.name)).first();
  if (other) {
    await env.DB.batch([
      env.DB.prepare("DELETE FROM friends WHERE a = ? AND b = ?").bind(row.id, other.id),
      env.DB.prepare("DELETE FROM friends WHERE a = ? AND b = ?").bind(other.id, row.id),
    ]);
  }
  return json({ ok: true });
}

async function invite(req, env) {
  const b = await body(req);
  const row = await auth(env, b);
  if (!row) return json({ ok: false, error: "Oturum geçersiz." }, 403);
  const room = String(b.room ?? "");
  if (!/^[A-Z0-9]{4}$/.test(room)) return json({ ok: false, error: "Önce bir oda kur." });
  const other = await env.DB.prepare(
    "SELECT p.id FROM friends f JOIN players p ON p.id = f.b WHERE f.a = ? AND p.name_lc = ?"
  ).bind(row.id, lc(b.name)).first();
  if (!other) return json({ ok: false, error: "Yalnızca arkadaşlarını çağırabilirsin." });
  await env.DB.prepare("INSERT OR REPLACE INTO invites (to_id, from_name, room, t) VALUES (?, ?, ?, ?)")
    .bind(other.id, row.name, room, Date.now()).run();
  return json({ ok: true });
}

// ---------------------------------------------------------------- rooms

function newCode() {
  let s = "";
  const a = new Uint8Array(4);
  crypto.getRandomValues(a);
  for (const x of a) s += CODE_CHARS[x % CODE_CHARS.length];
  return s;
}

async function createRoom(env) {
  for (let i = 0; i < 8; i++) {
    const code = newCode();
    const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
    const r = await stub.fetch("https://room/create?code=" + code, { method: "POST" });
    if (r.status === 200) return json({ ok: true, code });
  }
  return json({ ok: false, error: "busy" }, 503);
}

// One co-op room. Members have a room slot (s) that stays while they are in
// the room; the players of a battle also get a battle slot (bs, 1..n) that
// orders their maps top to bottom. Member states: lobby, match (fighting),
// result (on the end screen), watch (watching the battle).
export class Room {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
    this.code = "";
    this.created = 0;
    this.members = [];      // index = slot - 1
    this.host = 0;          // member slot
    this.level = 1;
    this.last = [];         // ids of the last battle's players (for "4/6 back in the lobby")
    this.kicked = new Set(); // ids voted out of a battle, told so when they come back
    this.timer = null;
    this.resetBattle();
    this.ready = ctx.blockConcurrencyWhile(async () => {
      this.code = (await ctx.storage.get("code")) ?? "";
      this.created = (await ctx.storage.get("created")) ?? 0;
    });
  }

  resetBattle() {
    this.started = false;
    this.ended = false;
    this.fighters = [];     // members in battle-slot order
    this.base = 20;         // lives per gate
    this.lives = 0;
    this.max = 0;
    this.gates = [];        // leaks per gate
    this.down = [];         // walls fallen
    this.wave = 0;
    this.seed = 0;
    this.snaps = {};        // battle slot -> last snapshot (for people who start watching)
    this.paused = false;    // someone lost the connection: every map waits
    this.allLostT = 0;
  }

  async fetch(req) {
    await this.ready;
    const url = new URL(req.url);
    if (url.pathname === "/create") {
      if (this.created && Date.now() - this.created < ROOM_TTL_MS && this.live().length) {
        return new Response("taken", { status: 409 });
      }
      this.closeAll();
      this.members = [];
      this.host = 0;
      this.level = 1;
      this.last = [];
      this.resetBattle();
      this.code = url.searchParams.get("code") ?? "";
      this.created = Date.now();
      await this.ctx.storage.put({ code: this.code, created: this.created });
      return new Response("ok");
    }
    if (url.pathname === "/ws") {
      if (req.headers.get("Upgrade") !== "websocket") return new Response("websocket expected", { status: 426 });
      const pair = new WebSocketPair();
      const [client, server] = Object.values(pair);
      server.accept();
      this.join(server, url.searchParams);
      return new Response(null, { status: 101, webSocket: client });
    }
    return new Response("not found", { status: 404 });
  }

  closeAll() {
    for (const p of this.members) if (p && p.ws) try { p.ws.close(1000, "reset"); } catch {}
  }

  live() {
    return this.members.filter((p) => p && p.on);
  }

  send(ws, msg) {
    try {
      ws.send(typeof msg === "string" ? msg : JSON.stringify(msg));
    } catch {}
  }

  // to everyone in the room
  broadcast(msg) {
    const s = JSON.stringify(msg);
    for (const p of this.live()) this.send(p.ws, s);
  }

  // to the battle's players and its watchers
  toMatch(msg, exceptBs = 0) {
    const s = JSON.stringify(msg);
    for (const p of this.live()) {
      if ((p.st === "match" && p.bs !== exceptBs) || p.st === "watch") this.send(p.ws, s);
    }
  }

  roster() {
    return this.live().map((p) => ({ s: p.slot, name: p.name, hero: p.hero, st: p.st, bs: p.bs }));
  }

  roomMsg() {
    const back = this.last.filter((id) => this.live().some((p) => p.id === id && p.st === "lobby")).length;
    const of = this.last.filter((id) => this.live().some((p) => p.id === id)).length;
    return { t: "room", code: this.code, host: this.host, started: this.started, level: this.level, wave: this.wave,
      players: this.roster(), back, of };
  }

  battleInfo(t) {
    return { t, level: this.level, seed: this.seed, lives: this.lives, max: this.max, base: this.base, wave: this.wave,
      gates: this.gates, down: this.down,
      players: this.fighters.map((f) => ({ s: f.bs, m: f.slot, name: f.name, hero: f.hero, on: f.on })) };
  }

  pickHost() {
    if (this.host && this.members[this.host - 1] && this.members[this.host - 1].on) return;
    const h = this.live()[0];
    this.host = h ? h.slot : 0;
  }

  join(ws, q) {
    const fail = (m) => {
      this.send(ws, { t: "err", m });
      try { ws.close(1000, "rejected"); } catch {}
    };
    if (!this.created || Date.now() - this.created > ROOM_TTL_MS) return fail("Oda bulunamadı");
    const id = String(q.get("id") ?? "").slice(0, 64);
    let name = cleanName(q.get("name"));
    if (nameProblem(name)) name = "Komutan";
    const hero = String(q.get("hero") ?? "alp").replace(/[^a-z]/g, "").slice(0, 16) || "alp";
    const watch = q.get("watch") === "1";
    if (this.kicked.has(id)) {
      // voted out while the connection was gone: say so once, then the door is open again
      this.kicked.delete(id);
      this.send(ws, { t: "kicked" });
      try { ws.close(1000, "kicked"); } catch {}
      return;
    }
    let p = this.members.find((x) => x && x.id === id);
    let rejoin = false;
    if (p) {
      if (p.ws && p.ws !== ws) try { p.ws.close(1000, "replaced"); } catch {}
      // back after a drop: the map waited (paused) and goes on where it stopped
      rejoin = p.st === "match" && this.started && !this.ended && !p.dropped;
      Object.assign(p, { ws, on: true, name, hero, seen: Date.now() });
    } else {
      if (this.live().length >= MAX_MEMBERS) return fail(`Oda dolu (${MAX_MEMBERS} kişi)`);
      let free = this.members.findIndex((x) => !x);
      if (free < 0) free = this.members.length;
      p = { slot: free + 1, id, name, hero, ws, on: true, st: "lobby", bs: 0, done: false, chatT: 0 };
      this.members[free] = p;
    }
    if (watch && this.started) p.st = "watch";
    this.pickHost();
    const me = p;
    ws.addEventListener("message", (ev) => this.onMessage(me, ws, ev.data));
    ws.addEventListener("close", () => this.onClose(me, ws));
    ws.addEventListener("error", () => this.onClose(me, ws));
    this.send(ws, { t: "you", s: p.slot });
    this.broadcast(this.roomMsg());
    if (p.st === "watch") this.sendWatch(p);
    if (rejoin) {
      this.send(ws, this.battleInfo("rejoin"));
      for (const [bs, d] of Object.entries(this.snaps)) if (Number(bs) !== p.bs) this.send(ws, { t: "snap", s: Number(bs), d });
      this.toMatch({ t: "back_in", s: p.bs, name: p.name }, p.bs);
      this.tick();
      if (this.paused) this.sendPause();   // tell the one who came back who is still missing
    }
  }

  sendWatch(p) {
    this.send(p.ws, this.battleInfo("watch"));
    for (const [bs, d] of Object.entries(this.snaps)) this.send(p.ws, { t: "snap", s: Number(bs), d });
  }

  onClose(p, ws) {
    if (p.ws !== ws || !p.on) return;
    p.on = false;
    const fighting = this.started && !this.ended && p.st === "match";
    if (!fighting) this.members[p.slot - 1] = null;
    this.pickHost();
    this.broadcast(this.roomMsg());
    // a fighter's slot waits for them: the battle pauses until they are back or voted out
    if (fighting) this.tick();
  }

  // ---- lost connections: pause, wait, vote

  isLost(x, now) {
    return x.st === "match" && !x.done && !x.dropped && (!x.on || (x.seen && now - x.seen > LOST_MS));
  }

  // who may vote on a lost player: the others still in the battle and connected
  voters(x) {
    return this.fighters.filter((y) => y !== x && y.st === "match" && !y.dropped && !y.lostAt && y.on);
  }

  need(x) {
    return Math.max(1, Math.ceil(this.voters(x).length / 2));
  }

  sendPause() {
    const now = Date.now();
    const lost = this.fighters.filter((x) => x.lostAt).map((x) => ({
      s: x.bs, name: x.name, ms: now - x.lostAt, vote: !!x.voteOpen, yes: x.votes ? x.votes.size : 0, need: this.need(x),
      by: x.votes ? [...x.votes] : [],
    }));
    const was = this.paused;
    this.paused = lost.length > 0;
    if (this.paused) this.toMatch({ t: "pause", lost });
    else if (was) this.toMatch({ t: "resume" });
  }

  tick() {
    if (!this.started || this.ended) {
      if (this.timer) clearInterval(this.timer);
      this.timer = null;
      return;
    }
    const now = Date.now();
    let changed = false;
    for (const x of this.fighters) {
      const lost = this.isLost(x, now);
      if (lost && !x.lostAt) {
        Object.assign(x, { lostAt: now, votes: new Set(), voteOpen: false });
        changed = true;
      } else if (!lost && x.lostAt) {
        Object.assign(x, { lostAt: 0, votes: null, voteOpen: false });
        changed = true;
      }
      if (x.lostAt && !x.voteOpen && now - x.lostAt >= VOTE_AFTER_MS) {
        x.voteOpen = true;
        changed = true;
      }
    }
    if (changed) this.sendPause();
    const here = this.fighters.filter((x) => x.st === "match" && !x.dropped && !x.lostAt);
    if (here.length) this.allLostT = 0;
    else if (!this.allLostT) this.allLostT = now;
    else if (now - this.allLostT > ALL_LOST_MS) return this.end(false, true);
    this.checkWin();
  }

  // voted out: the battle goes on without them; they are told when they come back
  drop(x) {
    Object.assign(x, { dropped: true, done: true, lostAt: 0, votes: null, voteOpen: false });
    this.kicked.add(x.id);
    this.toMatch({ t: "dropped", s: x.bs, name: x.name });
    if (x.on && x.ws) {
      this.send(x.ws, { t: "kicked" });
      this.kicked.delete(x.id);
      x.on = false;
      try { x.ws.close(1000, "kicked"); } catch {}
    }
    x.st = "gone";
    this.members[x.slot - 1] = null;
    this.pickHost();
    this.broadcast(this.roomMsg());
    this.sendPause();
    this.checkWin();
  }

  onMessage(p, ws, raw) {
    if (typeof raw !== "string" || raw.length > 65536) return;
    p.seen = Date.now();
    // a phone that lost its network can leave its socket half-open for minutes:
    // look for silent players every few seconds so the others can still finish
    if (this.started && p.seen - (this.lastCheck ?? 0) > 3000) {
      this.lastCheck = p.seen;
      this.checkWin();
    }
    let m;
    try {
      m = JSON.parse(raw);
    } catch {
      return;
    }
    const fighter = this.started && !this.ended && p.st === "match";
    const to = int(m.to, 0, MAX_FIGHTERS);
    const target = to ? this.fighters[to - 1] : null;
    switch (m.t) {
      case "ping":
        this.send(ws, { t: "pong", c: m.c ?? 0 });
        break;
      case "hero":
        p.hero = String(m.hero ?? "alp").replace(/[^a-z]/g, "").slice(0, 16) || "alp";
        this.broadcast(this.roomMsg());
        break;
      case "level":
        if (p.slot === this.host && !this.started) {
          this.level = int(m.level, 1, MAX_LEVEL);
          this.broadcast(this.roomMsg());
        }
        break;
      case "start": {
        if (p.slot !== this.host || this.started) return;
        if (p.st !== "lobby") return this.send(ws, { t: "err", m: "Önce lobiye dön" });
        const ready = this.live().filter((x) => x.st === "lobby").slice(0, MAX_FIGHTERS);
        if (!ready.includes(p)) ready[ready.length - 1] = p;
        if (ready.length < 2) return this.send(ws, { t: "err", m: "Lobide en az 2 oyuncu gerekli" });
        this.resetBattle();
        this.level = int(m.level ?? this.level, 1, MAX_LEVEL);
        this.fighters = ready;
        ready.forEach((x, i) => Object.assign(x, { bs: i + 1, st: "match", done: false }));
        this.base = int(m.lives, 1, 100);
        this.max = this.base * ready.length;
        this.lives = this.max;
        this.gates = ready.map(() => 0);
        this.down = ready.map(() => false);
        this.started = true;
        this.seed = crypto.getRandomValues(new Uint32Array(1))[0] & 0x7fffffff;
        this.last = ready.map((x) => x.id);
        for (const x of ready) Object.assign(x, { dropped: false, lostAt: 0, votes: null, voteOpen: false, seen: Date.now() });
        if (this.timer) clearInterval(this.timer);
        this.timer = setInterval(() => this.tick(), 1000);
        const info = JSON.stringify(this.battleInfo("start"));
        for (const x of ready) this.send(x.ws, info);
        this.broadcast(this.roomMsg());
        break;
      }
      case "snap":
        if (fighter && m.d && typeof m.d === "object") {
          this.snaps[p.bs] = m.d;
          this.toMatch({ t: "snap", s: p.bs, d: m.d }, p.bs);
        }
        break;
      case "wave": {
        // every map gets the same wave at the same moment: the first ask wins
        const n = int(m.n, 0, 999);
        if (!fighter || n !== this.wave + 1) return;
        this.wave = n;
        this.toMatch({ t: "wave", n, by: p.bs, name: p.name, early: !!m.early && n > 1 });
        break;
      }
      case "gold": {
        const a = int(m.a, 1, 100000);
        if (fighter && target && to !== p.bs) this.toMatch({ t: "gold", from: p.bs, to, a });
        break;
      }
      case "ask": {
        const a = int(m.a, 1, 100000);
        if (fighter && target && to !== p.bs) this.toMatch({ t: "ask", from: p.bs, to, a });
        break;
      }
      case "nope":
        if (fighter && target) this.toMatch({ t: "nope", from: p.bs, to });
        break;
      case "spell":
        if (fighter && target && Array.isArray(m.p)) {
          const pos = [Number(m.p[0]) || 0, Number(m.p[1]) || 0];
          this.toMatch({ t: "spell", from: p.bs, to, id: String(m.id ?? "").replace(/[^a-z]/g, "").slice(0, 16), p: pos });
        }
        break;
      case "leak": {
        if (!fighter) return;
        const a = int(m.a, 1, 100);
        this.lives = Math.max(0, this.lives - a);
        this.gates[p.bs - 1] += a;
        this.toMatch({ t: "lives", lives: this.lives, max: this.max, gates: this.gates, by: p.bs, a });
        if (!this.down[p.bs - 1] && this.gates[p.bs - 1] >= this.base) {
          this.down[p.bs - 1] = true;
          this.toMatch({ t: "wall", s: p.bs, name: p.name });
        }
        if (this.lives <= 0) this.end(false);
        break;
      }
      case "done":
        if (!fighter) return;
        p.done = true;
        this.toMatch({ t: "done", s: p.bs, name: p.name });
        this.checkWin();
        break;
      case "watch":
        if (p.st === "match" || p.st === "result") return;
        p.st = m.on && this.started ? "watch" : "lobby";
        this.broadcast(this.roomMsg());
        if (p.st === "watch") this.sendWatch(p);
        break;
      case "back":
        if (p.st === "result" || p.st === "watch") {
          p.st = "lobby";
          this.broadcast(this.roomMsg());
        }
        break;
      case "chat": {
        const now = Date.now();
        if (now - p.chatT < 700) return;
        const text = cleanChat(m.m);
        if (!text) return;
        p.chatT = now;
        this.broadcast({ t: "chat", s: p.slot, bs: p.st === "match" ? p.bs : 0, name: p.name, m: text });
        break;
      }
      case "speed":   // one player's 2x is everyone's 2x: the waves stay together
        if (fighter) this.toMatch({ t: "speed", s: p.bs, x: m.x === 2 ? 2 : 1, name: p.name }, p.bs);
        break;
      case "emote":
        if (fighter) this.toMatch({ t: "emote", s: p.bs, e: int(m.e, 0, 9) });
        break;
      case "kick": {   // vote on a player whose connection is gone
        if (!fighter || p.lostAt || !target || target === p || !target.voteOpen) return;
        if (m.yes) target.votes.add(p.slot);
        else target.votes.delete(p.slot);
        if (target.votes.size >= this.need(target)) this.drop(target);
        else this.sendPause();
        break;
      }
      case "quit":     // my map is clear: I take my stars and go, the others play on
        if (!fighter || !p.done) return;
        p.st = "result";
        this.toMatch({ t: "quit", s: p.bs, name: p.name });
        this.broadcast(this.roomMsg());
        this.sendPause();
        this.checkWin();
        break;
    }
  }

  checkWin() {
    if (!this.started || this.ended) return;
    // won when every map is clear (or its player was voted out); a lost
    // connection holds the battle (paused) until it is back or voted out
    if (this.fighters.some((x) => x.done && !x.dropped) && this.fighters.every((x) => x.done)) this.end(true);
  }

  end(won, empty = false) {
    if (this.ended) return;
    this.ended = true;
    if (this.timer) clearInterval(this.timer);
    this.timer = null;
    this.paused = false;
    if (!empty) this.toMatch({ t: "end", won, lives: this.lives, max: this.max, gates: this.gates, down: this.down });
    this.started = false;
    for (const x of this.live()) {
      if (x.st === "match" || x.st === "watch") x.st = "result";
      x.lostAt = 0;
      x.bs = 0;
      x.done = false;
    }
    // members who dropped during the battle are gone now
    this.members = this.members.map((x) => (x && x.on ? x : null));
    this.pickHost();
    this.broadcast(this.roomMsg());
  }
}

// ---------------------------------------------------------------- static web game

// The web build lives in the WEB key-value store (tools/deploy_web.sh puts it
// there). A value is at most 25 MiB, so the engine (.wasm) is stored
// gzip-compressed and the game data (.pck, ~38 MB) in parts; both go back to
// the browser as ordinary files. Every key carries {etag} metadata.
// Updates must reach players at once: every file is revalidated (ETag), so a
// new version is fetched on the next visit and an unchanged one costs a 304.
const NO_CACHE = "no-cache";
const TYPES = {
  html: "text/html; charset=utf-8", js: "text/javascript; charset=utf-8", png: "image/png",
  wasm: "application/wasm", pck: "application/octet-stream", json: "application/json", ico: "image/x-icon",
};

function typeOf(path) {
  return TYPES[path.split(".").pop()] ?? "application/octet-stream";
}

function notModified(req, etag) {
  return etag && req.headers.get("if-none-match") === etag
    ? new Response(null, { status: 304, headers: { etag, "cache-control": NO_CACHE } })
    : null;
}

async function serveWeb(req, env, path) {
  const key = path === "/" ? "index.html" : path.slice(1);
  if (key.endsWith(".pck")) return serveParts(req, env, key);
  const gz = key.endsWith(".wasm");
  const meta = await env.WEB.getWithMetadata(gz ? key + ".gz" : key, { type: "stream" });
  if (meta.value === null) return new Response("not found", { status: 404 });
  const etag = meta.metadata?.etag ? `"${meta.metadata.etag}"` : "";
  const nm = notModified(req, etag);
  if (nm) { try { await meta.value.cancel(); } catch {} return nm; }
  const h = new Headers({ "content-type": typeOf(key), "cache-control": NO_CACHE });
  if (etag) h.set("etag", etag);
  if (gz) {
    h.set("content-encoding", "gzip");
    return new Response(meta.value, { status: 200, encodeBody: "manual", headers: h });
  }
  return new Response(meta.value, { status: 200, headers: h });
}

async function serveParts(req, env, key) {
  // {n, size, etag, prefix}: the parts are stored under their version, so a
  // deploy never mixes old and new halves for someone loading at that moment
  const info = await env.WEB.get(key + ".parts", { type: "json" });
  if (!info) return new Response("not found", { status: 404 });
  const etag = `"${info.etag}"`;
  const nm = notModified(req, etag);
  if (nm) return nm;
  const { readable, writable } = new TransformStream();
  (async () => {
    for (let i = 0; i < info.n; i++) {
      const part = await env.WEB.get(`${info.prefix}.part${i}`, { type: "stream" });
      if (part === null) throw new Error("missing part " + i);
      await part.pipeTo(writable, { preventClose: true });
    }
    await writable.close();
  })().catch(async (e) => { try { await writable.abort(e); } catch {} });
  return new Response(readable, {
    status: 200,
    headers: { "content-type": typeOf(key), "content-length": String(info.size), "cache-control": NO_CACHE, etag },
  });
}

const ROUTES = {
  "/api/register": register,
  "/api/login": login,
  "/api/save": saveGame,
  "/api/load": loadGame,
  "/api/rename": rename,
  "/api/check-name": checkName,
  "/api/score": submitScore,
  "/api/presence": presence,
  "/api/friends": friends,
  "/api/friends/add": friendAdd,
  "/api/friends/remove": friendRemove,
  "/api/invite": invite,
  "/api/notice-ack": noticeAck,
  "/api/admin/players": adminPlayers,
  "/api/admin/player": adminPlayer,
  "/api/admin/edit": adminEdit,
};

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const p = url.pathname;
    if (req.method === "OPTIONS") return new Response(null, { headers: JSON_HEADERS });
    if (p === "/api/health") return json({ ok: true, t: Date.now() });
    if (ROUTES[p]) {
      if (req.method !== "POST") return json({ ok: false, error: "POST" }, 405);
      return ROUTES[p](req, env);
    }
    if (p === "/api/board") return board(url, env);
    if (p === "/api/room" && req.method === "POST") return createRoom(env);
    const m = p.match(/^\/api\/room\/([A-Z0-9]{4})\/ws$/);
    if (m) {
      const stub = env.ROOMS.get(env.ROOMS.idFromName(m[1]));
      const u = new URL("https://room/ws");
      u.search = url.search;
      return stub.fetch(new Request(u.toString(), req));
    }
    if (p.startsWith("/api/")) return json({ ok: false, error: "not found" }, 404);
    if (req.method !== "GET" && req.method !== "HEAD") return new Response("method not allowed", { status: 405 });
    return serveWeb(req, env, p);
  },
};
