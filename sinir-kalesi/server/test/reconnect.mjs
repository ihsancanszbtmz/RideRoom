// Lost connections in a co-op battle: everyone pauses, the one who drops can
// come back where they were, or the others vote to go on without them.
// Local dev server only (it creates rooms and players): node test/reconnect.mjs
const BASE = process.env.BASE ?? "http://127.0.0.1:8787";
let checks = 0, fails = 0;
function check(ok, msg) {
  checks++;
  if (!ok) fails++;
  console.log((ok ? "ok   " : "FAIL ") + msg);
}
const rid = () => Math.random().toString(36).slice(2, 12) + Math.random().toString(36).slice(2, 8);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const code = (await (await fetch(BASE + "/api/room", { method: "POST", body: "{}" })).json()).code;

function client(name, id = rid()) {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/api/room/${code}/ws?id=${id}&name=${encodeURIComponent(name)}&hero=alp`);
  const c = { ws, id, name, msgs: [], slot: 0 };
  ws.addEventListener("message", (e) => {
    const m = JSON.parse(e.data);
    c.msgs.push(m);
    if (m.t === "you") c.slot = m.s;
  });
  c.open = new Promise((res) => ws.addEventListener("open", res));
  c.send = (m) => ws.readyState === 1 && ws.send(JSON.stringify(m));
  c.clear = () => { c.msgs = []; };
  c.wait = async (pred, ms = 3000) => {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) {
      const m = c.msgs.find(pred);
      if (m) return m;
      await sleep(20);
    }
    return null;
  };
  // keep the room hearing from me, as the game does in battle
  c.beat = setInterval(() => c.send({ t: "ping" }), 1500);
  c.close = () => { clearInterval(c.beat); c.ws.close(); };
  return c;
}

const A = client("Atakan"), B = client("Melih"), C = client("İhsan");
for (const c of [A, B, C]) { await c.open; await c.wait((m) => m.t === "you"); }
A.send({ t: "start", level: 1, lives: 20 });
check(!!(await C.wait((m) => m.t === "start")), "three players start a battle");
A.send({ t: "wave", n: 1 });
await C.wait((m) => m.t === "wave" && m.n === 1);

// 1) İhsan drops and comes back before any vote: paused, then resumed where he was
const cid = C.id;
C.close();
const p1 = await A.wait((m) => m.t === "pause", 4000);
check(p1 && p1.lost.length === 1 && p1.lost[0].name === "İhsan" && !p1.lost[0].vote, "a dropped player pauses everyone");
check(!!(await B.wait((m) => m.t === "pause")), "the other player is paused too");
A.send({ t: "wave", n: 2 });   // the room moved on a little before the pause reached everyone
await sleep(300);
let C2 = client("İhsan", cid);
await C2.open;
const rj = await C2.wait((m) => m.t === "rejoin");
check(rj && rj.wave === 2 && rj.players.length === 3, "coming back: the battle as it is now (wave 2)");
check(!!(await A.wait((m) => m.t === "resume", 4000)), "everyone goes on once he is back");
check(!!(await B.wait((m) => m.t === "back_in" && m.name === "İhsan")), "the others are told he is back");

// 2) he drops again and stays away: a vote after 10 s, half of the others is enough
A.clear(); B.clear();
C2.close();
await A.wait((m) => m.t === "pause", 4000);
check(!(await A.wait((m) => m.t === "pause" && m.lost[0].vote, 6000)), "no vote in the first seconds");
const pv = await A.wait((m) => m.t === "pause" && m.lost[0].vote, 9000);
check(pv && pv.lost[0].need === 1, "after 10 s the vote opens: 1 of the 2 others is enough");
A.send({ t: "kick", to: pv.lost[0].s, yes: true });
const dr = await B.wait((m) => m.t === "dropped");
check(dr && dr.name === "İhsan", "voted out: the battle goes on without him");
check(!!(await B.wait((m) => m.t === "resume")), "and resumes");
const C3 = client("İhsan", cid);
await C3.open;
check(!!(await C3.wait((m) => m.t === "kicked")), "when he comes back he is told he left the room");

// 3) the others finish: the battle ends as a win without him
A.send({ t: "done" });
check(!(await A.wait((m) => m.t === "end", 500)), "not over while one map is still fighting");
B.send({ t: "done" });
const en = await A.wait((m) => m.t === "end");
check(en && en.won, "both maps clear: won");

// 4) a cleared map may take its stars and leave early
for (const c of [A, B]) { c.clear(); c.send({ t: "back" }); }
await A.wait((m) => m.t === "room" && m.players.filter((x) => x.st === "lobby").length === 2);
A.send({ t: "start", level: 1, lives: 20 });
await B.wait((m) => m.t === "start");
B.send({ t: "done" });
B.send({ t: "quit" });
check(!!(await A.wait((m) => m.t === "quit" && m.name === "Melih")), "a player with a clear map leaves with his stars");
const rq = await A.wait((m) => m.t === "room" && m.players.some((x) => x.name === "Melih" && x.st === "result"));
check(!!rq, "he is on the end screen, not in the battle");
A.close(); B.close(); C3.close();
console.log(`RECONNECT ${checks} checks, ${fails} failed`);
process.exit(fails ? 1 : 0);
