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

/* ---------------- durum ---------------- */
const S = {
  phase: 'baslangic', phaseEnd: 0, video: null, played: [],
  quiz: null, answered: new Set(), correct: [],
  vote: null, votes: {}, voters: new Set(), forced: null,
  crashQ: [], current: null, crashEnd: 0,
  gifters: {}, points: {}, lastGift: {}, likes: 0, likeNext: CFG.begeniHedefi, viewers: 0,
  greet: [], faqLast: {}
};
const top = (o) => Object.entries(o).sort((a, b) => b[1] - a[1]).slice(0, 5);
function pushState() {
  send({ type: 'state', phase: S.phase, left: Math.max(0, Math.ceil((S.phaseEnd - Date.now()) / 1000)),
    video: S.video && { id: S.video.id, baslik: S.video.baslik, dosya: S.video.dosya },
    quiz: S.quiz && { soru: S.quiz.soru, secenek: S.quiz.secenek, dogru: S.phase === 'cevap' ? S.quiz.dogru : null, aciklama: S.phase === 'cevap' ? S.quiz.aciklama : null, kazananlar: S.correct.slice(0, 5), toplam: S.answered.size },
    vote: S.vote && { secenek: S.vote.map(v => v.baslik), oy: S.vote.map((_, i) => S.votes[i + 1] || 0), zorla: S.forced },
    crashQ: S.crashQ.slice(0, 5).map(q => ({ user: q.user, speed: q.speed })), current: S.current,
    gifters: top(S.gifters), points: top(S.points), likes: S.likes, likeNext: S.likeNext, likeGoal: CFG.begeniHedefi, viewers: S.viewers, gifts: CFG.hediyeHizlari });
}
const setPhase = (p, sec) => { S.phase = p; S.phaseEnd = Date.now() + sec * 1000; pushState(); };

/* ---------------- şov akışı ---------------- */
function startVideo(v) {
  S.video = v; S.played.push(v.id); if (S.played.length > VIDEOS.length - 1) S.played = S.played.slice(-Math.max(1, VIDEOS.length - 2));
  S.quiz = null; S.vote = null; S.forced = null;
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
function startCrashBreak() { setPhase('carpisma', 0); say('Çarpışma arası! Hediye gönderenlerin sırası geldi.', false); nextCrash(); }
function nextCrash() {
  if (!S.crashQ.length) { S.current = null; return startVote(); }
  const q = S.crashQ.shift(); S.current = q; delete S.lastGift[q.user];
  S.crashEnd = Date.now() + CFG.carpismaSuresiSn * 1000; S.phaseEnd = S.crashEnd;
  send({ type: 'crash', user: q.user, speed: q.speed }); log('💥', q.user, q.speed); pushState();
}
function startVote() {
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
  const name = clean(user), speed = speedFor(coins);
  S.gifters[name] = (S.gifters[name] || 0) + coins;
  const item = { user: name, speed, until: Date.now() + CFG.hizDegistirmeSn * 1000 };
  S.crashQ.push(item); S.lastGift[name] = item;
  if (S.phase === 'oylama' && coins >= CFG.oylamaKazandiranJeton) {   // büyük hediye oylamayı kazanır
    S.forced = { user: name, no: 0 };
    say(`Vay! ${name}, büyük hediye! Sıradaki videoyu sen seçiyorsun: 1, 2 ya da 3 yaz.`);
  } else if (S.phase === 'carpisma') say(`Teşekkürler ${name}! ${speed} kilometre ile sıraya eklendin. Hızı değiştirmek için yoruma yaz.`);
  else say(`Teşekkürler ${name}! ${speed} kilometrelik çarpışman, video bitince oynanacak. İstersen yoruma kendi hızını yaz.`);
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
  // 3) Hediye gönderenin hız seçimi (hangi videoda olursak olalım)
  const num = t.match(/\d[\d.]*/), item = S.lastGift[name];
  if (num && item && Date.now() < item.until && S.crashQ.includes(item)) { const raw = parseInt(num[0].replace(/\./g, ''), 10); item.speed = clampV(raw);
    const where = S.phase === 'carpisma' ? 'birazdan' : 'video bitince';
    say(`${name}, hızın ${item.speed} kilometre oldu${raw > CFG.maxHiz ? ' (en fazla ' + CFG.maxHiz + ')' : ''}! ${item.speed > 300 ? 'Hayali hız! ' : ''}Çarpışman ${where}.`); pushState(); return; }
  if (num && !item && Number(num[0]) > 3) return faq(name, '__hiz', 'kendi hızınla çarpıştırmak için önce hediye gönder, sonra yoruma hızı yaz.');
  // 4) Sık sorulan sorular
  for (const f of CFG.sss) if (f.anahtar.some(k => L.includes(k))) return faq(name, f.cevap, f.cevap);
}
function faq(name, key, text) { const now = Date.now(); if (!S.faqLast[key] || now - S.faqLast[key] > CFG.sssTekrarSn * 1000) { S.faqLast[key] = now; say(`${name}, ${text}`); } }
function onJoin(user) { const n = clean(user); if (!S.greet.includes(n)) S.greet.push(n); }
setInterval(() => { if (!S.greet.length || S.phase === 'soru') return; const n = S.greet.splice(0, 4); say(`Hoş geldin ${n.join(', ')}! ${pick(CFG.hosgeldinEki)}`); }, CFG.hosgeldinAraligiSn * 1000);
function onFollow(u) { say(`Takip ettiğin için teşekkürler ${clean(u)}!`); }
function onShare(u) { say(`Paylaştığın için sağ ol ${clean(u)}!`); }
function onLike(total) { S.likes = total; if (S.likes >= S.likeNext) { S.likeNext += CFG.begeniHedefi; const v = pick([50, 75, 100, 150]);
  S.crashQ.push({ user: 'BEĞENİ HEDEFİ', speed: v, until: 0 }); say(`Beğeni hedefi tamam! Hepinize ${v} kilometrelik bedava bir çarpışma geliyor.`); } pushState(); }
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
  else if (r < 0.15) { onGift(n, pick([1, 5, 10, 30, 99]), 'Gül'); setTimeout(() => onChat(n, pick(['999', '200', '75'])), 1500); }
  else if (r < 0.35) onChat(n, pick(['nasıl oluyor', 'gerçek mi', 'selam', 'süper'])); else if (r < 0.55) onJoin(n); else onLike(S.likes + 90); }, 2500); }

server.listen(CFG.port, () => {
  log(`Şov ekranı:   http://localhost:${CFG.port}/sov.html`); log(`Test paneli:  http://localhost:${CFG.port}/panel.html`);
  log(`Videolar: ${VIDEOS.map(v => v.id).join(', ') || 'YOK! videolar/ klasörüne mp4 dosyalarını koyun.'}`);
  if (!VIDEOS.length) return;
  setTimeout(() => startVideo(VIDEOS[0]), 3000);
  if (TEST) log('TEST MODU: TikTok\'a bağlanılmıyor.'); else if (!CFG.tiktokKullaniciAdi) log('config.json → "tiktokKullaniciAdi" boş!'); else connectTikTok();
});
