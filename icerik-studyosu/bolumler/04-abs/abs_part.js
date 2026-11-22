
/* ================= ABS VİDEOSU ================= */
const clamp = (v, a, b) => Math.max(a, Math.min(b, v)), ease = v => { v = clamp(v, 0, 1); return v * v * (3 - 2 * v); }, lerp = (a, b, k) => a + (b - a) * k;
const FW = bike.wheels[0], FG = FW.parent;           // ön tekerlek: dönen grup / sabit grup
const RW = bike.wheels[1];
bike.beam.intensity = 22; bike.headGlow.scale.setScalar(0.35);
FG.children.filter(c => c.isMesh && c.material && c.material.color && c.material.color.getHex() === 0x7fd8ff).forEach(c => c.visible = false);
const macroL = new T.PointLight(0xffffff, 1.0, 3, 1.5); macroL.position.set(0.8, 0.3, -0.2); FG.add(macroL); const macroC = new T.PointLight(0x7fd8ff, 0.9, 2.5, 1.5); macroC.position.set(0.4, 0.5, 0.5); FG.add(macroC);

/* --- ön tekerlekte dişli halka + sensör + kaliper --- */
const ringG = new T.Group(); ringG.position.x = 0.105; FW.add(ringG);
mesh(new T.TorusGeometry(0.115, 0.012, 8, 64), MAT.chrome, ringG, null, [0, Math.PI / 2, 0]);
const TEETH = 36;
for (let i = 0; i < TEETH; i++) { const a = i / TEETH * Math.PI * 2; mesh(new T.BoxGeometry(0.02, 0.018, 0.012), MAT.chrome, ringG, [0, Math.sin(a) * 0.13, Math.cos(a) * 0.13], [a, 0, 0]); }
const sensor = new T.Group(); sensor.position.set(0.11, 0.14 * Math.sin(2.2), 0.14 * Math.cos(2.2)); FG.add(sensor);
mesh(new T.CylinderGeometry(0.018, 0.018, 0.07, 16), MAT.black, sensor, [0.02, 0, 0], [0, 0, Math.PI / 2]);
const sensTip = mesh(new T.SphereGeometry(0.012, 10, 8), new T.MeshBasicMaterial({ color: 0x7fd8ff }), sensor, [-0.012, 0, 0]);
const sensGlow = sprite(GLOW_B, 0.12, sensor, [-0.01, 0, 0]);
tube(FG, [0.13, 0.14 * Math.sin(2.2), 0.14 * Math.cos(2.2)], [0.12, 0.55, -0.05], 0.006, MAT.black);
const caliper = mesh(new T.BoxGeometry(0.07, 0.16, 0.09), std(0x2a2d33, { roughness: 0.35, metalness: 0.7 }), FG, [0.09, 0.17 * Math.sin(-0.6), 0.17 * Math.cos(-0.6)], [-0.6, 0, 0]);

/* --- araba (gerçekçi model) --- */
const carG = (await new GLTFLoader().loadAsync('car.glb')).scene;
carG.traverse(o => { if (!o.isMesh) return; o.castShadow = true; if (/License|Emblem/i.test(o.name)) o.visible = false;
  (Array.isArray(o.material) ? o.material : [o.material]).forEach(m => { if (/Paint/i.test(m.name)) { m.color = new T.Color(0x30353d); m.metalness = 0.6; m.roughness = 0.35; } }); });
const car = new T.Group(); car.add(carG); carG.position.y = 0.159; car.rotation.y = -Math.PI / 2; scene.add(car);
const CARZ = -24;
for (const s of [-1, 1]) { const hl = new T.SpotLight(0xfff1d6, 6, 18, 0.45, 0.5, 1.6); hl.position.set(0.6 * s, 0.75, 2.3); hl.target.position.set(0.6 * s, 0, 12); carG.add(hl, hl.target); sprite(GLOW_W, 0.6, carG, [0.62 * s, 0.72, 2.38]); }

/* --- efektler: duman, kıvılcım, fren izi --- */
const smokeT = (() => { const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'); const gr = g.createRadialGradient(64, 64, 0, 64, 64, 64); gr.addColorStop(0, 'rgba(210,214,220,.8)'); gr.addColorStop(1, 'rgba(200,205,210,0)'); g.fillStyle = gr; g.fillRect(0, 0, 128, 128); return new T.CanvasTexture(c); })();
const smoke = []; for (let i = 0; i < 30; i++) { const s = new T.Sprite(new T.SpriteMaterial({ map: smokeT, transparent: true, depthWrite: false })); s.visible = false; s.userData.r = rnd(); scene.add(s); smoke.push(s); }
const sparks = []; for (let i = 0; i < 40; i++) { const s = new T.Sprite(new T.SpriteMaterial({ map: glowTex('rgba(255,230,160,1)', 'rgba(255,140,40,.4)'), transparent: true, blending: T.AdditiveBlending, depthWrite: false })); s.visible = false; s.userData = { a: rnd() * 6.28, v: 1 + rnd() * 3, up: 0.5 + rnd() * 1.5, ph: rnd() }; scene.add(s); sparks.push(s); }
const skid = new T.Mesh(new T.PlaneGeometry(0.14, 1), new T.MeshStandardMaterial({ color: 0x0a0a0a, roughness: 0.9, transparent: true, opacity: 0.85 })); skid.rotation.x = -Math.PI / 2; skid.visible = false; scene.add(skid);
const sm = std(0x7fd8ff); const smG = new T.MeshBasicMaterial({ color: 0x7fd8ff });

/* --- teknik sahne (uzakta, karanlık) : ECU + modülatör --- */
const lab = new T.Group(); lab.position.set(300, 0, 0); scene.add(lab);
const gridT = (() => { const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d'); g.fillStyle = '#05080c'; g.fillRect(0, 0, 256, 256); g.strokeStyle = 'rgba(127,216,255,.18)'; g.lineWidth = 2; for (let i = 0; i <= 256; i += 32) { g.beginPath(); g.moveTo(i, 0); g.lineTo(i, 256); g.stroke(); g.beginPath(); g.moveTo(0, i); g.lineTo(256, i); g.stroke(); } const t = new T.CanvasTexture(c); t.wrapS = t.wrapT = T.RepeatWrapping; t.repeat.set(12, 12); return t; })();
mesh(new T.PlaneGeometry(40, 40), new T.MeshStandardMaterial({ map: gridT, roughness: 0.6, metalness: 0.2 }), lab, [0, 0, 0], [-Math.PI / 2, 0, 0]);
const labKey = new T.SpotLight(0xdfefff, 80, 30, 0.6, 0.6, 1.2); labKey.position.set(3, 7, 5); labKey.target.position.set(0, 0.8, 0); lab.add(labKey, labKey.target);
const labRim = new T.PointLight(0x7fd8ff, 14, 12, 1.5); labRim.position.set(-3, 2.5, -3); lab.add(labRim);
// ECU kutusu
const ecu = new T.Group(); ecu.position.set(0, 0.9, 0); lab.add(ecu);
mesh(new T.BoxGeometry(1.2, 0.3, 0.9), std(0x1a1d22, { roughness: 0.4, metalness: 0.6 }), ecu);
for (let i = 0; i < 9; i++) mesh(new T.BoxGeometry(1.15, 0.12, 0.025), std(0x2c3038, { metalness: 0.8, roughness: 0.3 }), ecu, [0, 0.2, -0.4 + i * 0.1]);
const chip = mesh(new T.BoxGeometry(0.32, 0.04, 0.32), new T.MeshBasicMaterial({ color: 0x7fd8ff }), ecu, [0, 0.155, 0]);
const chipG = sprite(GLOW_B, 1.2, ecu, [0, 0.3, 0]);
for (const s of [-1, 1]) mesh(new T.BoxGeometry(0.22, 0.14, 0.16), std(0x0f1114), ecu, [s * 0.68, -0.02, 0.2]);
// iki tekerlek simgesi (ön / arka sensör)
const icon = (x) => { const g = new T.Group(); g.position.set(x, 0.55, 1.6); lab.add(g); mesh(new T.TorusGeometry(0.42, 0.09, 16, 48), MAT.rubber, g, null, [0, Math.PI / 2, 0]); mesh(new T.CylinderGeometry(0.25, 0.25, 0.02, 40), MAT.chrome, g, [0.08, 0, 0], [0, 0, Math.PI / 2]); const sp = new T.Group(); g.add(sp); for (let i = 0; i < 24; i++) { const a = i / 24 * 6.283; mesh(new T.BoxGeometry(0.02, 0.03, 0.02), MAT.chrome, sp, [0.1, Math.sin(a) * 0.18, Math.cos(a) * 0.18]); } return { g, sp }; };
const icF = icon(-2.0), icR = icon(2.0);
// veri hatları
function line(a, b) { const c = new T.CatmullRomCurve3([new T.Vector3(...a), new T.Vector3((a[0] + b[0]) / 2, 0.08, (a[2] + b[2]) / 2 + 0.3), new T.Vector3(...b)]); const m = new T.Mesh(new T.TubeGeometry(c, 40, 0.018, 8), smG); lab.add(m); return c; }
const lineF = line([-2.0, 0.1, 1.6], [-0.6, 0.85, 0.3]), lineR = line([2.0, 0.1, 1.6], [0.6, 0.85, 0.3]);
const pulses = []; for (let i = 0; i < 10; i++) { const s = sprite(GLOW_B, 0.35, lab, [0, -5, 0]); pulses.push(s); }
// modülatör bloğu
const mod = new T.Group(); mod.position.set(0, 0, -6); lab.add(mod);
mesh(new T.BoxGeometry(1.0, 0.7, 0.7), MAT.alu, mod, [0, 0.75, 0]);
const valves = [];
for (const x of [-0.25, 0.25]) { const v = new T.Group(); v.position.set(x, 1.1, 0.05); mod.add(v); mesh(new T.CylinderGeometry(0.11, 0.11, 0.32, 24), std(0x23262c, { metalness: 0.6, roughness: 0.4 }), v, [0, 0.16, 0]); const coil = mesh(new T.CylinderGeometry(0.115, 0.115, 0.18, 24), std(0xb06a2c, { metalness: 0.8, roughness: 0.35, emissive: 0x000000 }), v, [0, 0.14, 0]); valves.push({ v, coil }); }
const cyl = mesh(new T.CylinderGeometry(0.16, 0.16, 0.6, 32, 1, true), new T.MeshPhysicalMaterial({ color: 0xbfe8ff, transparent: true, opacity: 0.25, roughness: 0.05, side: T.DoubleSide }), mod, [0.75, 0.75, 0], [0, 0, Math.PI / 2]);
const piston = mesh(new T.CylinderGeometry(0.145, 0.145, 0.12, 32), MAT.chrome, mod, [0.6, 0.75, 0], [0, 0, Math.PI / 2]);
const fluid = mesh(new T.CylinderGeometry(0.14, 0.14, 0.4, 32), new T.MeshBasicMaterial({ color: 0xd4a640, transparent: true, opacity: 0.55 }), mod, [0.85, 0.75, 0], [0, 0, Math.PI / 2]);
const brakeLine = new T.CatmullRomCurve3([new T.Vector3(1.05, 0.75, 0), new T.Vector3(1.8, 0.6, 0.6), new T.Vector3(2.4, 0.9, 1.4)]);
mod.add(new T.Mesh(new T.TubeGeometry(brakeLine, 40, 0.025, 8), MAT.black));
// disk + kaliper (modülatörün yanında)
const dk = new T.Group(); dk.position.set(2.6, 0.95, 1.6); dk.rotation.y = -0.4; mod.add(dk);
const discSpin = new T.Group(); dk.add(discSpin);
const discShape = new T.Shape(); discShape.absarc(0, 0, 0.55, 0, 6.283); const hh = new T.Path(); hh.absarc(0, 0, 0.2, 0, 6.283, true); discShape.holes.push(hh);
for (let i = 0; i < 18; i++) { const a = i / 18 * 6.283, r = 0.4 + (i % 2) * 0.07; const p = new T.Path(); p.absarc(Math.cos(a) * r, Math.sin(a) * r, 0.025, 0, 6.283, true); discShape.holes.push(p); }
mesh(new T.ExtrudeGeometry(discShape, { depth: 0.04, bevelEnabled: false, curveSegments: 48 }), MAT.chrome, discSpin, [0, 0, -0.02]);
const pads = []; for (const s of [-1, 1]) pads.push(mesh(new T.BoxGeometry(0.22, 0.14, 0.05), std(0x5a4a3a, { roughness: 0.8 }), dk, [0, 0.42, s * 0.08]));
mesh(new T.BoxGeometry(0.34, 0.24, 0.1), std(0xb3262c, { roughness: 0.35, metalness: 0.5 }), dk, [0, 0.46, 0.12]);
mesh(new T.BoxGeometry(0.34, 0.24, 0.1), std(0xb3262c, { roughness: 0.35, metalness: 0.5 }), dk, [0, 0.46, -0.12]);

/* --- HUD çizimi --- */
const hud = document.getElementById('hudc').getContext('2d'); hud.scale(1.5, 1.5);
function hudClear() { hud.clearRect(0, 0, W, 1280); }
function panel(x, y, w, h) { hud.fillStyle = 'rgba(6,14,22,.72)'; hud.fillRect(x, y, w, h); hud.strokeStyle = 'rgba(127,216,255,.6)'; hud.lineWidth = 1.5; hud.strokeRect(x, y, w, h); }
function txt(s, x, y, size, col, align) { hud.font = `bold ${size}px DejaVu Sans`; hud.fillStyle = col || '#dff4ff'; hud.textAlign = align || 'left'; hud.fillText(s, x, y); }
function sensorWave(t, x, y, w, h, freq) { panel(x, y, w, h); txt('SENSOR SIGNAL · SENSÖR SİNYALİ', x + 14, y + 28, 16, '#7fd8ff'); hud.strokeStyle = '#7fd8ff'; hud.lineWidth = 3; hud.beginPath(); for (let i = 0; i <= w - 28; i++) { const ph = (i / (w - 28)) * 6 + t * freq; const v = (ph % 1) < 0.5 ? 1 : 0; const yy = y + h - 22 - v * (h - 70); i ? hud.lineTo(x + 14 + i, yy) : hud.moveTo(x + 14 + i, yy); } hud.stroke(); }
function bars(fv, rv, warn) { panel(40, 820, 640, 190); txt('WHEEL SPEED · TEKERLEK HIZI', 60, 856, 18, '#7fd8ff');
  [['FRONT · ÖN', fv], ['REAR · ARKA', rv]].forEach(([n, v], i) => { const y = 890 + i * 56; txt(n, 60, y + 22, 18); hud.fillStyle = 'rgba(127,216,255,.15)'; hud.fillRect(230, y, 330, 30); hud.fillStyle = (i === 0 && warn) ? '#ff4b4b' : '#7fd8ff'; hud.fillRect(230, y, 330 * clamp(v / 70, 0, 1), 30); txt(Math.round(v) + ' km/h', 660, y + 24, 22, '#fff', 'right'); });
  if (warn) txt('⚠ LOCK-UP · KİLİTLENME', 360, 800, 30, '#ff4b4b', 'center'); }
function pressure(t, k) { panel(40, 840, 640, 230); txt('BRAKE PRESSURE · FREN BASINCI', 60, 876, 18, '#7fd8ff');
  const per = 0.45; hud.strokeStyle = '#d4a640'; hud.lineWidth = 3; hud.beginPath();
  for (let i = 0; i <= 600; i++) { const tt = t - (600 - i) / 600 * 3; const ph = ((tt % per) + per) % per / per; let v = ph < 0.35 ? 1 - ph / 0.35 * 0.55 : ph < 0.55 ? 0.45 : 0.45 + (ph - 0.55) / 0.45 * 0.55; const yy = 1050 - v * 140; i ? hud.lineTo(60 + i, yy) : hud.moveTo(60 + i, yy); } hud.stroke();
  const ph = ((t % per) + per) % per / per; const st = ph < 0.35 ? 0 : ph < 0.55 ? 1 : 2;
  ['DROP · DÜŞÜR', 'HOLD · TUT', 'BUILD · ARTTIR'].forEach((n, i) => { hud.fillStyle = i === st ? '#7fd8ff' : 'rgba(127,216,255,.15)'; hud.fillRect(60 + i * 205, 1080 - 1080 + 1090, 190, 40); txt(n, 155 + i * 205, 1117, 17, i === st ? '#06121c' : '#dff4ff', 'center'); });
  return st; }
function slipMeter(v) { panel(110, 860, 500, 150); txt('WHEEL SLIP · TEKERLEK KAYMASI', 130, 896, 18, '#7fd8ff');
  const x0 = 140, x1 = 580, y = 940; hud.fillStyle = 'rgba(255,255,255,.12)'; hud.fillRect(x0, y, x1 - x0, 20); hud.fillStyle = 'rgba(80,220,120,.75)'; hud.fillRect(x0 + (x1 - x0) * 0.1, y, (x1 - x0) * 0.12, 20); hud.fillStyle = 'rgba(255,75,75,.6)'; hud.fillRect(x0 + (x1 - x0) * 0.6, y, (x1 - x0) * 0.4, 20);
  const nx = x0 + (x1 - x0) * v; hud.fillStyle = '#fff'; hud.fillRect(nx - 3, y - 12, 6, 44); txt('0%', x0, y + 50, 15, '#aaa', 'center'); txt('IDEAL 10–20%', x0 + (x1 - x0) * 0.16, y + 50, 15, '#6fe08f', 'center'); txt('LOCK · KİLİT 100%', x1 - 60, y + 50, 15, '#ff6b6b', 'center'); }

/* --- etiketler --- */
const lbls = document.getElementById('lbls');
function label(obj, off, en, tr, dx = 0, dy = 0) { const v = new T.Vector3(...off); obj.localToWorld(v); v.project(camera); if (v.z > 1) return; const d = document.createElement('div'); d.className = 'lb'; d.innerHTML = `${en}<small>${tr}</small>`; d.style.left = ((v.x + 1) / 2 * W + dx) + 'px'; d.style.top = ((1 - v.y) / 2 * H + dy) + 'px'; lbls.appendChild(d); }
function tag(text, sub, col) { const t = document.getElementById('tag'); t.style.opacity = text ? 1 : 0; if (text) { t.firstChild.innerHTML = `${text}<small>${sub}</small>`; t.firstChild.style.background = col; } }

/* --- motor hareketi --- */
let wheelAng = 0;
function placeBike(z, lean = 0, yaw = 0, spin = null, x = 1.9) {
  bike.root.position.set(x, 0, z); bike.root.rotation.y = yaw; bike.body.rotation.z = lean;
  const a = spin == null ? -z / bike.R : spin; FW.rotation.x = a; RW.rotation.x = -z / bike.R; wheelAng = a;
}
const V0 = 14, ZB = 0;                                     // 50 km/h, frenleme noktası z=0
function captions(t) {
  const cap = document.getElementById('cap');
  const L = TL.lines.find(l => t >= l.start - 0.1 && t <= l.start + l.dur + 0.35);
  const key = L ? L.id : '';
  if (cap.dataset.k !== key) { cap.dataset.k = key; cap.innerHTML = L ? L.words.map(w => `<span>${w[0]}</span>`).join(' ') : ''; }
  if (!L) return;
  [...cap.children].forEach((sp, i) => { const w = L.words[i]; const on = t >= w[1] - 0.05; const nx = L.words[i + 1] ? L.words[i + 1][1] - 0.05 : w[2] + 0.3; sp.className = (on ? 'on' : '') + (on && t < nx ? ' act' : ''); });
}
const SH = TL.shots, S = id => SH.find(s => s.id === id);
window.DUR = TL.dur;
window.renderAt = function (t) {
  captions(t); hudClear(); lbls.innerHTML = ''; tag('');
  const sh = SH.find(s => t >= s.start && t < s.end) || SH[SH.length - 1], lt = t - sh.start, k = lt / (sh.end - sh.start);
  let f = 0; for (const s of SH) { const d = Math.abs(t - s.start); if (s.start > 0 && d < 0.3) f = Math.max(f, 1 - d / 0.3); }
  if (t < 0.5) f = 1 - t / 0.5; if (t > TL.dur - 0.8) f = (t - TL.dur + 0.8) / 0.8;
  document.getElementById('fade').style.opacity = clamp(f, 0, 1);
  vig.uniforms.time.value = t;
  ['c1', 'c2', 'like', 'cta'].forEach(id => document.getElementById(id).style.opacity = 0);
  smoke.forEach(s => s.visible = false); sparks.forEach(s => s.visible = false); skid.visible = false;
  car.position.set(1.4, 0, CARZ); bike.tailGlow.scale.setScalar(0.45);
  let cam = null, look = null, fov = 40;

  if (sh.id === 1) {                       // geliş, araba çıkıyor, fren
    const tb = sh.end - 0.4; const z = ZB + V0 * Math.max(0, tb - t);
    placeBike(z); const ck = ease((t - 1.2) / 2.4); car.position.set(lerp(13, 1.4, ck), 0, CARZ);
    if (t > tb - 0.6) bike.tailGlow.scale.setScalar(0.9);
    cam = [-1.2, 1.3, CARZ - 7]; look = [1.6, 0.9, Math.min(z, 25)]; fov = 36;
  } else if (sh.id === 2) {                // ABS YOK: kilitlenme ve düşüş
    tag('NO ABS', 'ABS YOK', 'rgba(200,30,40,.9)');
    const close = lt < 3.4;
    const u = close ? lt * 0.35 : (lt - 3.4) + 1.19;                   // gerçek zaman (s)
    const dec = 5.5, zLock = ZB - (V0 * u - 0.5 * dec * u * u);
    const vNow = Math.max(0, V0 - dec * u);
    const fallK = ease((u - 1.0) / 0.9);
    const zz = vNow > 0 ? zLock : ZB - V0 * V0 / (2 * dec);
    placeBike(zz, fallK * 1.35, fallK * 0.5, -ZB / bike.R + 0.0, 1.9 + fallK * 0.8);
    skid.visible = true; const L = Math.max(0.1, ZB - zz); skid.scale.y = L; skid.position.set(1.9, 0.012, ZB - L / 2 - 0.78);
    smoke.forEach((s, i) => { const a = (i / smoke.length); const age = (u * 1.7 + a) % 1; s.visible = vNow > 0.5 || age < 0.6; s.position.set(1.9 + (s.userData.r - 0.5) * 0.6, 0.15 + age * 0.9, zz - 0.78 + age * 2.5 + a * 0.3); const sc = 0.3 + age * 1.6; s.scale.set(sc, sc, 1); s.material.opacity = (1 - age) * 0.45; });
    if (u > 1.3 && vNow > 0.2) sparks.forEach((s, i) => { const d = s.userData, age = (u * 3 + d.ph) % 1; s.visible = true; s.position.set(1.9 + 0.8 + Math.cos(d.a) * d.v * age * 0.5, 0.05 + d.up * age * (1 - age) * 1.5, zz + Math.sin(d.a) * d.v * age * 0.5 + age); s.scale.setScalar(0.12 * (1 - age)); });
    if (close) { cam = [1.9 + 1.9, 0.6, zz - 0.78 - 1.5]; look = [1.9, 0.38, zz - 0.6]; fov = 40;
      bike.root.updateMatrixWorld(true); camera.position.set(...cam); camera.lookAt(...look); camera.updateMatrixWorld(); label(FG, [0, 0.42, 0], 'LOCKED WHEEL', 'KİLİTLİ TEKERLEK', 0, -40); }
    else { cam = [-3.5, 3.0, zz - 9]; look = [2.2, 0.6, zz]; fov = 42; }
  } else if (sh.id === 3) {               // dişli halka ve sensör
    const z = 10 - 5 * lt; placeBike(z);
    const p = new T.Vector3(); bike.root.getWorldPosition(p);
    cam = [p.x + 1.05, 0.62, p.z - 0.78 - 0.35 + Math.sin(lt * 0.3) * 0.1]; look = [p.x + 0.08, 0.37, p.z - 0.78]; fov = 34;
    const ph = (-wheelAng * TEETH / (2 * Math.PI)) % 1; const on = ((ph + 1) % 1) < 0.5; sensGlow.scale.setScalar(on ? 0.16 : 0.05); sensTip.material.color.set(on ? 0x9fe6ff : 0x2a5a70);
    camera.position.set(...cam); camera.lookAt(...look); camera.updateMatrixWorld(); bike.root.updateMatrixWorld(true);
    if (lt > 1.0) { label(ringG, [0, 0.13, 0.13], 'TONE RING', 'DİŞLİ HALKA', -150, -60); label(sensor, [0, 0, 0], 'SPEED SENSOR', 'HIZ SENSÖRÜ', 120, -110); }
    if (lt > 3.0) sensorWave(t, 40, 860, 640, 170, 6);
  } else if (sh.id === 4) {               // ECU karşılaştırma
    const a = 0.5 + k * 0.5; cam = [300 + Math.sin(a) * 4.6, 2.6, Math.cos(a) * 4.6]; look = [300, 0.7, 0.4]; fov = 42;
    icF.sp.rotation.x = -t * 6 * (lt > 4 ? Math.max(0.15, 1 - (lt - 4) * 0.6) : 1); icR.sp.rotation.x = -t * 6;
    pulses.forEach((s, i) => { const c = i < 5 ? lineF : lineR; const u = ((t * 0.9 + i / 5) % 1); s.position.copy(c.getPoint(u)); });
    chipG.scale.setScalar(1 + 0.2 * Math.sin(t * 9));
    camera.position.set(...cam); camera.lookAt(...look); camera.updateMatrixWorld();
    label(ecu, [0, 0.45, 0], 'ABS CONTROL UNIT', 'ABS KONTROL ÜNİTESİ', 0, -30);
    const fv = lt > 4 ? Math.max(8, 52 - (lt - 4) * 20) : 52, rv = 52 - Math.max(0, lt - 4) * 2.5; bars(fv, rv, lt > 4.6);
  } else if (sh.id === 5) {               // modülatör
    const a = -0.3 + k * 0.55; cam = [300 + 1.0 + Math.sin(a) * 5.2, 2.4, -6 + Math.cos(a) * 5.2]; look = [300 + 1.0, 0.9, -6 + 0.5]; fov = 40;
    camera.position.set(...cam); camera.lookAt(...look); camera.updateMatrixWorld();
    const st = lt > 1.0 ? pressure(t, k) : 2;
    const per = 0.45, ph = ((t % per) + per) % per / per; const pv = ph < 0.35 ? 1 - ph / 0.35 * 0.55 : ph < 0.55 ? 0.45 : 0.45 + (ph - 0.55) / 0.45 * 0.55;
    piston.position.x = 0.5 + pv * 0.22; fluid.scale.y = 0.4 + pv * 0.6; fluid.position.x = 0.95 - pv * 0.1;
    valves.forEach((v, i) => { const act = (i === 0 && st === 0) || (i === 1 && st === 1); v.coil.material.emissive.set(act ? 0x3a8cff : 0x000000); v.coil.material.emissiveIntensity = act ? 1.6 : 0; v.v.position.y = 1.1 + (act ? 0.02 : 0); });
    pads.forEach((p, i) => p.position.z = (i ? 1 : -1) * (0.045 + (1 - pv) * 0.03)); discSpin.rotation.z = -t * 5;
    if (lt > 0.6) { label(mod, [0, 1.5, 0], 'MODULATOR', 'MODÜLATÖR', 40, -30); label(dk, [0, 0.7, 0], 'BRAKE CALIPER', 'FREN KALİPERİ', 20, -40); }
  } else if (sh.id === 6) {               // ABS VAR
    tag('WITH ABS', 'ABS VAR', 'rgba(30,150,80,.92)');
    const dec = 7.6, u = Math.min(lt * 0.9, V0 / dec), z = ZB - (V0 * u - 0.5 * dec * u * u);
    const pulse = Math.sin(t * 2 * Math.PI * 4.5) > 0 ? 1 : 0.55;
    const vNow = Math.max(0, V0 - dec * u); wheelAng += 0; placeBike(z, 0, 0, -z / bike.R * (0.82 + 0.1 * pulse));
    bike.tailGlow.scale.setScalar(0.9);
    cam = [-2.6, 1.3, z - 6.5]; look = [1.9, 0.8, z]; fov = 38;
    { const lk = document.getElementById('like'); const q = ease((lt - 1.5) / 0.35); lk.style.opacity = q; lk.style.transform = `scale(${0.7 + 0.3 * q + 0.05 * Math.sin(lt * 6) * q})`; }
    if (vNow > 0.3) slipMeter(0.12 + 0.05 * Math.sin(t * 28)); else slipMeter(0.0);
  } else if (sh.id === 7) {               // istatistikler
    const zs = ZB - V0 * V0 / (2 * 7.6); placeBike(zs, 0, 0, -zs / bike.R); bike.tailGlow.scale.setScalar(0.6);
    const a = 0.2 + k * 0.6; cam = [1.9 + Math.cos(a) * 5.5, 2.2, zs + Math.sin(a) * 5.5]; look = [1.9, 0.9, zs - 1]; fov = 40;
    document.getElementById('c1').style.opacity = ease((lt - 0.4) / 0.5); document.getElementById('c2').style.opacity = ease((lt - 6.6) / 0.5);
  } else {                                // kapanış
    document.getElementById('cta').style.opacity = ease((lt - 0.6) / 0.5);
    const zs = ZB - V0 * V0 / (2 * 7.6); placeBike(zs, 0, 0, -zs / bike.R);
    cam = [1.9 - 4.5 - k * 2, 1.6 + k * 2.5, zs + 3.5 + k * 3]; look = [1.9, 0.9, zs - 1]; fov = 40;
  }
  camera.position.set(...cam); camera.lookAt(...look); camera.fov = fov; camera.updateProjectionMatrix();
  composer.render();
};
window.ready = true;
</script>
