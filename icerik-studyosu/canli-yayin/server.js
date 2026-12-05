// Biliyor muydun? – TikTok canlı BİLGİ ŞOVU botu
// Akış: VİDEO → BİLGİ YARIŞMASI → (varsa) ÇARPIŞMA ARASI → OYLAMA → VİDEO …
// Çalıştırma:  npm start  (gerçek yayın)  ·  npm run test  (TikTok'suz, panelden deneme)  ·  npm run sim (otomatik sahte izleyiciler)
// Ekranlar:    http://localhost:8080/sov.html (yayına eklenecek)  ·  http://localhost:8080/panel.html (test/yönetim)
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';

const DIR = path.dirname(fileURLToPath(import.meta.url));
const CFG = JSON.parse(fs.readFileSync(path.join(DIR, 'config.json'), 'utf8'));
const QZ = JSON.parse(fs.readFileSync(path.join(DIR, 'sorular.json'), 'utf8'));
const TEST = process.argv.includes('--test'), SIM = process.argv.includes('--sim');
const log = (...a) => console.log(new Date().toLocaleTimeString('tr-TR'), ...a);
const VIDEOS = CFG.videolar.filter(v => fs.existsSync(path.join(DIR, 'videolar', v.dosya)) || TEST);

/* ---------------- HTTP ---------------- */
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.json': 'application/json', '.glb': 'model/gltf-binary', '.png': 'image/png', '.jpg': 'image/jpeg', '.mp4': 'video/mp4' };
const server = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p === '/') p = '/panel.html';
  const f = path.join(DIR, path.normalize(p).replace(/^(\.\.[\/\\])+/, ''));
  if (!f.startsWith(DIR) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); return res.end('yok'); }
  const size = fs.statSync(f).size, type = MIME[path.extname(f)] || 'application/octet-stream', range = req.headers.range;
  if (range && type === 'video/mp4') {                           // video sarma/oynatma için parça parça gönderim
    const [a, b] = range.replace('bytes=', '').split('-'); const s = parseInt(a, 10), e = b ? parseInt(b, 10) : size - 1;
    res.writeHead(206, { 'Content-Range': `bytes ${s}-${e}/${size}`, 'Accept-Ranges': 'bytes', 'Content-Length': e - s + 1, 'Content-Type': type });
    return fs.createReadStream(f, { start: s, end: e }).pipe(res);
  }
  res.writeHead(200, { 'Content-Type': type, 'Content-Length': size, 'Accept-Ranges': 'bytes', 'Cache-Control': 'no-cache' });
  fs.createReadStream(f).pipe(res);
});
const wss = new WebSocketServer({ server });
const send = (msg) => { const s = JSON.stringify(msg); wss.clients.forEach(c => c.readyState === 1 && c.send(s)); };

/* ---------------- yardımcılar ---------------- */
const low = (t) => String(t || '').toLocaleLowerCase('tr-TR');
const bad = (t) => CFG.yasakliKelimeler.some(w => low(t).includes(w));
const clean = (n) => { n = String(n || 'izleyici').replace(/[<>]/g, '').slice(0, 24); return bad(n) ? 'bir izleyici' : n; };
const say = (text, speak = true) => { send({ type: 'say', text, speak: speak && CFG.sesliYanit }); log('🗣', text); };
const speedFor = (c) => { let v = CFG.hediyeHizlari[0][1]; for (const [min, sp] of CFG.hediyeHizlari) if (c >= min) v = sp; return v; };
const clampV = (v) => Math.max(CFG.minHiz, Math.min(CFG.maxHiz, Math.round(v)));
const pick = (a) => a[Math.floor(Math.random() * a.length)];


/* ---------------- deney hesapları (fizik) ---------------- */
const fmt = (x, d = 0) => Number(x).toLocaleString('tr-TR', { maximumFractionDigits: d, minimumFractionDigits: d });
function deneySonuc(vid, val) {
  if (vid === 'asansor') { const nom = 2, trip = 2.3, h = val * val / 19.62, kat = Math.max(1, Math.round(h / 3));
    const stop = (trip * trip) / (2 * 0.6 * 9.81);
    const yol = h >= 6 ? `yaklaşık ${fmt(h)} metre, yani ${kat} kat` : `yaklaşık ${fmt(h, 1)} metre`;
    return { nom, trip, h, stop, metin: val <= trip ? `${fmt(val)} m/s normal bir asansör hızı, regülatör karışmaz.`
      : `${fmt(val)} m/s'ye ulaşmak için kabinin ${yol} serbest düşmesi gerekir. Ama regülatör normal hızın biraz üstünde kilitler ve fren takozları kabini kısa mesafede durdurur. ${val >= 5 ? 'O hıza hiç ulaşamaz!' : ''}`.trim() }; }
  if (vid === 'kart') { const ok = val <= 4, weak = val > 4 && val <= 10, rel = Math.min(100, 100 * Math.pow(1 / Math.max(val, 0.5), 3) * 8);
    return { ok, weak, rel, metin: ok ? `${fmt(val)} santim: okunur! Ödeme terminalleri kartı genelde birkaç santim yakında okur.`
      : weak ? `${fmt(val)} santim: sınırda. Manyetik alan mesafeyle çok hızlı zayıflar, büyük ihtimalle okunmaz.`
      : `${fmt(val)} santim: okunmaz! Alan, mesafe iki katına çıkınca yaklaşık sekizde birine düşer.` }; }
  if (vid === 'abs') { const v = val / 3.6, dAbs = v * v / (2 * 0.55 * 9.81), dReact = v * 1.0;
    return { dAbs, dReact, metin: `Islak yolda ${fmt(val)} km/h: ABS'li motor yaklaşık ${fmt(dAbs)} metrede durur, tepki mesafesiyle toplam ${fmt(dAbs + dReact)} metre. ABS'siz sert frende ön teker kilitlenir ve motor devrilir.` }; }
  if (vid === 'radar') { const df = 2 * (val / 3.6) / 3e8 * 24e9, over = val > 50;
    return { df, over, metin: `${fmt(val)} km/h: radar dönen dalgada yaklaşık ${fmt(df)} hertz fark ölçer. ${over ? `Şehir içi 50 sınırını ${fmt(val - 50)} km/h aştın, radar yakalar!` : 'Şehir içi 50 sınırının altındasın, sorun yok.'}` }; }
  if (vid === 'carpisma') { const h = (val / 3.6) ** 2 / 19.62; return { h, metin: `${fmt(val)} km/h ile çarpmak yaklaşık ${fmt(h)} metreden düşmek gibi${val > 300 ? '. Bu hayali bir hız!' : '.'}` }; }
  return { metin: '' };
}
const DN = CFG.deneyler;
const vidNo = (id) => VIDEOS.findIndex(v => v.id === id) + 1;
function welcomeText(names) {
  const v = S.video && DN[S.video.id];
  const cmd = v ? `Yoruma ${v.komut} ${v.ornek} yaz, ${v.kisa}` : 'Ekrandaki komutu yaz';
  return `Hoş geldin ${names.join(', ')}! ${S.video ? 'Şu an ' + S.video.baslik.replace(/\?$/, '') + ' videosu. ' : ''}${cmd} Video bitince adınla oynatırız. Hediye atıp VİDEO ve numara yazarsan istediğin video sıradaki olur.`;
}

/* ---------------- durum ---------------- */
const S = {
  phase: 'baslangic', phaseEnd: 0, video: null, played: [],
  quiz: null, answered: new Set(), correct: [],
  vote: null, votes: {}, voters: new Set(), forced: null,
  crashQ: [], current: null, crashEnd: 0, nextPick: null, lastDeney: {},
  gifters: {}, points: {}, lastGift: {}, likes: 0, likeNext: CFG.begeniHedefi, viewers: 0,
  greet: [], faqLast: {}
};
const top = (o) => Object.entries(o).sort((a, b) => b[1] - a[1]).slice(0, 5);
function pushState() {
  send({ type: 'state', phase: S.phase, left: Math.max(0, Math.ceil((S.phaseEnd - Date.now()) / 1000)),
    video: S.video && { id: S.video.id, baslik: S.video.baslik, dosya: S.video.dosya },
    quiz: S.quiz && { soru: S.quiz.soru, secenek: S.quiz.secenek, dogru: S.phase === 'cevap' ? S.quiz.dogru : null, aciklama: S.phase === 'cevap' ? S.quiz.aciklama : null, kazananlar: S.correct.slice(0, 5), toplam: S.answered.size },
    vote: S.vote && { secenek: S.vote.map(v => v.baslik), oy: S.vote.map((_, i) => S.votes[i + 1] || 0), zorla: S.forced },
    crashQ: S.crashQ.slice(0, 6).map(q => ({ user: q.user, vid: q.vid, val: q.val, prio: q.prio })), current: S.current,
    komut: S.video && DN[S.video.id] ? { ...DN[S.video.id], vid: S.video.id } : null, deneyler: DN,
    liste: VIDEOS.map((v, i) => ({ no: i + 1, id: v.id, etiket: DN[v.id]?.etiket || v.baslik, baslik: v.baslik })), nextPick: S.nextPick,
    gifters: top(S.gifters), points: top(S.points), likes: S.likes, likeNext: S.likeNext, likeGoal: CFG.begeniHedefi, viewers: S.viewers, gifts: CFG.hediyeHizlari });
}
const setPhase = (p, sec) => { S.phase = p; S.phaseEnd = Date.now() + sec * 1000; pushState(); };

/* ---------------- şov akışı ---------------- */
function startVideo(v) {
  S.video = v; S.played.push(v.id); if (S.played.length > VIDEOS.length - 1) S.played = S.played.slice(-Math.max(1, VIDEOS.length - 2));
  S.quiz = null; S.vote = null; S.forced = null; S.lastDeney = {};
  setPhase('video', v.sure + 5);                                 // video bitince sayfa 'video-bitti' der; gelmezse süre dolunca geçilir
  send({ type: 'play', dosya: v.dosya, baslik: v.baslik });
  say(`Şimdi: ${v.baslik}. Videodan sonra soru gelecek, dikkatli izle!`, false);
}
function startQuiz() {
  const set = QZ[S.video.id]; if (!set) return afterQuiz();
  S.quiz = pick(set.sorular); S.answered = new Set(); S.correct = [];
  setPhase('soru', CFG.soruSuresiSn);
  say(`Soru geldi! ${S.quiz.soru} Cevabını A, B ya da C diye yoruma yaz.`);
}
function revealQuiz() {
  setPhase('cevap', CFG.cevapGosterSn);
  const w = S.correct.slice(0, 3);
  say(`Doğru cevap ${S.quiz.dogru}! ${S.quiz.aciklama} ${w.length ? 'Tebrikler ' + w.join(', ') + '!' : 'Bu sefer bilen olmadı.'}`);
}
function afterQuiz() { if (S.crashQ.length) startCrashBreak(); else startVote(); }
function startCrashBreak() { S.breakLeft = CFG.deneyArasiMaks; setPhase('carpisma', 0); say('Deney arası! Yazdığınız deneyleri sırayla deniyoruz.', false); nextCrash(); }
function nextCrash() {
  if (!S.crashQ.length || S.breakLeft-- <= 0) { S.current = null; return startVote(); }
  const q = S.crashQ.shift(); S.current = q;
  const sonuc = deneySonuc(q.vid, q.val), dur = q.vid === 'carpisma' ? CFG.carpismaSuresiSn : CFG.deneySuresiSn;
  S.crashEnd = Date.now() + dur * 1000; S.phaseEnd = S.crashEnd;
  if (q.vid === 'carpisma') send({ type: 'crash', user: q.user, speed: q.val });
  send({ type: 'deney', user: q.user, vid: q.vid, val: q.val, sonuc, dur, def: DN[q.vid] });
  say(`${q.user}${q.prio ? ' (hediye)' : ''} soruyor: ${DN[q.vid].etiket}, ${q.val} ${DN[q.vid].birim}. ${sonuc.metin}`);
  log('🧪', q.user, q.vid, q.val); pushState();
}
function startVote() {
  if (S.nextPick) { const v = VIDEOS[S.nextPick.no - 1], u = S.nextPick.user; S.nextPick = null; say(`${u} hediyesiyle seçti: ${v.baslik}!`); return startVideo(v); }
  const pool = VIDEOS.filter(v => !S.played.slice(-2).includes(v.id)); const opts = [];
  while (opts.length < Math.min(3, pool.length)) { const v = pick(pool); if (!opts.includes(v)) opts.push(v); }
  S.vote = opts; S.votes = {}; S.voters = new Set(); S.forced = null;
  setPhase('oylama', CFG.oylamaSuresiSn);
  say(`Sıradaki videoyu sen seç! ${opts.map((v, i) => (i + 1) + ': ' + v.baslik).join('. ')}. Yoruma numarayı yaz.`);
}
function endVote() {
  let win;
  if (S.forced) win = S.vote[S.forced.no - 1];
  else { let best = 0; S.vote.forEach((v, i) => { const n = S.votes[i + 1] || 0; if (n > best) { best = n; win = v; } }); if (!win) win = pick(S.vote); }
  say(S.forced ? `${S.forced.user} hediyesiyle seçti: ${win.baslik}!` : `Oylama bitti! Kazanan: ${win.baslik}.`);
  startVideo(win);
}
setInterval(() => {
  const now = Date.now();
  if (S.phase === 'video' && now > S.phaseEnd) { startQuiz(); }
  else if (S.phase === 'soru' && now > S.phaseEnd) revealQuiz();
  else if (S.phase === 'cevap' && now > S.phaseEnd) afterQuiz();
  else if (S.phase === 'carpisma' && now > S.crashEnd) nextCrash();
  else if (S.phase === 'oylama' && now > S.phaseEnd) endVote();
  else if (['soru', 'oylama'].includes(S.phase)) pushState();
}, 500);

/* ---------------- izleyici olayları ---------------- */
function onGift(user, coins, giftName) {
  const name = clean(user);
  S.gifters[name] = (S.gifters[name] || 0) + coins;
  S.vip = S.vip || {}; S.vip[name] = Date.now() + 5 * 60000;            // 5 dk boyunca deneyleri öne geçer, VİDEO seçebilir
  const mine = S.crashQ.filter(q => q.user === name && !q.prio);
  mine.forEach(q => { q.prio = true; S.crashQ.splice(S.crashQ.indexOf(q), 1); }); S.crashQ.unshift(...mine);
  S.crashQ.sort((a, b) => (b.prio ? 1 : 0) - (a.prio ? 1 : 0));
  if (S.phase === 'oylama' && coins >= CFG.oylamaKazandiranJeton) { S.forced = { user: name, no: 0 }; say(`Vay! ${name}, büyük hediye! Sıradaki videoyu sen seçiyorsun: numarasını yaz.`); }
  else { const v = S.video && DN[S.video.id];
    say(mine.length ? `Teşekkürler ${name}! Deneyin sıranın en önüne geçti.` : `Teşekkürler ${name}! Şimdi ${v ? v.komut + ' ve bir sayı' : 'komutu'} yazarsan deneyin en önden oynar. VİDEO ve numara yazarsan sıradaki videoyu da sen seçersin.`); }
  pushState();
}
function onChat(user, text) {
  const name = clean(user); if (bad(text)) return;
  const t = String(text).trim(); send({ type: 'chat', user: name, text: t.slice(0, 80) });
  const L = low(t);
  // 1) Bilgi yarışması cevabı
  if (S.phase === 'soru') { const m = L.match(/^\s*([abc])\b/); if (m && !S.answered.has(name)) { S.answered.add(name);
    if (m[1].toUpperCase() === S.quiz.dogru) { S.correct.push(name); const p = Math.max(1, 4 - S.correct.length); S.points[name] = (S.points[name] || 0) + p; } pushState(); return; } }
  // 2) Oylama
  if (S.phase === 'oylama') { const m = L.match(/^\s*([123])\b/); if (m && Number(m[1]) <= S.vote.length) {
    if (S.forced && S.forced.user === name && !S.forced.no) { S.forced.no = Number(m[1]); say(`${name} seçti: ${S.vote[S.forced.no - 1].baslik}!`); S.phaseEnd = Date.now() + 1500; pushState(); return; }
    if (!S.voters.has(name)) { S.voters.add(name); S.votes[m[1]] = (S.votes[m[1]] || 0) + 1; pushState(); } return; } }
  // 3) VİDEO n → hediye gönderen sıradaki videoyu seçer
  const mv = L.match(/v[iİı]deo\s*(\d+)/i);
  if (mv) { const no = Number(mv[1]); if (no < 1 || no > VIDEOS.length) return;
    if (S.vip && S.vip[name] > Date.now()) { S.nextPick = { user: name, no }; say(`${name}, sıradaki video senin seçimin: ${VIDEOS[no - 1].baslik}!`); pushState(); }
    else faq(name, '__vid', 'sıradaki videoyu seçmek için önce hediye at, sonra VİDEO ve numarasını yaz. Hediyesiz oylamaya katılabilirsin!');
    return; }
  // 4) Deney komutu: HIZ 50 / MESAFE 8 / FREN 90 ya da sadece sayı (şu anki videonun deneyi)
  const num = t.match(/\d[\d.,]*/);
  if (num && S.video && DN[S.video.id] && !['soru', 'oylama'].includes(S.phase)) {
    const d = DN[S.video.id], raw = parseFloat(num[0].replace(/\./g, '').replace(',', '.')), val = Math.max(d.min, Math.min(d.max, Math.round(raw)));
    const vip = S.vip && S.vip[name] > Date.now(), last = S.lastDeney[name] || 0;
    if (!vip && Date.now() - last < CFG.kisiBasiBekleme * 1000) return faq(name, '__bekle', 'deneyin sırada, biraz bekle. Hediye atanın deneyi öne geçer!');
    const old = S.crashQ.find(q => q.user === name); if (old) S.crashQ.splice(S.crashQ.indexOf(old), 1);
    const item = { user: name, vid: S.video.id, val, prio: vip }; S.lastDeney[name] = Date.now();
    if (vip) { const i = S.crashQ.findIndex(q => !q.prio); S.crashQ.splice(i < 0 ? S.crashQ.length : i, 0, item); } else S.crashQ.push(item);
    const pos = S.crashQ.indexOf(item) + 1, when = S.phase === 'carpisma' ? 'birazdan' : 'video bitince';
    say(`${name}, ${d.komut.toLowerCase()} ${val} ${d.birim} sıraya alındı, ${pos}. sıradasın. ${when} görelim!${raw > d.max ? ' En fazla ' + d.max + '.' : ''}`);
    pushState(); return; }
  // 5) Sık sorulan sorular
  for (const f of CFG.sss) if (f.anahtar.some(k => L.includes(k))) return faq(name, f.cevap, f.cevap);
}
function faq(name, key, text) { const now = Date.now(); if (!S.faqLast[key] || now - S.faqLast[key] > CFG.sssTekrarSn * 1000) { S.faqLast[key] = now; say(`${name}, ${text}`); } }
function onJoin(user) { const n = clean(user); if (!S.greet.includes(n)) S.greet.push(n); }
setInterval(() => { if (!S.greet.length || S.phase === 'soru') return; const n = S.greet.splice(0, 3); say(welcomeText(n)); }, CFG.hosgeldinAraligiSn * 1000);
function onFollow(u) { say(`Takip ettiğin için teşekkürler ${clean(u)}!`); }
function onShare(u) { say(`Paylaştığın için sağ ol ${clean(u)}!`); }
function onLike(total) { S.likes = total; if (S.likes >= S.likeNext) { S.likeNext += CFG.begeniHedefi; const v = pick([50, 75, 100, 150]);
  S.crashQ.unshift({ user: 'BEĞENİ HEDEFİ', vid: 'carpisma', val: v, prio: true }); say(`Beğeni hedefi tamam! Hepinize ${v} kilometrelik bedava bir çarpışma geliyor.`); } pushState(); }
let ai = 0; setInterval(() => { if (S.phase === 'video') say(CFG.otomatikMesajlar[ai++ % CFG.otomatikMesajlar.length]); }, CFG.otomatikMesajDk * 60000);

/* ---------------- ekran ve panel mesajları ---------------- */
wss.on('connection', ws => { pushState(); ws.on('message', raw => { try { const m = JSON.parse(raw);
  if (m.type === 'video-bitti' && S.phase === 'video') startQuiz();
  if (m.type === 'test-gift') onGift(m.user, m.coins, m.gift); if (m.type === 'test-chat') onChat(m.user, m.text);
  if (m.type === 'test-join') onJoin(m.user); if (m.type === 'test-follow') onFollow(m.user); if (m.type === 'test-share') onShare(m.user);
  if (m.type === 'test-like') onLike(S.likes + (m.count || 50));
  if (m.type === 'atla') S.phaseEnd = 0, S.crashEnd = 0, (S.phase === 'video' && startQuiz());
} catch (e) { log('mesaj okunamadı', e.message); } }); });

/* ---------------- TikTok ---------------- */
async function connectTikTok() {
  const { TikTokLiveConnection, WebcastEvent, ControlEvent } = await import('tiktok-live-connector');
  const c = new TikTokLiveConnection(CFG.tiktokKullaniciAdi, { enableExtendedGiftInfo: true, processInitialData: false });
  const nm = d => d.user?.nickname || d.user?.uniqueId;
  c.on(WebcastEvent.CHAT, d => onChat(nm(d), d.comment));
  c.on(WebcastEvent.GIFT, d => { if (d.giftDetails?.giftType === 1 && !d.repeatEnd) return; const per = d.giftDetails?.diamondCount ?? d.extendedGiftInfo?.diamond_count ?? 1; onGift(nm(d), per * (d.repeatCount || 1), d.giftDetails?.giftName); });
  c.on(WebcastEvent.MEMBER, d => { onJoin(nm(d)); if (d.memberCount) S.viewers = d.memberCount; });
  c.on(WebcastEvent.LIKE, d => onLike(d.totalLikeCount || S.likes + (d.likeCount || 0)));
  c.on(WebcastEvent.FOLLOW, d => onFollow(nm(d))); c.on(WebcastEvent.SHARE, d => onShare(nm(d)));
  c.on(ControlEvent.DISCONNECTED, () => { log('Bağlantı koptu, 10 sn sonra yeniden…'); setTimeout(() => c.connect().catch(e => log(e.message)), 10000); });
  try { const st = await c.connect(); log('TikTok yayınına bağlanıldı. Oda:', st.roomId); }
  catch (e) { log('TikTok\'a bağlanılamadı:', e.message, '→ Yayın açık mı, kullanıcı adı doğru mu? 15 sn sonra tekrar.'); setTimeout(connectTikTok, 15000); }
}
if (SIM) { const N = ['Ali', 'Zeynep', 'MotorcuMert', 'Ayşe_34', 'Kaan', 'Elif', 'Burak']; setInterval(() => { const n = pick(N), r = Math.random();
  if (S.phase === 'soru' && r < 0.6) onChat(n, pick(['A', 'B', 'C', 'b', 'B bence']));
  else if (S.phase === 'oylama' && r < 0.6) onChat(n, pick(['1', '2', '3']));
  else if (r < 0.12) { onGift(n, pick([1, 5, 10, 30, 99]), 'Gül'); setTimeout(() => onChat(n, pick(['VİDEO 5', String(pick([8, 50, 120, 999]))])), 1500); }
  else if (r < 0.3) onChat(n, String(pick([3, 8, 20, 50, 90, 120, 999])));
  else if (r < 0.35) onChat(n, pick(['nasıl oluyor', 'gerçek mi', 'selam', 'süper'])); else if (r < 0.55) onJoin(n); else onLike(S.likes + 90); }, 2500); }

server.listen(CFG.port, () => {
  log(`Şov ekranı:   http://localhost:${CFG.port}/sov.html`); log(`Test paneli:  http://localhost:${CFG.port}/panel.html`);
  log(`Videolar: ${VIDEOS.map(v => v.id).join(', ') || 'YOK! videolar/ klasörüne mp4 dosyalarını koyun.'}`);
  if (!VIDEOS.length) return;
  setTimeout(() => startVideo(VIDEOS[0]), 3000);
  if (TEST) log('TEST MODU: TikTok\'a bağlanılmıyor.'); else if (!CFG.tiktokKullaniciAdi) log('config.json → "tiktokKullaniciAdi" boş!'); else connectTikTok();
});
