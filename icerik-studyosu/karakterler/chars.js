/* Bulut ile Rüzgâr — 3D karakter kütüphanesi (TEK KAYNAK).
   Altın kural: her sahne karakterleri yalnızca buradan üretir. Renkler PALETTE'te sabittir;
   sahne kodu renk, saç, göz, kıyafet DEĞİŞTİREMEZ — sadece poz, ifade, konuşma, bakış verir. */
(function () {
  const T = THREE;

  /* ---------------- sabit renk paleti (model sheet ile birebir) ---------------- */
  const P = window.PALETTE = {
    outline: 0x1b1512,
    bulut:  { skin: 0xd69c74, skinDark: 0xb97e58, hair: 0x1e1916, iris: 0x4a2e1c, shirt: 0xefe6d4, pants: 0x3d4652, shoe: 0xf4f4f4, sole: 0xb8c0ca, glasses: 0x22252c },
    ruzgar: { skin: 0xf0c6a6, skinDark: 0xd7a183, hair: 0x141014, iris: 0x3b2517, lip: 0xc8343f, gold: 0xd4a43a, top: 0xf2ead8, jeans: 0x8fa9c4, shoe: 0x6b4632, bag: 0x1e1d22, shell: 0xfbf7ee },
    muhsin: { skin: 0xd9a27e, skinDark: 0xbc8462, hair: 0xb9b6b0, hairDark: 0x7d7a76, iris: 0x4a2e1c, polo: 0xf6f6f2, pants: 0x4a4f57, shoe: 0x5b3a26 },
    saadet: { skin: 0xf0c8a8, skinDark: 0xd6a586, iris: 0x4a3426, scarf: 0x667795, scarfLight: 0xa9b6cc, tunicBlue: 0x7fa3dd, pants: 0xf7f5f0, shoe: 0xe9e2d6, gold: 0xd4a43a, glasses: 0x22252c },
    defne:  { skin: 0xf3cdb0, skinDark: 0xdba98b, hair: 0x4a2e22, iris: 0x4a2e1c, lip: 0xd0646b, hoodie: 0x1d1d22, zipper: 0xc9cdd3, tee: 0xffffff, stripe: 0x2a3550, pants: 0x9aa0a8, shoe: 0xf2f2f2, silver: 0xd9dde3 },
    patpat: { white: 0xfbfaf6, orange: 0xe39a4d, orangeLight: 0xf3c48e, iris: 0xc8902a, nose: 0xf0a3a8, innerEar: 0xf3b9bd },
    tik:    { brass: 0xc9973a, brassDark: 0x8a6420, face: 0xfbf6ea },
    turuncu:{ body: 0xf26b1d, dark: 0x1e1d22 }
  };

  /* ---------------- malzemeler ---------------- */
  const gradTex = (() => {
    const d = new Uint8Array([110, 110, 110, 255, 185, 185, 185, 255, 255, 255, 255, 255]);
    const t = new T.DataTexture(d, 3, 1, T.RGBAFormat);
    t.minFilter = t.magFilter = T.NearestFilter; t.needsUpdate = true; return t;
  })();
  const matCache = {};
  function M(color, extra) {
    const key = color + JSON.stringify(extra || {});
    if (!extra && matCache[key]) return matCache[key];
    const m = new T.MeshToonMaterial(Object.assign({ color, gradientMap: gradTex }, extra || {}));
    if (!extra) matCache[key] = m;
    return m;
  }
  const B = c => new T.MeshBasicMaterial({ color: c });
  const OUT = new T.MeshBasicMaterial({ color: P.outline, side: T.BackSide });

  function canvasTex(w, h, draw) {
    const c = document.createElement("canvas"); c.width = w; c.height = h;
    draw(c.getContext("2d"), w, h);
    const t = new T.CanvasTexture(c); t.colorSpace = T.SRGBColorSpace; t.anisotropy = 4; return t;
  }
  const hex = n => "#" + n.toString(16).padStart(6, "0");

  /* mesh + ters-kabuk kontur */
  function part(geo, mat, parent, pos, scl, rot, ow) {
    const m = new T.Mesh(geo, mat);
    if (pos) m.position.set(pos[0], pos[1], pos[2]);
    if (scl) m.scale.set(scl[0], scl[1], scl[2]);
    if (rot) m.rotation.set(rot[0], rot[1], rot[2]);
    if (ow !== 0) {
      geo.computeBoundingSphere();
      const r = geo.boundingSphere.radius || 1;
      const o = new T.Mesh(geo, OUT); o.scale.setScalar(1 + (ow || 0.022) / r);
      o.position.copy(geo.boundingSphere.center).multiplyScalar(-(o.scale.x - 1));
      m.add(o);
    }
    parent.add(m); return m;
  }
  const S = (r, w, h) => new T.SphereGeometry(r, w || 32, h || 20);
  const C = (r, l) => new T.CapsuleGeometry(r, l, 8, 18);
  const Cy = (rt, rb, h, s) => new T.CylinderGeometry(rt, rb, h, s || 28);
  const Bx = (x, y, z) => new T.BoxGeometry(x, y, z);

  /* iki nokta arasına silindir (askı, kayış) */
  function rod(parent, a, b, r, mat) {
    const va = new T.Vector3(...a), vb = new T.Vector3(...b);
    const len = va.distanceTo(vb);
    const m = new T.Mesh(Cy(r, r, len, 10), mat);
    m.position.copy(va).add(vb).multiplyScalar(0.5);
    m.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), vb.clone().sub(va).normalize());
    parent.add(m); return m;
  }

  /* ---------------- kafa & yüz ---------------- */
  const R = 0.5, HS = [1, 1.05, 0.95];
  const surfZ = (x, y) => HS[2] * R * Math.sqrt(Math.max(0, 1 - (x / R) ** 2 - (y / (HS[1] * R)) ** 2));

  function buildHead(c, opt) {
    const head = new T.Group();
    const skin = M(c.skin);
    part(S(R, 40, 28), skin, head, [0, 0, 0], HS);
    if (!opt.noEars) for (const s of [-1, 1]) part(S(0.09), skin, head, [s * 0.52, -0.04, -0.02], [0.5, 1, 0.75]);
    part(S(0.05), M(c.skinDark), head, [0, -0.07, surfZ(0, -0.07) + 0.012], [1, 0.9, 0.8], null, 0);
    if (opt.blush) for (const s of [-1, 1]) {
      const b = new T.Mesh(S(0.07), new T.MeshBasicMaterial({ color: 0xe9867d, transparent: true, opacity: 0.35 }));
      b.position.set(s * 0.25, -0.1, surfZ(0.25, -0.1) - 0.01); b.scale.set(1, 0.6, 0.3); head.add(b);
    }
    const face = buildFace(head, c, opt);
    return { head, face };
  }

  function buildFace(head, c, opt) {
    const f = { eyes: [], brows: [], mouths: {}, base: {} };
    const ey = 0.03;
    for (const s of [-1, 1]) {
      const x = s * 0.17, g = new T.Group();
      g.position.set(x, ey, surfZ(x, ey) - 0.025);
      g.rotation.y = s * 0.33;
      part(S(0.092), B(0xffffff), g, [0, 0, 0], [1, 1.2, 0.5], null, 0.012);
      part(S(0.062), M(c.iris), g, [0, -0.005, 0.03], [1, 1.12, 0.45], null, 0);
      part(S(0.036), B(0x111111), g, [0, -0.005, 0.05], [1, 1.1, 0.4], null, 0);
      part(S(0.019), B(0xffffff), g, [0.024, 0.03, 0.064], [1, 1, 0.5], null, 0);
      if (opt.lashes) {
        const l = part(Bx(0.07, 0.018, 0.02), B(0x111111), g, [s * 0.075, 0.09, 0.02], null, [0, 0, s * 0.6], 0);
        const l2 = part(Bx(0.16, 0.016, 0.02), B(0x111111), g, [0, 0.11, 0.01], null, [0, 0, 0], 0);
      }
      head.add(g); f.eyes.push(g);
      const br = part(C(opt.thickBrows ? 0.026 : 0.017, 0.11), M(opt.browColor || c.hair || 0x222222), head,
        [s * 0.17, 0.19, surfZ(s * 0.17, 0.19) + 0.005], null, [0, 0, Math.PI / 2], 0);
      br.userData.s = s; f.brows.push(br);
    }
    const my = -0.21, mz = surfZ(0, my);
    const lip = opt.lip;
    const mk = (geo, mat, pos, scl, rot) => { const m = part(geo, mat, head, pos, scl, rot, 0); m.visible = false; return m; };
    f.mouths.smile = mk(new T.TorusGeometry(0.075, lip ? 0.02 : 0.015, 8, 20, Math.PI), M(lip || 0x5a2328), [0, my + 0.03, mz], null, [-0.25, 0, Math.PI]);
    f.mouths.frown = mk(new T.TorusGeometry(0.06, lip ? 0.018 : 0.014, 8, 20, Math.PI), M(lip || 0x5a2328), [0, my - 0.04, mz - 0.005], null, [-0.25, 0, 0]);
    f.mouths.flat = mk(C(lip ? 0.018 : 0.014, 0.08), M(lip || 0x5a2328), [0.02, my, mz], null, [0, 0, Math.PI / 2 + 0.12]);
    const open = new T.Group(); open.position.set(0, my - 0.01, mz - 0.01); open.rotation.x = -0.25; head.add(open);
    part(S(0.08), B(0x4a1a20), open, [0, 0, 0], [1, 0.75, 0.35], null, 0);
    part(S(0.05), M(0xe77c80), open, [0, -0.03, 0.01], [1, 0.5, 0.3], null, 0);
    part(Bx(0.1, 0.022, 0.02), B(0xffffff), open, [0, 0.042, 0.02], null, null, 0);
    if (lip) part(new T.TorusGeometry(0.075, 0.018, 8, 24), M(lip), open, [0, 0, 0.012], [1, 0.75, 1], null, 0);
    open.visible = false; f.mouths.open = open;
    const o = new T.Group(); o.position.set(0, my - 0.02, mz - 0.01); o.rotation.x = -0.25; head.add(o);
    part(S(0.05), B(0x4a1a20), o, [0, 0, 0], [0.9, 1.1, 0.35], null, 0);
    if (lip) part(new T.TorusGeometry(0.05, 0.016, 8, 24), M(lip), o, [0, 0, 0.01], [0.9, 1.1, 1], null, 0);
    o.visible = false; f.mouths.o = o;
    return f;
  }

  /* ifade sistemi */
  function setFace(f, st) {
    const expr = st.expr || "normal";
    const talk = st.talk ? (Math.sin(st.t * 23) + Math.sin(st.t * 13.7) > 0.2) : false;
    for (const k in f.mouths) f.mouths[k].visible = false;
    let eyeS = 1, browY = 0.19, browRot = 0.06, browInner = 0;
    let mouth = "smile";
    if (expr === "saskin") { eyeS = 1.18; browY = 0.25; mouth = "o"; }
    if (expr === "uzgun") { browInner = 0.35; mouth = "frown"; }
    if (expr === "dusunceli") { mouth = "flat"; }
    if (expr === "gulen") { eyeS = 0.4; browY = 0.21; mouth = "open"; }
    if (talk) mouth = (expr === "saskin") ? "o" : "open";
    if (st.talk && !talk && expr === "saskin") mouth = "o";
    f.mouths[mouth].visible = true;
    if (mouth === "open") f.mouths.open.scale.y = expr === "gulen" ? 1.1 : 0.85;
    // göz kırpma
    const blinkPhase = ((st.t + (st.blinkOffset || 0)) % 3.4);
    const blink = blinkPhase < 0.12 ? 0.12 : 1;
    f.eyes.forEach(e => { e.scale.set(eyeS > 1 ? eyeS : 1, (expr === "gulen" ? 0.4 : eyeS) * blink, 1); });
    f.brows.forEach(b => {
      const s = b.userData.s;
      let y = browY, r = Math.PI / 2 + s * browRot;
      if (expr === "dusunceli" && s > 0) y += 0.05;
      if (browInner) r = Math.PI / 2 - s * browInner;
      b.position.y = y; b.position.z = surfZ(s * 0.17, y) + 0.005; b.rotation.z = r;
    });
  }

  /* ---------------- gövde ---------------- */
  function buildBody(c, o) {
    const root = new T.Group();
    const body = new T.Group(); root.add(body);
    const legLen = o.legLen || 0.5;
    // bacaklar (kalça ve diz pivotlu: ayakta / oturma / sürüş pozları)
    const legs = [];
    for (const s of [-1, 1]) {
      const hip = new T.Group(); hip.position.set(s * 0.17, 0.8, 0); body.add(hip);
      const knee = new T.Group(); knee.position.set(0, -0.4, 0); hip.add(knee);
      if (o.wideLegs) { part(Cy(0.15, 0.17, 0.44), M(o.pants), hip, [0, -0.2, 0]); part(Cy(0.17, 0.2, 0.36), M(o.pants), knee, [0, -0.13, 0]); }
      else { part(C(0.145, 0.24), M(o.pants), hip, [0, -0.2, 0]); part(C(0.14, 0.2), M(o.pants), knee, [0, -0.13, 0]); }
      part(S(0.16), M(o.shoe), knee, [0.01 * s, -0.32, 0.07], [0.95, 0.62, 1.45]);
      if (o.sole) part(Cy(0.15, 0.15, 0.03), M(o.sole), knee, [0.01 * s, -0.375, 0.07], [0.95, 1, 1.45], null, 0);
      legs.push({ hip, knee, s });
    }
    // gövde
    const tw = o.torsoW || 0.36;
    const torso = part(C(tw, 0.42), o.torsoMat || M(o.shirt), body, [0, 1.25, 0], [1, 1, 0.72]);
    // boyun
    part(Cy(0.1, 0.11, 0.26), M(c.skinDark), body, [0, 1.74, 0], null, null, 0.015);
    // kollar (omuzdan pivot)
    const arms = [];
    for (const s of [-1, 1]) {
      const piv = new T.Group(); piv.position.set(s * (tw + 0.07), 1.58, 0); body.add(piv);
      piv.rotation.z = s * 0.13;
      part(C(0.1, 0.26), o.sleeveMat || M(o.sleeve), piv, [0, -0.2, 0]);
      const fore = new T.Group(); fore.position.set(0, -0.36, 0); piv.add(fore);
      part(C(0.09, 0.24), o.foreMat || M(o.fore), fore, [0, -0.17, 0]);
      part(S(0.1), M(c.skin), fore, [0, -0.38, 0.01], [0.9, 1, 0.8]);
      piv.userData = { s, fore }; arms.push(piv);
    }
    // kafa
    const { head, face } = buildHead(c, o.headOpt || {});
    const headPivot = new T.Group(); headPivot.position.set(0, 2.28, 0); body.add(headPivot);
    headPivot.add(head);
    return { root, body, torso, arms, head, headPivot, face, tw, legs };
  }

  /* saç kabuğu: önde yüz açıklığı, yanlar + arka kapalı */
  function hairShell(head, mat, o) {
    o = o || {};
    const r = R * 1.07, sideT = o.sideT || 0.47, backT = o.backT || 0.7, gap = o.gap || 2.1;
    const sm = mat.clone(); sm.side = T.DoubleSide;
    part(new T.SphereGeometry(r, 48, 24, 0, Math.PI * 2, 0, Math.PI * (o.topT || 0.3)), sm, head, [0, 0.02, 0], HS);
    part(new T.SphereGeometry(r, 48, 24, Math.PI / 2 + gap / 2, Math.PI * 2 - gap, 0, Math.PI * sideT), sm, head, [0, 0.02, 0], HS);
    part(new T.SphereGeometry(r * 0.995, 48, 24, Math.PI * 1.5 - 1.25, 2.5, 0, Math.PI * backT), sm, head, [0, 0.02, 0], HS);
  }
  function shortHair(head, color) {
    const mat = M(color);
    hairShell(head, mat, { sideT: 0.45, backT: 0.7 });
    return mat;
  }

  function sunglasses(parent) {
    const g = new T.Group();
    const m = M(P.bulut.glasses);
    for (const s of [-1, 1]) {
      part(Bx(0.2, 0.12, 0.04), m, g, [s * 0.12, 0, 0], null, null, 0.008);
      const hl = part(Bx(0.06, 0.02, 0.01), B(0x6d7280), g, [s * 0.12 - 0.04, 0.03, 0.023], null, null, 0);
      part(Bx(0.02, 0.025, 0.4), m, g, [s * 0.235, 0.03, -0.19], null, null, 0);
    }
    part(Bx(0.06, 0.02, 0.02), m, g, [0, 0.03, 0], null, null, 0);
    parent.add(g); return g;
  }
  const GL_UP = { p: [0, 0.53, 0.3], r: [-0.85, 0, 0] }, GL_DOWN = { p: [0, 0.035, 0.53], r: [0.05, 0, 0] };
  function placeGlasses(g, k) {
    const e = k * k * (3 - 2 * k);
    g.position.set(0, GL_UP.p[1] + (GL_DOWN.p[1] - GL_UP.p[1]) * e, GL_UP.p[2] + (GL_DOWN.p[2] - GL_UP.p[2]) * e);
    g.rotation.x = GL_UP.r[0] + (GL_DOWN.r[0] - GL_UP.r[0]) * e;
  }

  /* ortak animasyon güncelleyici */
  function animate(ch, st) {
    const t = st.t || 0;
    ch.body.position.y = Math.sin(t * 2.1 + (ch.phase || 0)) * 0.012;
    ch.torso.scale.y = 1 + Math.sin(t * 2.1 + (ch.phase || 0)) * 0.012;
    ch.headPivot.rotation.y = st.look || 0;
    ch.headPivot.rotation.x = st.nod || 0;
    ch.headPivot.rotation.z = Math.sin(t * 1.3 + (ch.phase || 0)) * 0.025 + (st.tilt || 0);
    const wave = st.wave ? Math.sin(t * 9) * 0.35 : 0;
    ch.arms.forEach(a => {
      const s = a.userData.s;
      a.rotation.z = s * 0.13 + (st.talk ? Math.sin(t * 3 + s) * 0.04 : 0);
      a.rotation.x = 0;
      a.userData.fore.rotation.x = 0;
    });
    if (st.wave) { const a = ch.arms[1]; a.rotation.z = 2.5 + wave; a.userData.fore.rotation.x = -0.2; }
    if (st.point) { const a = ch.arms[0]; a.rotation.x = -1.2; a.rotation.z = -0.25; }
    if (ch.legs) ch.legs.forEach(l => {
      l.hip.rotation.set(st.sit ? -1.45 : 0, 0, st.sit ? l.s * 0.18 : 0);
      l.knee.rotation.x = st.sit ? 1.25 : 0;
    });
    if (st.ride) ch.arms.forEach(a => { const s = a.userData.s; a.rotation.x = -1.05; a.rotation.z = s * 0.32; a.userData.fore.rotation.x = -0.35; });
    if (st.sit) { ch.body.rotation.x = st.ride ? 0.18 : 0; }
    if (ch.helmet) { ch.helmet.visible = !!st.helmet; if (ch.glasses) ch.glasses.visible = !st.helmet; }
    setFace(ch.face, { ...st, blinkOffset: ch.phase });
    if (ch.extra) ch.extra(st);
  }

  /* kask: yüz penceresi açık (vizör yukarıda) tam kask */
  function helmet(head, color, accent) {
    const g = new T.Group(); head.add(g);
    const hm = M(color, { side: T.DoubleSide }), r = R * 1.24, gap = 1.75;
    part(new T.SphereGeometry(r, 48, 28, 0, Math.PI * 2, 0, Math.PI * 0.27), hm, g, [0, 0.03, -0.02], [1, 1.04, 1.05]);
    part(new T.SphereGeometry(r, 48, 28, Math.PI / 2 + gap / 2, Math.PI * 2 - gap, Math.PI * 0.27, Math.PI * 0.47), hm, g, [0, 0.03, -0.02], [1, 1.04, 1.05]);
    part(new T.SphereGeometry(r, 48, 28, 0, Math.PI * 2, Math.PI * 0.74, Math.PI * 0.12), hm, g, [0, 0.03, -0.02], [1, 1.04, 1.05]);
    // kaldırılmış füme vizör
    part(new T.SphereGeometry(r * 1.03, 40, 16, Math.PI / 2 - 0.95, 1.9, Math.PI * 0.16, Math.PI * 0.13), new T.MeshToonMaterial({ color: 0x2a2f38, gradientMap: gradTex, side: T.DoubleSide }), g, [0, 0.03, -0.02], [1, 1.04, 1.05], null, 0.01);
    // şerit
    if (accent) part(new T.SphereGeometry(r * 1.005, 48, 8, 0, Math.PI * 2, Math.PI * 0.05, Math.PI * 0.035), M(accent, { side: T.DoubleSide }), g, [0, 0.03, -0.02], [1, 1.04, 1.05], null, 0);
    g.visible = false; return g;
  }

  /* ================= KARAKTERLER ================= */
  const CH = window.CHARACTERS = {};

  /* -------- BULUT -------- */
  CH.bulut = function () {
    const c = P.bulut;
    const b = buildBody(c, { pants: c.pants, shoe: c.shoe, sole: c.sole, shirt: c.shirt, sleeve: c.shirt, fore: c.skin, headOpt: { thickBrows: true, browColor: c.hair } });
    shortHair(b.head, c.hair);
    // kabarık perçem
    part(S(0.3), M(c.hair), b.head, [0.04, 0.44, 0.02], [1.05, 0.45, 0.85], [0.3, 0, -0.15]);
    part(S(0.22), M(c.hair), b.head, [-0.2, 0.4, 0.05], [1, 0.45, 1], [0.2, 0, 0.3]);
    // açık yaka + V
    part(S(0.09), M(c.skinDark), b.body, [0, 1.69, 0.215], [0.8, 1.1, 0.3], null, 0);
    for (const s of [-1, 1]) part(Bx(0.17, 0.05, 0.14), M(0xe2d6bf), b.body, [s * 0.11, 1.73, 0.17], null, [0.5, s * 0.5, s * 0.75], 0.012);
    for (const y of [1.45, 1.27, 1.09]) part(S(0.022), M(0xc9bba0), b.body, [0, y, 0.262], [1, 1, 0.5], null, 0);
    // kıvrık kol kıvrımı
    b.arms.forEach(a => part(new T.TorusGeometry(0.1, 0.035, 8, 20), M(0xe2d6bf), a, [0, -0.36, 0], null, [Math.PI / 2, 0, 0], 0.01));
    const glasses = sunglasses(b.head);
    placeGlasses(glasses, 0);
    const hel = helmet(b.head, 0xf4f4f2, 0x1e1e22);
    const ch = Object.assign(b, { name: "Bulut", phase: 0.3, glasses, helmet: hel });
    ch.extra = st => placeGlasses(glasses, st.glasses || 0);
    ch.update = st => animate(ch, st);
    return ch;
  };

  /* -------- RÜZGÂR -------- */
  CH.ruzgar = function () {
    const c = P.ruzgar;
    const knit = canvasTex(256, 256, (g, w, h) => {
      g.fillStyle = hex(c.top); g.fillRect(0, 0, w, h);
      g.fillStyle = "#dccfb4";
      for (let y = 4; y < h; y += 10) for (let x = (y / 10 % 2) * 5 + 3; x < w; x += 10) { g.beginPath(); g.arc(x, y, 2.2, 0, 7); g.fill(); }
    });
    knit.wrapS = knit.wrapT = T.RepeatWrapping; knit.repeat.set(3, 2);
    const b = buildBody(c, {
      torsoW: 0.33, pants: c.jeans, wideLegs: true, shoe: c.shoe, torsoMat: M(0xffffff, { map: knit }),
      sleeve: c.skin, fore: c.skin, headOpt: { lashes: true, lip: c.lip, blush: true, browColor: c.hair }
    });
    // omuz askıları
    for (const s of [-1, 1]) part(Bx(0.06, 0.2, 0.05), M(c.top), b.body, [s * 0.16, 1.66, 0.13], null, [0.3, 0, 0], 0.01);
    // saç: üst kapak + ön perçem
    const hm = M(c.hair);
    hairShell(b.head, hm, { sideT: 0.62, backT: 0.75, gap: 2.2 });
    part(S(0.26), hm, b.head, [0.16, 0.36, 0.22], [1.1, 0.42, 0.7], [0.4, 0, 0.35]);
    // rüzgârda savrulan saç kütlesi (pivot: başın arkası-üstü)
    const wind = new T.Group(); wind.position.set(0, 0.2, -0.15); b.head.add(wind);
    part(C(0.34, 0.85), hm, wind, [-0.12, -0.72, -0.12], [1.15, 1, 0.55], [0, 0, -0.22]);
    const strands = [];
    [[-0.42, -0.5, -0.2, -0.95, 0.13, 0.5], [-0.42, -0.95, -0.25, -0.8, 0.11, 0.45]].forEach(([x, y, z, rz, r, l], i) => {
      const s = part(C(r, l), hm, wind, [x, y, z], [1, 1, 0.6], [0, 0, rz]); s.userData.base = rz; s.userData.i = i; strands.push(s);
    });
    // sağ omuza düşen tutam (önden görünür)
    part(C(0.11, 0.6), hm, b.head, [0.38, -0.5, 0.05], [1, 1, 0.7], [0, 0, 0.12]);
    // altın halka küpeler
    for (const s of [-1, 1]) part(new T.TorusGeometry(0.065, 0.014, 10, 28), M(c.gold, { emissive: 0x3a2a00 }), b.head, [s * 0.5, -0.2, 0.02], null, [0, Math.PI / 2, 0], 0);
    // deniz kabuğu kolye
    for (let i = 0; i <= 8; i++) {
      const a = -Math.PI * 0.35 + (i / 8) * Math.PI * 0.7;
      part(S(0.025), M(c.shell), b.body, [Math.sin(a) * 0.15, 1.62 - Math.cos(a) * 0.04 - Math.abs(Math.sin(a)) * 0.0, Math.cos(a) * 0.17 + 0.06], [1, 0.75, 0.6], null, 0.006);
    }
    // çapraz çanta
    rod(b.body, [0.27, 1.72, 0.17], [-0.28, 0.95, 0.27], 0.022, M(c.bag));
    part(Bx(0.28, 0.2, 0.09), M(c.bag), b.body, [-0.37, 0.88, 0.16], null, [0, 0.3, 0.05], 0.012);
    const hel = helmet(b.head, 0x6f747b, 0x2b2d31);
    const ch = Object.assign(b, { name: "Rüzgâr", phase: 1.7, wind, strands, helmet: hel });
    ch.extra = st => {
      const t = st.t || 0, k = st.windStrength == null ? 1 : st.windStrength;
      wind.rotation.z = (Math.sin(t * 2.4) * 0.06 + 0.04) * k;
      wind.rotation.x = Math.sin(t * 1.7) * 0.04 * k;
      strands.forEach(s => s.rotation.z = s.userData.base + Math.sin(t * 3.1 + s.userData.i) * 0.12 * k);
    };
    ch.update = st => animate(ch, st);
    return ch;
  };

  /* -------- MUHSİN DEDE -------- */
  CH.muhsin = function () {
    const c = P.muhsin;
    const b = buildBody(c, { torsoW: 0.4, pants: c.pants, shoe: c.shoe, shirt: c.polo, sleeve: c.polo, fore: c.skin, headOpt: { thickBrows: true, browColor: c.hairDark } });
    b.torso.scale.set(1.04, 1, 0.8);
    shortHair(b.head, c.hair);
    // yana taranmış dalgalı üst
    part(S(0.3), M(c.hair), b.head, [0.05, 0.42, 0.1], [1.15, 0.42, 0.95], [0.2, 0, -0.1]);
    part(S(0.2), M(c.hairDark), b.head, [-0.3, 0.3, -0.05], [0.8, 0.5, 1], [0, 0, 0.4], 0.012);
    // polo yaka + düğmeli pat
    for (const s of [-1, 1]) part(Bx(0.2, 0.05, 0.16), M(0xffffff), b.body, [s * 0.12, 1.75, 0.15], null, [0.4, s * 0.45, s * 0.6], 0.012);
    part(Bx(0.07, 0.25, 0.02), M(0xececE6), b.body, [0, 1.6, 0.285], null, null, 0.008);
    for (const y of [1.66, 1.56]) part(S(0.018), M(0xd9d9d0), b.body, [0, y, 0.3], [1, 1, 0.5], null, 0);
    // kısa kol ağzı
    b.arms.forEach(a => part(Cy(0.115, 0.115, 0.05), M(0xffffff), a, [0, -0.35, 0], null, null, 0.01));
    const ch = Object.assign(b, { name: "Muhsin Dede", phase: 2.6 });
    ch.update = st => animate(ch, st);
    return ch;
  };

  /* -------- SAADET HANIM (Muhsin'in eşi) -------- */
  CH.saadet = function () {
    const c = P.saadet;
    const tunic = canvasTex(512, 512, (g, w, h) => {
      g.fillStyle = "#ffffff"; g.fillRect(0, 0, w, h);
      g.strokeStyle = hex(c.tunicBlue); g.lineWidth = 11; g.lineCap = "round";
      for (let i = -4; i < 14; i++) {
        g.beginPath();
        for (let x = -20; x <= w + 20; x += 8) {
          const y = i * 40 + Math.sin(x / 34 + i) * 14 + (x * 0.25);
          x === -20 ? g.moveTo(x, y) : g.lineTo(x, y);
        }
        g.stroke();
      }
    });
    tunic.wrapS = tunic.wrapT = T.RepeatWrapping; tunic.repeat.set(2, 1.5);
    const scarfTex = canvasTex(256, 256, (g, w, h) => {
      g.fillStyle = hex(c.scarf); g.fillRect(0, 0, w, h);
      g.fillStyle = hex(c.scarfLight);
      for (let y = 8; y < h; y += 22) for (let x = (y / 22 % 2) * 11 + 6; x < w; x += 22) { g.beginPath(); g.ellipse(x, y, 5, 3, 0.6, 0, 7); g.fill(); }
    });
    scarfTex.wrapS = scarfTex.wrapT = T.RepeatWrapping; scarfTex.repeat.set(3, 2);
    const tm = M(0xffffff, { map: tunic }), sm = M(0xffffff, { map: scarfTex, side: T.DoubleSide });
    const b = buildBody(c, { torsoW: 0.38, pants: c.pants, wideLegs: true, shoe: c.shoe, torsoMat: tm, sleeveMat: tm, foreMat: tm, headOpt: { lashes: true, noEars: true, blush: true, browColor: 0x3a2a20 } });
    // tunik eteği (dizlere kadar)
    part(Cy(0.37, 0.47, 0.6, 32), tm, b.body, [0, 0.82, 0], [1, 1, 0.8]);
    // başörtüsü: yüz açıklığı olan küre + tepe kapağı + boyun örtüsü
    const gap = 1.7;
    part(new T.SphereGeometry(R * 1.13, 48, 28, Math.PI / 2 + gap / 2, Math.PI * 2 - gap), sm, b.head, [0, 0.03, -0.05], [1, 1.06, 1]);
    part(new T.SphereGeometry(R * 1.13, 48, 28, 0, Math.PI * 2, 0, Math.PI * 0.27), sm, b.head, [0, 0.03, -0.05], [1, 1.06, 1]);
    part(Cy(0.36, 0.5, 0.5, 32), sm, b.head, [0, -0.55, -0.04], [1, 1, 0.82]);
    part(S(0.36), sm, b.head, [0, -0.36, 0.05], [1.05, 0.5, 0.85]);
    // güneş gözlüğü başörtüsünün üstünde
    const g = sunglasses(b.head); g.position.set(0, 0.55, 0.12); g.rotation.x = -0.75;
    // altın saat (sol bilek)
    part(new T.TorusGeometry(0.095, 0.025, 8, 20), M(c.gold, { emissive: 0x3a2a00 }), b.arms[0].userData.fore, [0, -0.29, 0], null, [Math.PI / 2, 0, 0], 0);
    part(Cy(0.05, 0.05, 0.03, 20), M(0xf7f1e2), b.arms[0].userData.fore, [0, -0.29, 0.1], null, [Math.PI / 2, 0, 0], 0.008);
    const ch = Object.assign(b, { name: "Saadet Hanım", phase: 3.1 });
    ch.update = st => animate(ch, st);
    return ch;
  };

  /* -------- DEFNE (genç kız) -------- */
  CH.defne = function () {
    const c = P.defne;
    const tee = canvasTex(64, 64, (g, w, h) => { g.fillStyle = "#fff"; g.fillRect(0, 0, w, h); g.fillStyle = hex(c.stripe); for (let y = 0; y < h; y += 16) g.fillRect(0, y, w, 5); });
    const b = buildBody(c, { torsoW: 0.34, pants: c.pants, shoe: c.shoe, shirt: c.hoodie, sleeve: c.hoodie, fore: c.hoodie, legLen: 0.45, headOpt: { lashes: true, lip: c.lip, blush: true, browColor: c.hair } });
    b.root.scale.setScalar(0.95);
    // fermuar + V'de çizgili tişört
    part(Bx(0.025, 0.85, 0.01), M(c.zipper), b.body, [0.0, 1.22, 0.258], null, null, 0);
    part(S(0.13), M(0xffffff, { map: tee }), b.body, [0, 1.64, 0.18], [1, 1.2, 0.5], null, 0.01);
    for (const s of [-1, 1]) part(Bx(0.14, 0.32, 0.06), M(c.hoodie), b.body, [s * 0.12, 1.6, 0.2], null, [0.1, 0, s * 0.25], 0.012);
    // uzun kahverengi saç, ortadan ayrık, omuzların önüne dökülen
    const hm = M(c.hair);
    hairShell(b.head, hm, { sideT: 0.62, backT: 0.75, gap: 2.2 });
    part(C(0.36, 0.9), hm, b.head, [0, -0.75, -0.2], [1.2, 1, 0.5]);
    for (const s of [-1, 1]) {
      part(C(0.12, 0.85), hm, b.head, [s * 0.42, -0.6, 0.06], [1, 1, 0.7], [0, 0, s * 0.06]);
      part(S(0.25), hm, b.head, [s * 0.2, 0.38, 0.2], [1, 0.4, 0.7], [0.4, 0, s * 0.4]);
    }
    // büyük gümüş halka küpeler
    for (const s of [-1, 1]) part(new T.TorusGeometry(0.11, 0.013, 10, 32), M(c.silver, { emissive: 0x222222 }), b.head, [s * 0.5, -0.26, 0.04], null, [0, Math.PI / 2, 0], 0);
    const ch = Object.assign(b, { name: "Defne", phase: 0.9 });
    ch.update = st => animate(ch, st);
    return ch;
  };

  /* -------- PATPAT (kedi) -------- */
  CH.patpat = function () {
    const c = P.patpat;
    const root = new T.Group(), body = new T.Group(); root.add(body);
    // UV: u=0.25 → +z (ön). Başın üstü turuncu, ortada beyaz şerit (alın akıtması)
    const headTex = canvasTex(512, 256, (g, w, h) => {
      g.fillStyle = hex(c.white); g.fillRect(0, 0, w, h);
      g.fillStyle = hex(c.orange);
      g.beginPath(); g.moveTo(0, 0); g.lineTo(w, 0); g.lineTo(w, h * 0.5); g.quadraticCurveTo(w * 0.75, h * 0.62, w * 0.5, h * 0.5); g.lineTo(0, h * 0.5); g.closePath(); g.fill();
      // ön tarafta: göz hizasına kadar turuncu, ortada beyaz akıtma
      g.beginPath(); g.ellipse(w * 0.25 - 62, h * 0.38, 70, 46, 0, 0, 7); g.ellipse(w * 0.25 + 62, h * 0.38, 70, 46, 0, 0, 7); g.fill();
      g.fillStyle = hex(c.white);
      g.beginPath(); g.moveTo(w * 0.25 - 10, 0); g.lineTo(w * 0.25 + 10, 0); g.lineTo(w * 0.25 + 30, h * 0.6); g.lineTo(w * 0.25 - 30, h * 0.6); g.closePath(); g.fill();
      g.fillRect(w * 0.25 - 120, h * 0.47, 240, h);
    });
    const bodyTex = canvasTex(256, 128, (g, w, h) => {
      g.fillStyle = hex(c.white); g.fillRect(0, 0, w, h);
      g.fillStyle = hex(c.orange); g.beginPath(); g.ellipse(w * 0.75, h * 0.3, 60, 30, 0, 0, 7); g.fill();
    });
    part(S(0.36), M(0xffffff, { map: bodyTex }), body, [0, 0.36, 0], [0.92, 1.05, 1.05]);
    // ön patiler
    for (const s of [-1, 1]) { part(C(0.075, 0.22), M(c.white), body, [s * 0.11, 0.2, 0.25]); part(S(0.085), M(c.white), body, [s * 0.11, 0.05, 0.3], [1, 0.6, 1.2]); }
    for (const s of [-1, 1]) part(S(0.14), M(c.white), body, [s * 0.22, 0.12, -0.05], [0.8, 0.6, 1.3]);
    // kuyruk: halkalı
    for (let i = 0; i < 9; i++) {
      const a = i / 8;
      part(S(0.075 - a * 0.015), M(i % 2 ? c.orangeLight : c.orange), body, [-0.28 - Math.sin(a * 2.2) * 0.25, 0.06 + a * 0.12, -0.15 + a * 0.42], null, null, 0.01);
    }
    const headPivot = new T.Group(); headPivot.position.set(0, 0.86, 0.05); body.add(headPivot);
    const head = new T.Group(); headPivot.add(head);
    part(S(0.3, 48, 32), M(0xffffff, { map: headTex }), head, [0, 0, 0], [1.08, 0.95, 0.95]);
    // kulaklar
    for (const s of [-1, 1]) {
      part(new T.ConeGeometry(0.11, 0.24, 20), M(c.orange), head, [s * 0.17, 0.27, -0.02], [1, 1, 0.55], [0, 0, -s * 0.28]);
      part(new T.ConeGeometry(0.07, 0.17, 20), M(c.innerEar), head, [s * 0.165, 0.25, 0.025], [1, 1, 0.3], [0, 0, -s * 0.28], 0);
    }
    // ağız çevresi
    for (const s of [-1, 1]) part(S(0.08), M(c.white), head, [s * 0.06, -0.1, 0.24], [1, 0.8, 0.8], null, 0.01);
    part(S(0.035), M(c.nose), head, [0, -0.05, 0.3], [1.2, 0.8, 0.6], null, 0);
    // gözler (kehribar)
    const eyes = [];
    for (const s of [-1, 1]) {
      const g = new T.Group(); g.position.set(s * 0.12, 0.04, 0.245); g.rotation.y = s * 0.35; head.add(g);
      part(S(0.065), M(c.iris), g, [0, 0, 0], [1, 0.95, 0.5], null, 0.01);
      part(S(0.03), B(0x111111), g, [0, 0, 0.025], [0.6, 1.3, 0.4], null, 0);
      part(S(0.014), B(0xffffff), g, [0.02, 0.025, 0.035], null, null, 0);
      eyes.push(g);
    }
    // bıyıklar
    for (const s of [-1, 1]) for (const k of [-1, 0, 1]) rod(head, [s * 0.1, -0.09 + k * 0.02, 0.28], [s * 0.36, -0.06 + k * 0.06, 0.22], 0.004, B(0xdddddd));
    const ch = { name: "Patpat", root, body, head, headPivot, eyes };
    ch.update = st => {
      const t = st.t || 0;
      headPivot.rotation.y = (st.look || 0) + Math.sin(t * 0.7) * 0.08;
      headPivot.rotation.z = Math.sin(t * 1.1) * 0.05;
      const bl = ((t + 1.3) % 4.1) < 0.12 ? 0.1 : 1;
      eyes.forEach(e => e.scale.y = bl);
    };
    return ch;
  };

  /* -------- TİK (zaman pusulası) -------- */
  CH.tik = function () {
    const c = P.tik;
    const root = new T.Group(), body = new T.Group(); root.add(body);
    const faceTex = canvasTex(256, 256, (g, w, h) => {
      g.fillStyle = hex(c.face); g.fillRect(0, 0, w, h);
      g.strokeStyle = hex(c.brassDark);
      for (let i = 0; i < 12; i++) { const a = i * Math.PI / 6; g.lineWidth = i % 3 ? 3 : 7; g.beginPath(); g.moveTo(128 + Math.sin(a) * 104, 128 - Math.cos(a) * 104); g.lineTo(128 + Math.sin(a) * 120, 128 - Math.cos(a) * 120); g.stroke(); }
    });
    const disc = new T.Group(); disc.position.y = 0.75; body.add(disc);
    part(new T.TorusGeometry(0.42, 0.08, 16, 48), M(c.brass), disc);
    part(Cy(0.42, 0.42, 0.1, 48), M(c.brassDark), disc, [0, 0, -0.03], null, [Math.PI / 2, 0, 0], 0);
    part(Cy(0.4, 0.4, 0.02, 48), M(0xffffff, { map: faceTex }), disc, [0, 0, 0.03], null, [Math.PI / 2, Math.PI / 2, 0], 0);
    for (const s of [-1, 1]) {
      part(S(0.06), B(0x1f1a17), disc, [s * 0.13, 0.06, 0.05], [1, 1.25, 0.4], null, 0);
      part(S(0.018), B(0xffffff), disc, [s * 0.13 + 0.02, 0.1, 0.07], null, null, 0);
    }
    const smile = part(new T.TorusGeometry(0.08, 0.016, 8, 20, Math.PI), B(0x1f1a17), disc, [0, -0.1, 0.05], null, [0, 0, Math.PI], 0);
    const needle = new T.Group(); needle.position.z = 0.06; disc.add(needle);
    part(new T.ConeGeometry(0.03, 0.3, 4), M(0xc8343f), needle, [0, 0.18, 0], [1, 1, 0.3], null, 0);
    part(new T.ConeGeometry(0.03, 0.3, 4), M(0x2f6ea8), needle, [0, -0.18, 0], [1, 1, 0.3], [0, 0, Math.PI], 0);
    part(S(0.03), M(c.brassDark), needle, null, null, null, 0);
    part(Cy(0.07, 0.07, 0.1), M(c.brass), disc, [0, 0.55, 0]);
    part(new T.TorusGeometry(0.07, 0.022, 8, 20), M(c.brass), disc, [0, 0.66, 0]);
    for (const s of [-1, 1]) {
      rod(body, [s * 0.15, 0.36, 0], [s * 0.2, 0.05, 0], 0.03, M(c.brassDark));
      part(S(0.07), M(c.brassDark), body, [s * 0.2, 0.03, 0.03], [1, 0.5, 1.3]);
      rod(body, [s * 0.48, 0.75, 0], [s * 0.66, 0.6, 0], 0.03, M(c.brassDark));
    }
    const ch = { name: "Tik", root, body, disc, needle };
    ch.update = st => {
      const t = st.t || 0;
      body.position.y = (st.hover ? 0.15 + Math.sin(t * 3) * 0.06 : 0);
      needle.rotation.z = -(st.spin ? t * st.spin : Math.sin(t * 1.5) * 0.4);
    };
    return ch;
  };

  /* -------- TURUNCU (kara kutu) -------- */
  CH.turuncu = function () {
    const c = P.turuncu;
    const root = new T.Group(), body = new T.Group(); root.add(body);
    const sideTex = canvasTex(256, 320, (g, w, h) => {
      g.fillStyle = hex(c.body); g.fillRect(0, 0, w, h);
      g.save(); g.beginPath(); g.rect(0, 14, w, 44); g.clip();
      g.fillStyle = "#ffffff"; for (let x = -60; x < w + 60; x += 46) { g.beginPath(); g.moveTo(x, 58); g.lineTo(x + 30, 14); g.lineTo(x + 52, 14); g.lineTo(x + 22, 58); g.fill(); }
      g.restore();
      g.fillStyle = hex(c.dark); g.fillRect(24, 250, w - 48, 44);
      g.fillStyle = hex(c.body); g.font = "bold 19px DejaVu Sans, sans-serif"; g.textAlign = "center";
      g.fillText("UÇUŞ KAYDEDİCİ", w / 2, 270); g.font = "bold 14px DejaVu Sans, sans-serif"; g.fillText("AÇMAYIN", w / 2, 288);
    });
    const tex = M(0xffffff, { map: sideTex });
    part(Bx(0.9, 1.1, 0.6), [tex, tex, M(c.body), M(c.body), tex, tex], body, [0, 0.85, 0], null, null, 0.03);
    part(Cy(0.22, 0.22, 0.5, 28), M(0xd95a12), body, [0, 1.42, 0], null, [0, 0, Math.PI / 2]);
    part(Bx(0.62, 0.36, 0.04), B(c.dark), body, [0, 0.95, 0.31], null, null, 0);
    const eyes = [];
    for (const s of [-1, 1]) eyes.push(part(S(0.07), B(0xffb680), body, [s * 0.14, 0.97, 0.335], [1, 1.25, 0.3], null, 0));
    part(new T.TorusGeometry(0.08, 0.02, 8, 20, Math.PI), B(c.dark), body, [0, 0.66, 0.31], null, [0, 0, Math.PI], 0);
    for (const s of [-1, 1]) {
      rod(body, [s * 0.2, 0.3, 0], [s * 0.22, 0.04, 0], 0.035, M(0x3a3a40));
      part(S(0.08), M(0x3a3a40), body, [s * 0.22, 0.03, 0.03], [1, 0.5, 1.3]);
      rod(body, [s * 0.45, 0.85, 0], [s * 0.66, 0.65, 0.05], 0.035, M(0x3a3a40));
    }
    const ch = { name: "Turuncu", root, body, eyes };
    ch.update = st => {
      const t = st.t || 0; body.position.y = Math.abs(Math.sin(t * 2.2)) * 0.03;
      const bl = ((t + 0.6) % 3.7) < 0.12 ? 0.1 : 1; eyes.forEach(e => e.scale.y = 1.25 * bl);
    };
    return ch;
  };


  /* ================= MOTOSİKLETLER (gerçek motorlardan stilize) ================= */
  P.trk = { body: 0xf4f4f2, black: 0x1d1e22, dark: 0x3a3c42, alu: 0xb8bcc4, seat: 0x1a1a1c, glass: 0x9fc4dc, tail: 0xd8282f, lamp: 0xfff6d8 };
  P.sr = { body: 0x6d7178, dark: 0x2a2c31, black: 0x18191c, gold: 0xd9a531, seat: 0x1a1a1c, glass: 0x3a4250, tail: 0xd8282f, lamp: 0xfff6d8 };
  function wheel(parent, z, r, rimColor, discColor) {
    const g = new T.Group(); g.position.set(0, r, z); parent.add(g);
    const spin = new T.Group(); g.add(spin);
    part(new T.TorusGeometry(r - 0.08, 0.085, 14, 40), M(0x1b1b1d), spin, null, null, [0, Math.PI / 2, 0], 0.012);
    part(Cy(r - 0.15, r - 0.15, 0.05, 32), M(rimColor), spin, null, null, [0, 0, Math.PI / 2], 0.008);
    part(Cy(r - 0.2, r - 0.2, 0.06, 32), M(0x222326), spin, null, null, [0, 0, Math.PI / 2], 0);
    for (let i = 0; i < 6; i++) part(Bx(0.05, (r - 0.18) * 2, 0.05), M(rimColor), spin, null, null, [i * Math.PI / 6, 0, 0], 0);
    part(Cy(0.07, 0.07, 0.14, 16), M(0x8a8d93), spin, null, null, [0, 0, Math.PI / 2], 0);
    part(Cy(r * 0.55, r * 0.55, 0.015, 32), M(discColor || 0xc9ccd2), g, [0.07, 0, 0], null, [0, 0, Math.PI / 2], 0);
    return spin;
  }
  function lampGlow(parent, pos, r) {
    const m = new T.Mesh(S(r, 20, 14), new T.MeshBasicMaterial({ color: 0xfff6d8 })); m.position.set(...pos); m.scale.z = 0.5; parent.add(m); return m;
  }

  CH.trk502 = function () {
    const c = P.trk, root = new T.Group(), body = new T.Group(); root.add(body);
    const wr = 0.46, wf = wheel(body, 0.98, wr, c.black), wrr = wheel(body, -0.95, wr, c.black);
    // ön amortisör (siyah), gidon
    for (const s of [-1, 1]) rod(body, [s * 0.11, wr, 0.98], [s * 0.13, 1.5, 0.66], 0.045, M(c.dark));
    rod(body, [-0.38, 1.66, 0.6], [0.38, 1.66, 0.6], 0.03, M(c.black));
    for (const s of [-1, 1]) { part(C(0.035, 0.1), M(c.black), body, [s * 0.42, 1.66, 0.6], null, [0, 0, Math.PI / 2]); rod(body, [s * 0.3, 1.66, 0.62], [s * 0.36, 1.92, 0.68], 0.012, M(c.black)); part(Bx(0.14, 0.08, 0.03), M(c.black), body, [s * 0.38, 1.95, 0.69], null, null, 0.006); }
    // çamurluk
    part(S(0.2), M(c.body), body, [0, wr * 2 + 0.06, 1.02], [0.7, 0.18, 1.4], [0.15, 0, 0]);
    // ön kaporta + çift far + yüksek cam
    part(S(0.3), M(c.body), body, [0, 1.42, 0.8], [0.95, 0.85, 0.85], [0.3, 0, 0]);
    part(S(0.16), M(c.body), body, [0, 1.24, 0.98], [1.1, 0.5, 1.2], [0.5, 0, 0]);
    for (const s of [-1, 1]) lampGlow(body, [s * 0.11, 1.42, 1.07], 0.065);
    const scr = new T.Mesh(new T.PlaneGeometry(0.5, 0.55), new T.MeshToonMaterial({ color: c.glass, gradientMap: gradTex, transparent: true, opacity: 0.55, side: T.DoubleSide }));
    scr.position.set(0, 1.86, 0.78); scr.rotation.x = -0.45; body.add(scr);
    // depo, yan paneller
    part(S(0.36), M(c.body), body, [0, 1.36, 0.25], [0.95, 0.62, 1.25]);
    for (const s of [-1, 1]) part(Bx(0.06, 0.32, 0.6), M(c.black), body, [s * 0.3, 1.2, 0.25], null, [0.1, 0, 0], 0.01);
    // sele
    part(C(0.17, 0.75), M(c.seat), body, [0, 1.3, -0.4], [1.05, 1, 0.45], [Math.PI / 2 + 0.08, 0, 0]);
    // motor bloğu + koruma demirleri
    part(Bx(0.42, 0.42, 0.55), M(c.dark), body, [0, 0.8, 0.12], null, null, 0.015);
    part(Cy(0.17, 0.17, 0.46, 24), M(0x55585f), body, [0, 0.98, 0.3], null, [0, 0, Math.PI / 2], 0.01);
    for (const s of [-1, 1]) { rod(body, [s * 0.32, 1.25, 0.55], [s * 0.36, 0.7, 0.42], 0.025, M(c.black)); rod(body, [s * 0.36, 0.7, 0.42], [s * 0.3, 0.62, -0.05], 0.025, M(c.black)); }
    // şasi + salıncak
    rod(body, [0, 1.35, 0.6], [0, 0.9, -0.5], 0.05, M(c.black));
    for (const s of [-1, 1]) rod(body, [s * 0.14, 0.75, -0.2], [s * 0.12, wr, -0.95], 0.04, M(c.black));
    // egzoz (sağ)
    rod(body, [0.12, 0.7, 0.2], [0.3, 0.75, -0.4], 0.05, M(0xb6b9bf));
    part(Cy(0.11, 0.11, 0.5, 20), M(0xc9ccd2), body, [0.32, 0.92, -0.65], null, [Math.PI / 2 - 0.25, 0, 0], 0.012);
    // arka: kuyruk, stop, arka çanta (alüminyum)
    part(Bx(0.36, 0.14, 0.4), M(c.body), body, [0, 1.36, -0.86], null, [-0.15, 0, 0], 0.012);
    const tl = new T.Mesh(Bx(0.18, 0.05, 0.03), new T.MeshBasicMaterial({ color: c.tail })); tl.position.set(0, 1.32, -1.07); body.add(tl);
    part(Bx(0.56, 0.42, 0.46), M(c.alu), body, [0, 1.66, -0.98], null, null, 0.015);
    part(Bx(0.58, 0.05, 0.48), M(c.black), body, [0, 1.86, -0.98], null, null, 0);
    // ayak basamakları
    for (const s of [-1, 1]) part(Bx(0.14, 0.04, 0.06), M(c.black), body, [s * 0.3, 0.62, -0.18], null, null, 0.006);
    return { name: "Benelli TRK 502", root, body, wheels: [wf, wrr], wr, seat: { y: 1.38, z: -0.33 }, bars: { y: 1.66, z: 0.6 }, pegs: { y: 0.64, z: -0.18 },
      update(st) { const a = -(st.dist || 0) / wr; wf.rotation.x = a; wrr.rotation.x = a; body.rotation.z = st.lean || 0; } };
  };

  CH.sr250 = function () {
    const c = P.sr, root = new T.Group(), body = new T.Group(); root.add(body);
    const wr = 0.42, wf = wheel(body, 0.92, wr, c.black), wrr = wheel(body, -0.9, wr, c.black);
    for (const s of [-1, 1]) rod(body, [s * 0.1, wr, 0.92], [s * 0.12, 1.28, 0.6], 0.045, M(c.gold));
    for (const s of [-1, 1]) { rod(body, [s * 0.14, 1.3, 0.56], [s * 0.34, 1.26, 0.5], 0.028, M(c.black)); part(C(0.035, 0.08), M(c.black), body, [s * 0.38, 1.26, 0.5], null, [0, 0, Math.PI / 2]); rod(body, [s * 0.25, 1.4, 0.72], [s * 0.34, 1.52, 0.74], 0.012, M(c.black)); part(Bx(0.12, 0.07, 0.03), M(c.black), body, [s * 0.36, 1.54, 0.75], null, null, 0.006); }
    part(S(0.18), M(c.dark), body, [0, wr * 2 + 0.05, 0.95], [0.6, 0.16, 1.4], [0.15, 0, 0]);
    // sivri ön kaporta + far + kısa füme cam
    part(S(0.3), M(c.body), body, [0, 1.12, 0.82], [0.95, 0.75, 1.35], [0.35, 0, 0]);
    for (const s of [-1, 1]) lampGlow(body, [s * 0.1, 1.08, 1.17], 0.05);
    const scr = new T.Mesh(new T.PlaneGeometry(0.38, 0.28), new T.MeshToonMaterial({ color: c.glass, gradientMap: gradTex, transparent: true, opacity: 0.7, side: T.DoubleSide }));
    scr.position.set(0, 1.42, 0.7); scr.rotation.x = -0.8; body.add(scr);
    // yan kaportalar (motoru örter)
    for (const s of [-1, 1]) part(S(0.3), M(c.body), body, [s * 0.12, 0.82, 0.45], [0.45, 0.75, 1.1], [0.2, 0, 0]);
    for (const s of [-1, 1]) part(Bx(0.04, 0.08, 0.3), M(c.dark), body, [s * 0.255, 0.8, 0.45], null, [0.2, 0, 0], 0);
    part(Bx(0.4, 0.4, 0.5), M(c.black), body, [0, 0.72, 0.15], null, null, 0.015);
    // depo, basamaklı sele, yüksek kuyruk
    part(S(0.32), M(c.body), body, [0, 1.25, 0.2], [0.95, 0.6, 1.25]);
    part(C(0.15, 0.35), M(c.seat), body, [0, 1.17, -0.22], [1, 1, 0.45], [Math.PI / 2 + 0.05, 0, 0]);
    part(C(0.11, 0.2), M(c.seat), body, [0, 1.3, -0.62], [1, 1, 0.45], [Math.PI / 2 - 0.15, 0, 0]);
    part(S(0.2), M(c.body), body, [0, 1.25, -0.82], [0.8, 0.5, 1.6], [-0.25, 0, 0]);
    const tl = new T.Mesh(Bx(0.14, 0.04, 0.03), new T.MeshBasicMaterial({ color: c.tail })); tl.position.set(0, 1.33, -1.12); body.add(tl);
    for (const s of [-1, 1]) rod(body, [s * 0.13, 0.65, -0.15], [s * 0.11, wr, -0.9], 0.04, M(c.black));
    rod(body, [0.05, 0.55, 0.1], [0.12, 0.42, -0.25], 0.06, M(0x2b2b2e));
    part(Bx(0.16, 0.16, 0.26), M(0x2b2b2e), body, [0.14, 0.44, -0.35], null, null, 0.01);
    for (const s of [-1, 1]) part(Bx(0.12, 0.04, 0.06), M(c.black), body, [s * 0.27, 0.66, -0.3], null, null, 0.006);
    return { name: "CFMOTO 250SR", root, body, wheels: [wf, wrr], wr, seat: { y: 1.22, z: -0.25 }, bars: { y: 1.26, z: 0.5 }, pegs: { y: 0.66, z: -0.3 },
      update(st) { const a = -(st.dist || 0) / wr; wf.rotation.x = a; wrr.rotation.x = a; body.rotation.z = st.lean || 0; } };
  };

  /* karakteri motora oturtur: kalça seleye */
  window.mountRider = function (bike, ch) {
    bike.body.add(ch.root);
    ch.root.position.set(0, bike.seat.y - 0.8 + 0.02, bike.seat.z);
  };

  /* ---------------- ortak sahne ışığı ---------------- */
  window.addStudioLights = function (scene, warm) {
    scene.add(new T.HemisphereLight(0xffffff, warm ? 0x6b5a4a : 0x8aa0b8, 1.6));
    const key = new T.DirectionalLight(0xffffff, 2.2); key.position.set(3, 6, 5); scene.add(key);
    const rim = new T.DirectionalLight(warm ? 0xffd2a0 : 0xbfd9ff, 1.2); rim.position.set(-4, 4, -5); scene.add(rim);
  };
})();
