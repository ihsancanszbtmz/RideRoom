// Admin panel tests against a running `wrangler dev`. The admin account is named in
// server/.dev.vars (ADMINS = "ihsan,kale yoneticisi"); ADMIN_NAME / ADMIN_PASS choose it.
const B = "http://127.0.0.1:8787";
const post = async (p, b) => (await fetch(B + p, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(b) })).json();
let fails = 0; const ok = (c, m) => { console.log((c ? "  ok   " : "  FAIL ") + m); if (!c) fails++; };
const rid = () => Math.random().toString(36).slice(2, 14).padEnd(12, "x");
const mk = async (name, pass) => {
  const id = rid(), token = rid() + rid();
  let r = await post("/api/register", { id, token, name, pass, save: JSON.stringify({ stars: { "1": 3 }, owned: { archer_dmg: true }, player_name: name }), secs: 100 });
  if (!r.ok) { r = await post("/api/login", { name, pass }); return { id: r.id, token: r.token, r }; }
  return { id, token, r };
};
const ADMIN = process.env.ADMIN_NAME ?? "Kale Yoneticisi", APASS = process.env.ADMIN_PASS ?? "test-yonetici-1";
const admin = await mk(ADMIN, APASS);
const ahmet = await mk("Ahmet Kaya" + Math.floor(Math.random() * 90 + 10), "sifre123");
const l = await post("/api/login", { name: ADMIN, pass: APASS });
ok(l.admin === true, "the admin account logs in as admin");
const l2 = await post("/api/login", { name: ahmet.r.name ?? "x", pass: "sifre123" });
ok(!l2.admin, "a normal player is not admin");
let r = await post("/api/admin/players", { id: ahmet.id, token: ahmet.token });
ok(r.ok === false, "a normal player cannot list players");
r = await post("/api/admin/players", { id: l.id, token: l.token });
ok(r.ok && r.players.length >= 2, "admin lists players (" + (r.players?.length) + ")");
r = await post("/api/admin/player", { id: l.id, token: l.token, target: ahmet.id });
ok(r.ok && r.player.save.includes("archer_dmg"), "admin reads a player's save");
const newName = "Ahmet Yıldız" + Math.floor(Math.random() * 90 + 10);
r = await post("/api/admin/edit", { id: l.id, token: l.token, target: ahmet.id, name: newName, save: JSON.stringify({ stars: { "1": 2 }, owned: {}, player_name: newName }), stars: 2, level: 1, note: "Yıldız geliştirmelerin sıfırlandı." });
ok(r.ok && r.changed, "admin edits name and save");
r = await post("/api/save", { id: ahmet.id, token: ahmet.token, save: "{}", secs: 99999 });
ok(r.error === "forced", "the player's old device cannot overwrite the edit");
r = await post("/api/load", { id: ahmet.id, token: ahmet.token });
ok(r.forced && r.name === newName && r.notice.includes(newName) && r.save.includes('"1":2'), "the player gets the new name, save and notice: " + r.notice);
await post("/api/notice-ack", { id: ahmet.id, token: ahmet.token });
r = await post("/api/load", { id: ahmet.id, token: ahmet.token });
ok(!r.forced && r.notice === "", "the notice is cleared after it is seen");
r = await post("/api/save", { id: ahmet.id, token: ahmet.token, save: "{}", secs: 99999 });
ok(r.ok, "saving works again");
r = await post("/api/admin/edit", { id: l.id, token: l.token, target: ahmet.id, name: "amk" });
ok(!r.ok, "admin rename still filters bad names");
console.log("ADMIN " + (fails ? fails + " failed" : "all ok"));
