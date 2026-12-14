// Server tests against a running `wrangler dev` (BASE=http://127.0.0.1:8787 by default).
const BASE = process.env.BASE ?? "http://127.0.0.1:8787";
let checks = 0, fails = 0;
function check(ok, msg) {
  checks++;
  if (!ok) { fails++; console.log("  FAIL:", msg); } else console.log("  ok:", msg);
}
const rid = () => Math.random().toString(36).slice(2, 12) + Math.random().toString(36).slice(2, 8);
async function post(p, body) {
  const r = await fetch(BASE + p, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  return [r.status, await r.json()];
}

// ---- leaderboard
const tag = rid().slice(0, 4);
const a = { id: rid(), token: rid(), name: "Ali" + String(Math.floor(Math.random()*9000+1000)), stars: 40, stars_secs: 3600, level: 12, level_secs: 3000, hero_pts: 9000, hero: "sena", hero_secs: 3500, play_secs: 4000, platform: "test" };
const b = { ...a, id: rid(), token: rid(), name: "Ayşe" + String(Math.floor(Math.random()*9000+1000)), stars_secs: 7200, level_secs: 2000, hero_pts: 12000, hero: "ayla" };
let [s, r] = await post("/api/score", a);
check(s === 200 && r.ok, "score accepted");
[s, r] = await post("/api/score", b);
check(s === 200 && r.ok, "second score accepted");
[s, r] = await post("/api/score", { ...a, token: rid(), stars: 48 });
check(s === 403, "someone else's row cannot be overwritten");
[s, r] = await post("/api/score", { ...a, stars: 9999, name: "ssjjsjs" });
check(s === 200, "out-of-range values are clamped");
let bd = await (await fetch(`${BASE}/api/board?id=${a.id}`)).json();
const sa = bd.top.stars.find((x) => x.name === a.name);
check(sa && sa.v === 48, "stars clamped to 48, a bad name is not taken (" + JSON.stringify(sa) + ")");
[s, r] = await post("/api/score", a);
bd = await (await fetch(`${BASE}/api/board?id=${a.id}`)).json();
const ra = bd.ranks, rb = (await (await fetch(`${BASE}/api/board?id=${b.id}`)).json()).ranks;
check(ra.stars < rb.stars, `same stars: the faster one ranks higher (${ra.stars} < ${rb.stars})`);
check(rb.level < ra.level, `same level: the faster one ranks higher (${rb.level} < ${ra.level})`);
check(rb.hero < ra.hero, `more commander points rank higher (${rb.hero} < ${ra.hero})`);
check(bd.top.stars.length <= 5 && bd.top.level.length <= 5 && bd.top.hero.length <= 5, "top 5 per board");
check(bd.top.hero.some((x) => x.hero === "ayla"), "commander board names the commander");

// ---- accounts and cloud save
const num = String(1000 + Math.floor(Math.random() * 9000));
const uname = "Atakan" + num;
const dev1 = { id: rid(), token: rid() };
[s, r] = await post("/api/check-name", { name: "ssjjsjs" });
check(!r.ok && /anlamsız/.test(r.error), "gibberish name refused: " + r.error);
[s, r] = await post("/api/check-name", { name: "amk" });
check(!r.ok, "insult refused");
[s, r] = await post("/api/register", { ...dev1, name: uname, pass: "123", save: "{}" });
check(!r.ok && /Şifre/.test(r.error), "short password refused");
[s, r] = await post("/api/register", { ...dev1, name: uname, pass: "gizli123", save: JSON.stringify({ stars: { 1: 3 } }), secs: 600 });
check(r.ok && r.id === dev1.id, "account created");
[s, r] = await post("/api/register", { id: rid(), token: rid(), name: uname.toUpperCase(), pass: "baska123", save: "{}" });
check(!r.ok && /alınmış/.test(r.error), "the name is taken (any case)");
[s, r] = await post("/api/login", { name: uname, pass: "yanlis11" });
check(!r.ok, "wrong password refused");
[s, r] = await post("/api/login", { name: uname.toLowerCase(), pass: "gizli123" });
check(r.ok && r.id === dev1.id && r.token === dev1.token && JSON.parse(r.save).stars[1] === 3 && r.secs === 600,
  "login on another device brings the cloud save");
[s, r] = await post("/api/save", { ...dev1, save: JSON.stringify({ stars: { 1: 3, 2: 2 } }), secs: 900 });
check(r.ok, "cloud save updated");
[s, r] = await post("/api/save", { ...dev1, save: "{}", secs: 10 });
check(!r.ok && r.error === "older", "a much shorter save cannot overwrite the cloud by accident");
[s, r] = await post("/api/load", dev1);
check(r.ok && r.secs === 900, "load returns the latest save");
[s, r] = await post("/api/save", { id: dev1.id, token: rid(), save: "{}", secs: 5000 });
check(s === 403, "save needs the token");
const fr = { id: rid(), token: rid() };
const frName = "Melih" + num;
[s, r] = await post("/api/register", { ...fr, name: frName, pass: "melih123", save: "{}" });
check(r.ok, "second account");
[s, r] = await post("/api/rename", { ...fr, name: uname });
check(!r.ok, "cannot rename onto a taken name");

// ---- friends, presence, invites
[s, r] = await post("/api/friends/add", { ...dev1, name: frName });
check(r.ok && r.name === frName, "friend added");
[s, r] = await post("/api/friends/add", { ...dev1, name: "Yokboyle" + num });
check(!r.ok, "unknown friend refused");
await post("/api/presence", { ...fr, state: "lobby", room: "ABCD" });
[s, r] = await post("/api/friends", dev1);
check(r.ok && r.friends.length === 1 && r.friends[0].online && r.friends[0].state === "lobby" && r.friends[0].room === "ABCD",
  "friend shows online, in a lobby");
[s, r] = await post("/api/friends", fr);
check(r.ok && r.friends[0].name === uname && !r.friends[0].online, "friendship is mutual; offline shows as offline");
[s, r] = await post("/api/invite", { ...dev1, name: frName, room: "WXYZ" });
check(r.ok, "invite sent");
[s, r] = await post("/api/presence", { ...fr, state: "menu" });
check(r.ok && r.invites.length === 1 && r.invites[0].from === uname && r.invites[0].room === "WXYZ", "invite arrives with the heartbeat");
[s, r] = await post("/api/presence", { ...fr, state: "menu" });
check(r.invites.length === 0, "invite delivered once");

// ---- rooms
const [cs, cr] = await post("/api/room", {});
check(cs === 200 && /^[A-Z0-9]{4}$/.test(cr.code), "room created: " + cr.code);
function client(name, hero, extra = "") {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/api/room/${cr.code}/ws?id=${rid()}&name=${encodeURIComponent(name)}&hero=${hero}${extra}`);
  const c = { ws, msgs: [], slot: 0 };
  ws.addEventListener("message", (e) => {
    const m = JSON.parse(e.data);
    c.msgs.push(m);
    if (m.t === "you") c.slot = m.s;
  });
  c.open = new Promise((res) => ws.addEventListener("open", res));
  c.send = (m) => ws.send(JSON.stringify(m));
  c.clear = () => { c.msgs = []; };
  c.wait = async (pred, ms = 3000) => {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) {
      const m = c.msgs.find(pred);
      if (m) return m;
      await new Promise((r) => setTimeout(r, 20));
    }
    return null;
  };
  return c;
}
const names = ["Atakan", "Melih", "Elif", "Kerem", "Hilal", "Zeynep"];
const P = [];
for (const [i, n] of names.entries()) {
  const c = client(n, ["alp", "sena", "kerem", "ayla", "alp", "sena"][i]);
  await c.open;
  await c.wait((m) => m.t === "you");
  P.push(c);
}
check(P.every((c, i) => c.slot === i + 1), "room slots in joining order");
const room6 = await P[5].wait((m) => m.t === "room" && m.players.length === 6);
check(room6 && room6.host === 1, "six players in the lobby, the first is host");
const bad = client("ssjjsjs", "alp");
await bad.open;
const rb6 = await P[0].wait((m) => m.t === "room" && m.players.some((x) => x.name === "Komutan"));
check(!!rb6, "a bad name is replaced in the room");
bad.ws.close();
await P[0].wait((m) => m.t === "room" && m.players.length === 6 && !m.players.some((x) => x.name === "Komutan"));
P[1].send({ t: "chat", m: "selam amk hazır mısınız" });
const ch = await P[4].wait((m) => m.t === "chat");
check(ch && ch.name === "Melih" && ch.m === "selam *** hazır mısınız", "chat reaches everyone, cleaned: " + (ch && ch.m));
P[1].send({ t: "start", level: 3, lives: 20 });
check(!(await P[0].wait((m) => m.t === "start", 400)), "only the host can start");
P[0].send({ t: "start", level: 3, lives: 20 });
const st = await P[5].wait((m) => m.t === "start");
check(st && st.level === 3 && st.max === 120 && st.lives === 120 && st.players.length === 6 && st.players[5].s === 6,
  "start: six maps, shared castle 6 x 20 lives");
// someone joins the running battle: waits in the lobby, can watch
const late = client("Ömer", "kerem");
await late.open;
const lr = await late.wait((m) => m.t === "room" && m.started);
check(lr && lr.players.find((x) => x.name === "Ömer").st === "lobby", "a latecomer waits in the lobby");
P[0].send({ t: "snap", d: { g: 120, e: [[1, "brigand", 100, 200]] } });
const sn = await P[1].wait((m) => m.t === "snap");
check(sn && sn.s === 1 && sn.d.g === 120, "map snapshot relayed");
check(!(await P[0].wait((m) => m.t === "snap", 300)), "snapshot not echoed to the sender");
check(!(await late.wait((m) => m.t === "snap", 300)), "the lobby gets no snapshots");
late.send({ t: "watch", on: true });
const wi = await late.wait((m) => m.t === "watch");
check(wi && wi.players.length === 6 && wi.level === 3, "watching: the battle's info arrives");
check(!!(await late.wait((m) => m.t === "snap" && m.s === 1)), "watching: last snapshots arrive at once");
// waves: the first ask wins, the others are told
P[2].send({ t: "wave", n: 1 });
P[3].send({ t: "wave", n: 1 });
const w1 = await P[5].wait((m) => m.t === "wave" && m.n === 1);
check(w1 && (w1.by === 3 || w1.by === 4) && w1.early === false, "wave 1 starts for everyone once");
await new Promise((r) => setTimeout(r, 200));
check(P[5].msgs.filter((m) => m.t === "wave").length === 1, "a second ask for the same wave is ignored");
P[4].send({ t: "wave", n: 2, early: true });
const w2 = await P[0].wait((m) => m.t === "wave" && m.n === 2);
check(w2 && w2.early && w2.name === "Hilal", "an early wave says who called it");
check(!!(await late.wait((m) => m.t === "wave" && m.n === 2)), "watchers see the waves too");
P[0].send({ t: "gold", to: 2, a: 150 });
const g = await P[1].wait((m) => m.t === "gold");
check(g && g.from === 1 && g.to === 2 && g.a === 150, "gold sent to player 2");
P[1].send({ t: "ask", to: 1, a: 100 });
const ak = await P[0].wait((m) => m.t === "ask" && m.from === 2 && m.a === 100); if (!ak) console.log(JSON.stringify(P[0].msgs.slice(-6)));
check(!!ak, "gold request reaches player 1");
P[1].send({ t: "spell", to: 6, id: "bolt", p: [400, 300] });
const sp = await P[5].wait((m) => m.t === "spell");
check(sp && sp.from === 2 && sp.to === 6 && sp.id === "bolt" && sp.p[0] === 400, "spell gifted onto player 6's map");
check(!!(await P[3].wait((m) => m.t === "spell" && m.to === 6)), "everyone hears about the gift");
P[1].send({ t: "leak", a: 15 });
const lv = await P[0].wait((m) => m.t === "lives");
check(lv && lv.lives === 105 && lv.gates[1] === 15, "leak through gate 2 costs the shared castle");
P[1].send({ t: "leak", a: 6 });
const wl = await P[0].wait((m) => m.t === "wall");
check(wl && wl.s === 2 && wl.name === "Melih", "gate 2 wall falls after 20 leaks");
for (let i = 0; i < 5; i++) P[i].send({ t: "done" });
check(!(await P[0].wait((m) => m.t === "end", 400)), "no end until every map is clear");
P[5].send({ t: "done" });
const en = await P[0].wait((m) => m.t === "end");
check(en && en.won === true && en.lives === 99, "all six maps clear: won with 99 lives");
check(!!(await late.wait((m) => m.t === "end")), "the watcher sees the end");
const r0 = await P[0].wait((m) => m.t === "room" && !m.started && m.of === 6);
check(r0 && r0.back === 0, "after the battle: 0/6 back in the lobby");
for (let i = 0; i < 4; i++) P[i].send({ t: "back" });
const r4 = await P[0].wait((m) => m.t === "room" && m.back === 4);
check(r4 && r4.of === 6, "4/6 back in the lobby");
// a new battle starts with those in the lobby (4 + the latecomer, who watched and came back)
late.send({ t: "back" });
await P[0].wait((m) => m.t === "room" && m.players.filter((x) => x.st === "lobby").length === 5);
for (const c of P) c.clear();
P[0].send({ t: "start", level: 1, lives: 2 });
const st2 = await P[1].wait((m) => m.t === "start" && m.level === 1);
check(st2 && st2.players.length === 5 && st2.max === 10, "second battle: the 5 in the lobby play");
check(!(await P[5].wait((m) => m.t === "start", 300)), "the one still on the end screen is not pulled in");
for (let i = 0; i < 4; i++) P[i].send({ t: "leak", a: 3 });
const lost = await P[1].wait((m) => m.t === "end" && m.won === false);
check(!!lost, "castle falls at 0 lives: lost");
for (const c of P) c.ws.close();
late.ws.close();
const nf = await (async () => { const ws = new WebSocket(`${BASE.replace("http", "ws")}/api/room/ZZZZ/ws?id=${rid()}&name=x`); const msgs = []; ws.addEventListener("message", (e) => msgs.push(JSON.parse(e.data))); await new Promise((r) => setTimeout(r, 800)); return msgs; })();
check(nf.some((m) => m.t === "err"), "unknown room is refused");
const page = await fetch(BASE + "/");
check(page.status === 200 || page.status === 404, "static route answers");
console.log(`SERVER ${checks} checks, ${fails} failed`);
process.exit(fails ? 1 : 0);
