// Kare kare render.
// Kullanım (bölüm klasöründen):  node ../../pipeline/frames.js all frames            -> tüm kareler
//                                node ../../pipeline/frames.js keys keys 1.5 8 20     -> önizleme kareleri
// Ortam değişkenleri: PAGE=elevator.html  DSF=1.5 (1.5 → 1080x1920)  FPS=30  COVER=1 (kapak modu)
// Dosyalar Playwright route ile diskten sunulur (ayrı sunucu yok). Bulunamayan dosya için
// sırasıyla ../../assets, ../../karakterler ve ../../node_modules klasörlerine bakılır.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const ROOT = path.resolve(__dirname, '..');
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.glb': 'model/gltf-binary', '.mp3': 'audio/mpeg' };
function resolveFile(rel) {
  const cands = [path.join(process.cwd(), rel), path.join(ROOT, 'assets', path.basename(rel)), path.join(ROOT, 'karakterler', path.basename(rel))];
  if (rel.startsWith('node_modules/')) cands.push(path.join(ROOT, rel));
  return cands.find(f => fs.existsSync(f));
}
(async () => {
  const [, , mode, out, ...rest] = process.argv;
  const dsf = Number(process.env.DSF || 1);
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const p = await b.newPage({ viewport: { width: 720, height: 1280 }, deviceScaleFactor: dsf });
  await p.route('http://local.test/**', async route => {
    const rel = decodeURIComponent(new URL(route.request().url()).pathname).replace(/^\//, '');
    const f = resolveFile(rel);
    if (!f) return route.fulfill({ status: 404, body: 'nf' });
    await route.fulfill({ body: fs.readFileSync(f), contentType: MIME[path.extname(f)] || 'application/octet-stream' });
  });
  p.on('pageerror', e => console.log('ERR', e.message));
  await p.goto('http://local.test/' + (process.env.PAGE || 'index.html'));
  await p.waitForFunction('window.ready', { timeout: 180000 });
  fs.mkdirSync(out, { recursive: true });
  const fps = Number(process.env.FPS || 30);
  let times = [];
  if (mode === 'keys') times = rest.map((t, i) => [i, Number(t)]);
  else { const dur = await p.evaluate('window.DUR'); for (let i = 0; i < Math.round(dur * fps); i++) times.push([i, i / fps]); }
  const t0 = Date.now();
  for (const [i, t] of times) {
    await p.evaluate(([t, c]) => window.renderAt(t, c), [t, !!process.env.COVER]);
    await p.screenshot({ path: `${out}/${String(i).padStart(5, '0')}.jpg`, type: 'jpeg', quality: 90 });
    if (i % 60 === 0) console.log(i, ((Date.now() - t0) / 1000).toFixed(0) + 's');
  }
  await b.close();
})();
