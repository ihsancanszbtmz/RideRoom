
/* ================= KAPI AÇILDI: SUÇLU KİM? ================= */
const clamp = (v, a, b) => Math.max(a, Math.min(b, v)), ease = v => { v = clamp(v, 0, 1); return v * v * (3 - 2 * v); }, lerp = (a, b, k) => a + (b - a) * k;
const FW = bike.wheels[0], RW = bike.wheels[1];
bike.beam.intensity = 22; bike.headGlow.scale.setScalar(0.35);

/* --- park etmiş araba (sola bakan kapı şeride açılır) --- */
const gl = (await new GLTFLoader().loadAsync('car.glb')).scene;
let door = null;
gl.traverse(o => { if (o.name === 'BodyDoorLColor1') door = o; if (!o.isMesh) return; o.castShadow = true; if (/License|Emblem/i.test(o.name)) o.visible = false;
  (Array.isArray(o.material) ? o.material : [o.material]).forEach(m => { if (m.transmission > 0) { m.transmission = 0; m.transparent = true; m.opacity = 0.35; m.depthWrite = false; } if (/Paint/i.test(m.name)) { m.color = new T.Color(0x8a1c22); m.metalness = 0.55; m.roughness = 0.35; } }); });
gl.updateMatrixWorld(true);
const dbb = new T.Box3().setFromObject(door); const inv = new T.Matrix4().copy(door.parent.matrixWorld).invert();
// menteşe: kapının ön (araba yönü) dış kenarı — dünya kutusundan araba-yerel eksende
const hingeW = new T.Vector3(dbb.max.x, (dbb.min.y + dbb.max.y) / 2, dbb.max.z);   // (araba henüz döndürülmeden önce: +x sol, +z ön)
const hinge = new T.Object3D(); hinge.position.copy(hingeW.clone().applyMatrix4(inv)); door.parent.add(hinge); hinge.updateMatrixWorld(true); hinge.attach(door);
const door0 = new T.Euler();
const car = new T.Group(); car.add(gl); gl.position.y = 0.159; car.rotation.y = Math.PI; scene.add(car);
const CX = 3.6, CZ = -20; car.position.set(CX, 0, CZ);

// iç ışık (kapı açılınca yanar)
const cabin = new T.PointLight(0xffe2b0, 0, 3, 2); cabin.position.set(0.4, 1.0, 0.2); gl.add(cabin);
for (const s of [-1, 1]) { const t = new T.Mesh(new T.BoxGeometry(0.2, 0.06, 0.03), new T.MeshBasicMaterial({ color: 0x5a0a0a })); t.position.set(s * 0.6, 0.85, 2.2); car.add(t); }
// sürücü silüeti
const drv = new T.Group(); gl.add(drv); drv.position.set(0.38, 0.55, 0.05);
const dm = new T.MeshStandardMaterial({ color: 0x2a2d33, roughness: 0.8 });
drv.add(new T.Mesh(new T.CapsuleGeometry(0.17, 0.35, 6, 12), dm)); const dh = new T.Mesh(new T.SphereGeometry(0.12, 16, 12), new T.MeshStandardMaterial({ color: 0xc99a7a })); dh.position.y = 0.42; drv.add(dh);
function setDoor(k) { hinge.rotation.y = -1.05 * ease(k); cabin.intensity = 3 * clamp(k * 3, 0, 1); }

/* --- kıvılcım --- */
const sparks = []; for (let i = 0; i < 36; i++) { const s = sprite(glowTex('rgba(255,236,180,1)', 'rgba(255,140,40,.45)'), 0.1, scene, [0, -9, 0]); s.userData = { a: rnd() * 6.28, v: 0.6 + rnd() * 2.4, up: rnd() * 1.6, ph: rnd() }; sparks.push(s); }
function doSparks(on, p, t) { sparks.forEach(s => { s.visible = on; if (!on) return; const d = s.userData, age = (t * 2.5 + d.ph) % 1; s.position.set(p.x + Math.cos(d.a) * d.v * age * 0.5, p.y + d.up * age - 2.5 * age * age, p.z + Math.sin(d.a) * d.v * age * 0.5); s.scale.setScalar(0.09 * (1 - age)); }); }

/* --- motor hareketi: gerçek zaman (sn) → durum --- */
const V = 13.9, DOORZ = CZ + 0.643 + 1.15, HITZ = DOORZ + 0.85;   // kapının arka ucu, motor kökünün çarpma noktası
const T_OPEN = 3.0, T_HIT = T_OPEN + 3 / V;                       // kapı açıldığında motor 3 m geride
function bikeAt(rt) {   // rt: kapı açılmadan önce/sonra gerçek zaman
  const z = HITZ + V * (T_HIT - rt);
  if (rt < T_HIT) return { z, lean: 0, x: 1.9, yaw: 0, spin: -z / bike.R, hit: false };
  const d = rt - T_HIT, slide = Math.min(1.6, 2.2 * d - 1.1 * d * d), f = ease(d / 0.7);
  return { z: HITZ - slide * 0.6, lean: -1.25 * f, x: 1.9 - 0.9 * f, yaw: 0.5 * f, spin: -HITZ / bike.R, hit: true, d };
}
function placeBike(b) { bike.root.position.set(b.x, 0, b.z); bike.root.rotation.y = b.yaw; bike.body.rotation.z = b.lean; FW.rotation.x = b.spin; RW.rotation.x = b.spin; }
function doorK(rt) { return clamp((rt - T_OPEN) / 0.14, 0, 1); }

/* --- HUD --- */
const hud = document.getElementById('hudc').getContext('2d'); hud.scale(1.5, 1.5);
const proj = (x, y, z) => { const v = new T.Vector3(x, y, z).project(camera); return [(v.x + 1) / 2 * W, (1 - v.y) / 2 * H, v.z]; };
function pill(t, x, y, bg, fg, sz = 22) { hud.font = `bold ${sz}px DejaVu Sans`; const w = hud.measureText(t).width + 26; hud.fillStyle = bg; hud.beginPath(); hud.roundRect(x - w / 2, y - sz, w, sz * 1.6, 10); hud.fill(); hud.fillStyle = fg; hud.textAlign = 'center'; hud.fillText(t, x, y + sz * 0.25); }
function arrowLine(a, b, col, lbl) { hud.strokeStyle = col; hud.lineWidth = 4; hud.beginPath(); hud.moveTo(a[0], a[1]); hud.lineTo(b[0], b[1]); hud.stroke();
  for (const p of [a, b]) { hud.beginPath(); hud.moveTo(p[0] - 12, p[1]); hud.lineTo(p[0] + 12, p[1]); hud.stroke(); }
  if (lbl) pill(lbl, (a[0] + b[0]) / 2 + 70, (a[1] + b[1]) / 2, col, '#111', 24); }
function dutchDiagram(k, t) {    // üstten görünüm şeması
  const x0 = 60, y0 = 820, w = 600, h = 330; hud.fillStyle = 'rgba(6,12,18,.88)'; hud.beginPath(); hud.roundRect(x0, y0, w, h, 16); hud.fill();
  hud.strokeStyle = 'rgba(127,216,255,.5)'; hud.lineWidth = 2; hud.stroke();
  hud.font = 'bold 18px DejaVu Sans'; hud.fillStyle = '#7fd8ff'; hud.textAlign = 'left'; hud.fillText('ÜSTTEN GÖRÜNÜM · HOLLANDA USULÜ', x0 + 18, y0 + 32);
  const cx = x0 + 330, cy = y0 + 190;                                   // araba gövdesi (dikey, ön yukarı)
  hud.fillStyle = '#5a1a1e'; hud.beginPath(); hud.roundRect(cx - 50, cy - 120, 150, 250, 40); hud.fill();
  hud.fillStyle = '#2a2d33'; hud.beginPath(); hud.roundRect(cx - 40, cy - 40, 62, 70, 10); hud.fill();   // koltuk
  const rot = -0.9 * ease(k);                                           // gövde dönüşü
  hud.save(); hud.translate(cx - 9, cy - 5); hud.rotate(rot);
  hud.fillStyle = '#c99a7a'; hud.beginPath(); hud.arc(0, 0, 20, 0, 7); hud.fill(); hud.fillStyle = '#3a3f47'; hud.beginPath(); hud.ellipse(0, 0, 34, 14, 0, 0, 7); hud.fill();
  hud.fillStyle = '#c99a7a'; hud.beginPath(); hud.arc(0, 0, 16, 0, 7); hud.fill();
  // görüş konisi
  hud.fillStyle = `rgba(46,200,120,${0.25 + 0.15 * k})`; hud.beginPath(); hud.moveTo(0, 0); hud.arc(0, 0, 230, Math.PI / 2 + 0.95 - 0.5, Math.PI / 2 + 0.95 + 0.5); hud.closePath(); hud.fill();
  hud.restore();
  // uzak el → kapı kolu
  const hx = lerp(cx + 30, cx - 52, ease(k)), hy = lerp(cy + 10, cy - 10, ease(k));
  hud.strokeStyle = '#2ec878'; hud.lineWidth = 7; hud.beginPath(); hud.moveTo(cx + 14, cy + 6); hud.quadraticCurveTo(cx - 10, cy + 40, hx, hy); hud.stroke();
  hud.fillStyle = '#2ec878'; hud.beginPath(); hud.arc(hx, hy, 9, 0, 7); hud.fill();
  hud.fillStyle = '#ff5050'; hud.font = 'bold 34px DejaVu Sans'; hud.textAlign = 'center'; hud.fillText('✕', cx - 62, cy + 70);
  hud.font = 'bold 17px DejaVu Sans'; hud.fillStyle = '#ffb0b0'; hud.fillText('yakın el', cx - 90, cy + 98);
  hud.fillStyle = '#7ff0b0'; hud.fillText('uzak el ✓', cx + 92, cy + 40);
  // arkadan gelen motor (görüş konisine girince yeşil)
  const mz = cy + 150 - 40 * Math.sin(t * 2); const seen = k > 0.7;
  hud.fillStyle = seen ? '#2ec878' : '#888'; hud.beginPath(); hud.roundRect(cx - 150, mz - 26, 28, 52, 8); hud.fill();
  hud.font = 'bold 17px DejaVu Sans'; hud.fillStyle = seen ? '#7ff0b0' : '#aaa'; hud.fillText(seen ? 'MOTORU GÖRDÜN' : 'motor', cx - 136, mz + 50);
}

/* --- altyazı --- */
function captions(t) { const cap = document.getElementById('cap'); const L = TL.lines.find(l => t >= l.start - 0.1 && t <= l.start + l.dur + 0.3); const key = L ? L.id : '';
  if (cap.dataset.k !== key) { cap.dataset.k = key; cap.innerHTML = L ? L.words.map(w => `<span>${w[0]}</span>`).join(' ') : ''; } if (!L) return;
  [...cap.children].forEach((sp, i) => { const w = L.words[i]; const on = t >= w[1] - 0.05; const nx = L.words[i + 1] ? L.words[i + 1][1] - 0.05 : w[2] + 0.3; sp.className = (on ? 'on' : '') + (on && t < nx ? ' act' : ''); }); }

const SH = TL.shots; window.DUR = TL.dur;
const el = id => document.getElementById(id);
window.renderAt = function (t, cover) {
  if (window.DBG) { gl.visible = !window.DBG.nocar; bike.root.visible = !window.DBG.nobike; }
  captions(t); hud.clearRect(0, 0, W, H); vig.uniforms.time.value = t;
  const sh = SH.find(s => t >= s.start && t < s.end) || SH[SH.length - 1], lt = t - sh.start, k = lt / (sh.end - sh.start);
  let f = 0; for (const s of SH) { const d = Math.abs(t - s.start); if (s.start > 0 && d < 0.22) f = Math.max(f, 1 - d / 0.22); } if (t < 0.3) f = 1 - t / 0.3; if (t > TL.dur - 0.6) f = (t - TL.dur + 0.6) / 0.6;
  el('fade').style.opacity = clamp(f, 0, 1); ['big', 'poll', 'send'].forEach(i => el(i).style.opacity = 0); doSparks(false);
  let cam, look, fov = 40;
  if (sh.id === 1) {                       // geliş → kapı açılır → çarpma → donma
    const slow = lt < 2.6 ? lt : 2.6 + (lt - 2.6) * 0.3; const rt = Math.min(slow, T_HIT + 0.55);
    const b = bikeAt(rt); placeBike(b); setDoor(doorK(rt));
    if (b.hit && b.d < 0.5) doSparks(true, new T.Vector3(1.7, 0.6, DOORZ), t);
    const shake = b.hit ? Math.max(0, 0.6 - b.d) * 0.08 : 0;
    cam = [0.2 + Math.sin(t * 60) * shake, 1.5, CZ - 9]; look = [2.6, 0.8, CZ + 3]; fov = 38;
    if (slow > T_HIT + 0.22) el('big').style.opacity = ease((slow - T_HIT - 0.22) / 0.12);
  } else if (sh.id === 2) {                // üstten tekrar: 14 m/sn, 3 m, tepki 1 sn
    const L3 = TL.lines.find(l => l.id === 'L3'); const u = t - L3.start; const rt = u < 0 ? T_OPEN - 1.6 + (lt / (L3.start - sh.start)) * 1.3 : Math.min(T_HIT + 0.5, T_OPEN - 0.3 + u * 0.22); const b = bikeAt(Math.min(rt, T_HIT + 0.6)); placeBike(b); setDoor(doorK(rt));
    cam = [2.2, 17, DOORZ + 10]; look = [2.2, 0, DOORZ + 3.5]; fov = 46;
    camera.position.set(...cam); camera.lookAt(...look); camera.fov = fov; camera.updateProjectionMatrix(); camera.updateMatrixWorld();
    const pa = proj(1.0, 0, DOORZ), pb = proj(1.0, 0, DOORZ + 14);
    arrowLine(pb, pa, '#ffd23f', '1 SANİYE = 14 m');
    if (rt >= T_OPEN) { const p3 = proj(0.4, 0, DOORZ + 3); const p0 = proj(0.4, 0, DOORZ); arrowLine(p3, p0, '#ff5050', '3 m'); }
    const tt = Math.max(0, rt - T_OPEN); pill(rt < T_OPEN ? 'KAPI KAPALI' : rt < T_HIT ? `KAPI AÇILDI · ${tt.toFixed(2).replace('.', ',')} sn` : 'ÇARPMA: 0,22 sn', W / 2, 1080, rt < T_OPEN ? '#2a3440' : '#e3262f', '#fff', 30);
    if (rt > T_HIT) pill('TEPKİ SÜRESİ ≈ 1 sn → FRENE BASMADIN BİLE', W / 2, 1150, '#ffd23f', '#111', 22);
  } else if (sh.id === 3) {                // Hollanda usulü
    placeBike({ z: CZ + 30 - lt * 1.2, x: 1.9, lean: 0, yaw: 0, spin: lt * 8 }); setDoor(0);
    const k2 = clamp((lt - 4.2) / 2.0, 0, 1);
    cam = [0.6, 1.6, CZ + 5.5]; look = [CX - 0.6, 1.0, CZ]; fov = 40;
    dutchDiagram(k2, t);
  } else {                                 // anket + gönder
    const b = bikeAt(T_HIT + 0.55); placeBike(b); setDoor(1); const a = 0.5 + k * 0.6;
    cam = [1.9 + Math.cos(a) * -5.2, 2.6, DOORZ + Math.sin(a) * 5.2]; look = [2.4, 0.8, DOORZ]; fov = 42;
    el('poll').style.opacity = ease((lt - 1.2) / 0.4); el('send').style.opacity = ease((lt - 5.6) / 0.4);
  }
  if (cover) { ['big', 'poll', 'send'].forEach(i => el(i).style.opacity = 0); el('cap').style.display = 'none'; hud.clearRect(0, 0, W, H); }
  camera.position.set(...cam); camera.lookAt(...look); camera.fov = fov; camera.updateProjectionMatrix();
  if (window.COVER_CAM) { const C = window.COVER_CAM; camera.position.set(...C.p); camera.lookAt(...C.l); if (C.f) camera.fov = C.f; camera.updateProjectionMatrix(); }
  composer.render();
};
window.ready = true;
</script>
