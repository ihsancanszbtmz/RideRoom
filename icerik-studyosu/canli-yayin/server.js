// Biliyor muydun? – TikTok canlı yayın botu (yayının "beyni")
// Çalıştırma:  npm start          → config.json'daki TikTok hesabına bağlanır
//              npm run test       → TikTok'a bağlanmadan test modu (panel.html ile olay taklidi)
// Ekranlar:    http://localhost:8080/overlay.html   (TikTok LIVE Studio / OBS'e eklenecek yayın ekranı)
//              http://localhost:8080/panel.html     (test ve yönetim paneli)
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';

const DIR = path.dirname(fileURLToPath(import.meta.url));
const CFG = JSON.parse(fs.readFileSync(path.join(DIR, 'config.json'), 'utf8'));
const TEST = process.argv.includes('--test');
const SIM = process.argv.includes('--sim');
const log = (...a) => console.log(new Date().toLocaleTimeString('tr-TR'), ...a);

/* ---------------- HTTP: dosyaları sun ---------------- */
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.json': 'application/json', '.glb': 'model/gltf-binary', '.png': 'image/png', '.jpg': 'image/jpeg' };
const server = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname); if (p === '/') p = '/panel.html';
  const f = path.join(DIR, path.normalize(p).replace(/^(\.\.[\/\\])+/, ''));
  if (!f.startsWith(DIR) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); return res.end('yok'); }
  res.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-cache' });
  fs.createReadStream(f).pipe(res);
});
const wss = new WebSocketServer({ server });
const send = (msg) => { const s = JSON.stringify(msg); wss.clients.forEach(c => c.readyState === 1 && c.send(s)); };

/* ---------------- durum ---------------- */
const S = { queue: [], leaders: {}, likes: 0, likeNext: CFG.begeniHedefi, lastGift: {}, greetBuf: [], faqLast: {}, viewers: 0, current: null };
const clean = (name) => {
  name = String(name || 'izleyici').replace(/[<>]/g, '').slice(0, 24);
  const low = name.toLocaleLowerCase('tr-TR');
  return CFG.yasakliKelimeler.some(w => low.includes(w)) ? 'bir izleyici' : name;
};
const bad = (text) => { const low = String(text).toLocaleLowerCase('tr-TR'); return CFG.yasakliKelimeler.some(w => low.includes(w)); };
const say = (text, speak = true) => { send({ type: 'say', text, speak: speak && CFG.sesliYanit }); log('🗣', text); };
const speedFor = (coins) => { let v = CFG.hediyeHizlari[0][1]; for (const [min, sp] of CFG.hediyeHizlari) if (coins >= min) v = sp; return v; };
const clampV = (v) => Math.max(CFG.minHiz, Math.min(CFG.maxHiz, Math.round(v)));
const pushState = () => send({ type: 'state', queue: S.queue.slice(0, 5).map(q => ({ user: q.user, speed: q.speed, wait: q.readyAt ? Math.max(0, Math.ceil((q.readyAt - Date.now()) / 1000)) : 0 })), leaders: Object.entries(S.leaders).sort((a, b) => b[1] - a[1]).slice(0, 5), likes: S.likes, likeNext: S.likeNext, likeGoal: CFG.begeniHedefi, viewers: S.viewers, gifts: CFG.hediyeHizlari });

/* ---------------- olay işleyiciler ---------------- */
function onGift(user, coins, giftName) {
  const name = clean(user);
  const speed = speedFor(coins);
  S.leaders[name] = (S.leaders[name] || 0) + coins;
  const item = { user: name, speed, coins, gift: giftName || 'hediye', editable: Date.now() + CFG.yorumlaHizSuresiSn * 1000, readyAt: Date.now() + CFG.hizSecimSn * 1000 };
  S.queue.push(item); S.lastGift[name] = item;
  say(`Teşekkürler ${name}! ${speed} kilometre ile çarpıyoruz. Hızı değiştirmek için ${CFG.hizSecimSn} saniye içinde yoruma yaz!`);
  pushState(); next();
}
function onChat(user, text) {
  const name = clean(user);
  if (bad(text)) return;                                   // uygunsuz yorumlar yok sayılır
  send({ type: 'chat', user: name, text: String(text).slice(0, 80) });
  const num = String(text).match(/-?\d[\d.]*/);
  const item = S.lastGift[name];
  if (num && item && Date.now() < item.editable && S.queue.includes(item)) {   // hediye gönderen kişi hız seçti
    const raw = parseInt(num[0].replace(/\./g, ''), 10); const v = clampV(raw);
    item.speed = v; say(`${name}, hızın ${v} kilometre olarak güncellendi${raw > CFG.maxHiz ? '. En fazla ' + CFG.maxHiz : ''}!`); pushState(); return;
  }
  if (num && S.current && S.current.user === name && Date.now() < busyUntil) { say(`${name}, araban zaten yolda! Bir sonraki hediyende hızı yazabilirsin.`, false); return; }
  if (num && !item) { const now = Date.now(); if (!S.faqLast.__hiz || now - S.faqLast.__hiz > 30000) { S.faqLast.__hiz = now; say(`${name}, kendi hızını seçmek için önce hediye gönder, sonra yoruma hızı yaz.`); } return; }
  const low = String(text).toLocaleLowerCase('tr-TR');
  for (const f of CFG.sss) {                               // sık sorulan sorular
    if (f.anahtar.some(k => low.includes(k))) { const now = Date.now(); if (!S.faqLast[f.cevap] || now - S.faqLast[f.cevap] > CFG.sssTekrarSn * 1000) { S.faqLast[f.cevap] = now; say(`${name}, ${f.cevap}`); } return; }
  }
}
function onJoin(user) { const n = clean(user); if (!S.greetBuf.includes(n)) S.greetBuf.push(n); }
setInterval(() => { if (!S.greetBuf.length) return; const names = S.greetBuf.splice(0, 4); say(`Hoş geldin ${names.join(', ')}! Hediye gönder, arabayı sen çarpıştır.`); }, CFG.hosgeldinAraligiSn * 1000);
function onFollow(user) { say(`Takip ettiğin için teşekkürler ${clean(user)}!`); }
function onShare(user) { say(`Paylaştığın için sağ ol ${clean(user)}!`); }
function onLike(total) {
  S.likes = total; if (S.likes >= S.likeNext) { S.likeNext += CFG.begeniHedefi; const v = [50, 75, 100, 150][Math.floor(Math.random() * 4)];
    S.queue.push({ user: 'BEĞENİ HEDEFİ', speed: v, coins: 0, gift: 'beğeni' }); say(`Beğeni hedefi tamam! Hepinize ${v} kilometrelik bir çarpışma hediye.`); next(); }
  pushState();
}
/* ---------------- çarpışma kuyruğu ---------------- */
let busyUntil = 0, lastCrash = Date.now();
function next() {
  if (Date.now() < busyUntil || !S.queue.length) return;
  if (S.queue[0].readyAt && Date.now() < S.queue[0].readyAt) return;
  const item = S.queue.shift(); S.current = item; delete S.lastGift[item.user];
  busyUntil = Date.now() + CFG.carpismaSuresiSn * 1000; lastCrash = Date.now();
  send({ type: 'crash', user: item.user, speed: item.speed, gift: item.gift }); log('💥', item.user, item.speed, 'km/h'); pushState();
}
setInterval(() => {
  if (S.queue.some(q => q.readyAt && q.readyAt > Date.now())) pushState();
  next();
  if (!S.queue.length && Date.now() > busyUntil && Date.now() - lastCrash > CFG.bostaDenemeSn * 1000) {  // boşta: deneme çarpışması
    S.queue.push({ user: 'DENEME', speed: [25, 50, 75, 100][Math.floor(Math.random() * 4)], coins: 0, gift: 'deneme' }); next();
  }
}, 1000);
let autoI = 0; setInterval(() => say(CFG.otomatikMesajlar[autoI++ % CFG.otomatikMesajlar.length]), CFG.otomatikMesajDk * 60000);

/* ---------------- panelden gelen test olayları ---------------- */
wss.on('connection', ws => { pushState(); ws.on('message', raw => { try { const m = JSON.parse(raw);
  if (m.type === 'test-gift') onGift(m.user, m.coins, m.gift); if (m.type === 'test-chat') onChat(m.user, m.text);
  if (m.type === 'test-join') onJoin(m.user); if (m.type === 'test-follow') onFollow(m.user); if (m.type === 'test-share') onShare(m.user);
  if (m.type === 'test-like') onLike(S.likes + (m.count || 50)); if (m.type === 'skip') { busyUntil = 0; next(); }
} catch (e) { log('panel mesajı okunamadı', e.message); } }); });

/* ---------------- TikTok bağlantısı ---------------- */
async function connectTikTok() {
  const { TikTokLiveConnection, WebcastEvent, ControlEvent } = await import('tiktok-live-connector');
  const conn = new TikTokLiveConnection(CFG.tiktokKullaniciAdi, { enableExtendedGiftInfo: true, processInitialData: false });
  conn.on(WebcastEvent.CHAT, d => onChat(d.user?.nickname || d.user?.uniqueId, d.comment));
  conn.on(WebcastEvent.GIFT, d => { const t = d.giftDetails?.giftType; if (t === 1 && !d.repeatEnd) return;
    const per = d.giftDetails?.diamondCount ?? d.extendedGiftInfo?.diamond_count ?? 1; onGift(d.user?.nickname || d.user?.uniqueId, per * (d.repeatCount || 1), d.giftDetails?.giftName); });
  conn.on(WebcastEvent.MEMBER, d => { onJoin(d.user?.nickname || d.user?.uniqueId); if (d.memberCount) S.viewers = d.memberCount; });
  conn.on(WebcastEvent.LIKE, d => onLike(d.totalLikeCount || S.likes + (d.likeCount || 0)));
  conn.on(WebcastEvent.FOLLOW, d => onFollow(d.user?.nickname || d.user?.uniqueId));
  conn.on(WebcastEvent.SHARE, d => onShare(d.user?.nickname || d.user?.uniqueId));
  conn.on(WebcastEvent.STREAM_END, () => log('Yayın bitti.'));
  conn.on(ControlEvent.DISCONNECTED, () => { log('Bağlantı koptu, 10 sn sonra yeniden denenecek…'); setTimeout(() => conn.connect().catch(e => log('Bağlanamadı:', e.message)), 10000); });
  try { const st = await conn.connect(); log('TikTok yayınına bağlanıldı. Oda:', st.roomId); }
  catch (e) { log('TikTok\'a bağlanılamadı:', e.message, '\n→ Yayının açık olduğundan ve config.json\'daki kullanıcı adının doğru olduğundan emin olun. 15 sn sonra tekrar denenecek.'); setTimeout(connectTikTok, 15000); }
}

/* ---------------- simülasyon (deneme amaçlı otomatik olaylar) ---------------- */
if (SIM) { const names = ['Ali', 'Zeynep', 'MotorcuMert', 'Ayşe_34', 'Kaan', 'Elif']; setInterval(() => { const n = names[Math.floor(Math.random() * names.length)], r = Math.random();
  if (r < 0.25) onGift(n, [1, 5, 10, 30, 99][Math.floor(Math.random() * 5)], 'Gül'); else if (r < 0.5) onChat(n, ['nasıl oluyor', '200 olsun', 'merhaba', 'bu gerçek mi'][Math.floor(Math.random() * 4)]);
  else if (r < 0.7) onJoin(n); else onLike(S.likes + 120); }, 4000); }

server.listen(CFG.port, () => {
  log(`Yayın ekranı:  http://localhost:${CFG.port}/overlay.html`);
  log(`Test paneli:   http://localhost:${CFG.port}/panel.html`);
  if (TEST) log('TEST MODU: TikTok\'a bağlanılmıyor. Olayları panelden gönderin.'); else if (!CFG.tiktokKullaniciAdi) log('config.json içinde "tiktokKullaniciAdi" boş. TikTok\'a bağlanmak için doldurun.'); else connectTikTok();
});
