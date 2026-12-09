// ===================================================================
// Maydonoz Döner · Sadakat + QR Menü / Masa / Sipariş sistemi
// Cloudflare Worker + D1 (binding: DB)
// Saatler veritabanında epoch milisaniye. Raporlar Türkiye saati (UTC+3).
// ===================================================================

const DEMO_USER = 'demo', DEMO_PASS = '12345';
const SESSION = 'myd_demo_session';      // eski sadakat demo paneli
const PSESSION = 'myd_p';                // QR sistemi personel/yönetici oturumu
const TR = 3 * 3600 * 1000;

function b64ToBytes(b64){const bin=atob(b64);const u=new Uint8Array(bin.length);for(let i=0;i<bin.length;i++)u[i]=bin.charCodeAt(i);return u}
async function sign(v,secret){const k=await crypto.subtle.importKey('raw',new TextEncoder().encode(secret),{name:'HMAC',hash:'SHA-256'},false,['sign']);const s=await crypto.subtle.sign('HMAC',k,new TextEncoder().encode(v));return btoa(String.fromCharCode(...new Uint8Array(s))).replace(/[+/=]/g,'')}
function cookie(req,name){const c=req.headers.get('cookie')||'';const m=c.match(new RegExp('(?:^|; )'+name+'=([^;]+)'));return m?decodeURIComponent(m[1]):null}
async function authed(req,env){const v=cookie(req,SESSION);if(!v)return false;const [u,exp,sig]=v.split('.');if(!u||!exp||!sig||Date.now()>+exp)return false;return sig===await sign(u+'.'+exp,env.SESSION_SECRET||'maydonoz-demo-secret')}
const SEC={'x-content-type-options':'nosniff','referrer-policy':'strict-origin-when-cross-origin','x-frame-options':'DENY'};
function serve(name,extra={},replace){const f=FILES[name];if(!f)return new Response('Bulunamadı',{status:404});
 let body=f.b64?b64ToBytes(f.data):f.data;if(replace&&typeof body==='string')body=replace(body);
 return new Response(body,{headers:{'content-type':f.type,'cache-control':f.type.startsWith('image')?'public, max-age=86400':'no-cache',...SEC,...extra}})}

const J=(o,s=200,h={})=>new Response(JSON.stringify(o),{status:s,headers:{'content-type':'application/json; charset=utf-8','cache-control':'no-store',...h}});
const HATA=(m,s=400)=>J({hata:m},s);
const now=()=>Date.now();
function rnd(n=10){const a='abcdefghjkmnpqrstuvwxyz23456789';const b=crypto.getRandomValues(new Uint8Array(n));let s='';for(const x of b)s+=a[x%a.length];return s}
const temiz=(s,n=200)=>String(s==null?'':s).replace(/[\u0000-\u001f]/g,' ').trim().slice(0,n);
const tl=n=>Math.round(+n||0);

// ---------------------------------------------------------------- şifre
async function hashPw(pw,salt){salt=salt||rnd(16);const k=await crypto.subtle.importKey('raw',new TextEncoder().encode(pw),'PBKDF2',false,['deriveBits']);
 const b=await crypto.subtle.deriveBits({name:'PBKDF2',salt:new TextEncoder().encode(salt),iterations:60000,hash:'SHA-256'},k,256);
 return salt+'$'+btoa(String.fromCharCode(...new Uint8Array(b)))}
async function checkPw(pw,stored){if(!stored||!stored.includes('$'))return false;const salt=stored.split('$')[0];return (await hashPw(pw,salt))===stored}

// ---------------------------------------------------------------- şema
const SCHEMA=[
`CREATE TABLE IF NOT EXISTS ayar(k TEXT PRIMARY KEY, v TEXT)`,
`CREATE TABLE IF NOT EXISTS kullanici(id INTEGER PRIMARY KEY AUTOINCREMENT, ad TEXT, kadi TEXT UNIQUE, pw TEXT, rol TEXT, aktif INTEGER DEFAULT 1, son INTEGER DEFAULT 0, ts INTEGER)`,
`CREATE TABLE IF NOT EXISTS bolum(id INTEGER PRIMARY KEY AUTOINCREMENT, ad TEXT, sira INTEGER DEFAULT 0)`,
`CREATE TABLE IF NOT EXISTS masa(id INTEGER PRIMARY KEY AUTOINCREMENT, bolum_id INTEGER, ad TEXT, sira INTEGER DEFAULT 0, kod TEXT UNIQUE, aktif INTEGER DEFAULT 1, oturum_id INTEGER)`,
`CREATE TABLE IF NOT EXISTS kategori(id INTEGER PRIMARY KEY AUTOINCREMENT, ad TEXT, aciklama TEXT, sira INTEGER DEFAULT 0, aktif INTEGER DEFAULT 1, oto INTEGER DEFAULT 1)`,
`CREATE TABLE IF NOT EXISTS urun(id INTEGER PRIMARY KEY AUTOINCREMENT, kategori_id INTEGER, ad TEXT, aciklama TEXT, gramaj TEXT, fiyat INTEGER, alt_grup TEXT, sira INTEGER DEFAULT 0, aktif INTEGER DEFAULT 1, stok INTEGER DEFAULT 1, secenek TEXT, foto TEXT, rozet TEXT)`,
`CREATE TABLE IF NOT EXISTS oturum(id INTEGER PRIMARY KEY AUTOINCREMENT, token TEXT UNIQUE, durum TEXT DEFAULT 'acik', acildi INTEGER, kapandi INTEGER, son INTEGER, etiket TEXT, odeme_yontem TEXT)`,
`CREATE TABLE IF NOT EXISTS siparis(id INTEGER PRIMARY KEY AUTOINCREMENT, oturum_id INTEGER, masa_id INTEGER, etiket TEXT, no INTEGER, ts INTEGER, durum TEXT DEFAULT 'yeni', notu TEXT, toplam INTEGER, odendi INTEGER DEFAULT 0, odeme_yontem TEXT, odeme_ts INTEGER, hazir_ts INTEGER, teslim_ts INTEGER)`,
`CREATE TABLE IF NOT EXISTS kalem(id INTEGER PRIMARY KEY AUTOINCREMENT, siparis_id INTEGER, urun_id INTEGER, ad TEXT, secim TEXT, adet INTEGER, birim INTEGER, tutar INTEGER, notu TEXT, hazir INTEGER DEFAULT 0, hazir_ts INTEGER, hazir_kim INTEGER)`,
`CREATE TABLE IF NOT EXISTS cagri(id INTEGER PRIMARY KEY AUTOINCREMENT, oturum_id INTEGER, masa_id INTEGER, etiket TEXT, tur TEXT, notu TEXT, hedef_masa INTEGER, ts INTEGER, durum TEXT DEFAULT 'bekliyor', kullanici_id INTEGER, ustlenme_ts INTEGER, bitis_ts INTEGER)`,
`CREATE TABLE IF NOT EXISTS bildirim(id INTEGER PRIMARY KEY AUTOINCREMENT, oturum_id INTEGER, ts INTEGER, tip TEXT, baslik TEXT, metin TEXT)`,
`CREATE INDEX IF NOT EXISTS i_sip_ot ON siparis(oturum_id)`,
`CREATE INDEX IF NOT EXISTS i_sip_ts ON siparis(ts)`,
`CREATE INDEX IF NOT EXISTS i_kal_sip ON kalem(siparis_id)`,
`CREATE INDEX IF NOT EXISTS i_cag_ts ON cagri(ts)`,
`CREATE INDEX IF NOT EXISTS i_bil_ot ON bildirim(oturum_id,id)`,
`CREATE INDEX IF NOT EXISTS i_ot_durum ON oturum(durum)`
];

let HAZIR=false;
async function hazirla(env){
 if(HAZIR)return;
 const v=await env.DB.prepare(`SELECT name FROM sqlite_master WHERE type='table' AND name='ayar'`).first();
 if(!v){await env.DB.batch(SCHEMA.map(s=>env.DB.prepare(s)));}
 const s=await env.DB.prepare(`SELECT v FROM ayar WHERE k='surum'`).first().catch(()=>null);
 if(!s){await env.DB.batch(SCHEMA.map(s=>env.DB.prepare(s)));await tohumla(env);}
 HAZIR=true;
}

// ---------------------------------------------------------------- ayarlar
const VARSAYILAN={
 isletme:'Maydonoz Döner',
 mod:'ikisi',                 // sadakat | menu | ikisi
 odeme_mod:'self',            // self | normal
 kasa_mesaj:'Siparişiniz alındı. Lütfen ödemenizi kasaya yapınız.',
 normal_mesaj:'Siparişiniz alındı. Hazır olunca bildirim gelecek; teslim alıp ödemenizi dilediğiniz zaman kasada yapabilirsiniz.',
 hazir_mesaj:'Siparişiniz hazır! Lütfen teslim almak için kasaya/tezgaha gelin.',
 cagri_mesaj:'Çağrınız yanıtlandı, en kısa sürede garsonumuz yanınıza gelecektir.',
 siparis_acik:'1',
 garson_adi_goster:'1',
 oto_kapat_dk:'60',
 alt_bilgi:'Fiyatlarımıza tüm vergiler dahildir.'
};
async function ayarlar(env){const r=await env.DB.prepare('SELECT k,v FROM ayar').all();const a={...VARSAYILAN};for(const x of r.results)a[x.k]=x.v;return a}
async function gizli(env){if(env.SESSION_SECRET)return env.SESSION_SECRET;let r=await env.DB.prepare(`SELECT v FROM ayar WHERE k='gizli'`).first();
 if(!r){const g=rnd(40);await env.DB.prepare(`INSERT OR IGNORE INTO ayar(k,v) VALUES('gizli',?)`).bind(g).run();r=await env.DB.prepare(`SELECT v FROM ayar WHERE k='gizli'`).first()}return r.v}

// ---------------------------------------------------------------- personel oturumu
async function personel(req,env){
 const v=cookie(req,PSESSION);if(!v)return null;const [id,exp,sig]=v.split('.');if(!id||!exp||!sig||now()>+exp)return null;
 if(sig!==await sign(id+'.'+exp,await gizli(env)))return null;
 const u=await env.DB.prepare('SELECT id,ad,kadi,rol,aktif,son FROM kullanici WHERE id=?').bind(+id).first();
 if(!u||!u.aktif)return null;
 if(now()-(u.son||0)>60000)await env.DB.prepare('UPDATE kullanici SET son=? WHERE id=?').bind(now(),u.id).run();
 return u;
}

// ---------------------------------------------------------------- tohum (menü görsellerinden)
function S(ad,secenekler,tip='tek',zorunlu=false){return {ad,tip,zorunlu,s:secenekler.map(([a,e])=>({ad:a,ek:e}))}}
const DONER=(tavuk,et)=>S('Döner seçimi',[['Tavuk',0],['Et',et-tavuk]],'tek',true);
const MENU95_AYRAN=S('Menü yap',[['Patates Kızartması + Ayran (17cl)',95],['Patates Kızartması + Pepsi Zero Sugar (33cl)',135]]);
const MENU95_PET=S('Menü yap',[['Patates Kızartması + Ayran (17cl)',95],['Patates Kızartması + Pepsi Pet (25cl)',95],['Patates Kızartması + Pepsi Zero Sugar (33cl)',135]]);
const EKSTRA_TAVUK=S('Ekstra',[['Ekstra Tavuk Döner 25 Gr.',40],['Ekstra Tavuk Döner 50 Gr.',70],['Cheddar Peyniri (35 Gr.)',50],['Kaşar Peyniri (35 Gr.)',50]],'coklu');
const EKSTRA_IKI=S('Ekstra',[['Ekstra Tavuk Döner 25 Gr.',40],['Ekstra Tavuk Döner 50 Gr.',70],['Ekstra Et Döner 25 Gr.',75],['Ekstra Et Döner 50 Gr.',120],['Cheddar Peyniri (35 Gr.)',50],['Kaşar Peyniri (35 Gr.)',50]],'coklu');
const ADET=(a,b)=>S('Adet',[[a[0],0],[b[0],b[1]-a[1]]],'tek',true);

function menuTohum(){
 const K=[];
 const k=(ad,aciklama,urunler)=>K.push({ad,aciklama,urunler});
 const u=(ad,fiyat,o={})=>({ad,fiyat,...o});
 k('Dürümler','Medium dürümler 1, Large 1,5, XLarge 2 lavaş ile hazırlanır. Patates kızartması, salatalık turşusu, özel sos ve sarımsaklı mayonez ile servis edilir.',[
  u('Medium Dürüm',230,{gramaj:'75 Gr.',secenek:[DONER(230,350),MENU95_AYRAN,EKSTRA_IKI],alt:'Dürüm'}),
  u('Large Dürüm',270,{gramaj:'100 Gr. · 45 cm',secenek:[DONER(270,430),MENU95_AYRAN,EKSTRA_IKI],alt:'Dürüm'}),
  u('XLarge Dürüm',330,{gramaj:'125 Gr. · 45 cm',secenek:[DONER(330,490),MENU95_AYRAN,EKSTRA_IKI],alt:'Dürüm'})]);
 k('Mayburrito','Dolu dolu! 150 Gr. tavuk döner ile.',[
  u('Klasik Mayburrito',445,{gramaj:'150 Gr.',aciklama:'Tavuk döner, patates kızartması, kırmızı lahana, mayonez, Hatay sos, turşu, mısır, marul, küp domates',rozet:'Yeni lezzet',secenek:[S('İçecek ekle',[['Büyük Ayran (27cl)',20],['Pepsi Zero Sugar (33cl)',65]]),EKSTRA_TAVUK],alt:'Mayburrito'}),
  u('Pilavlı Mayburrito',465,{gramaj:'150 Gr.',aciklama:'Tavuk döner, patates kızartması, kırmızı lahana, mayonez, Hatay sos, turşu, basmati pilav, mısır',rozet:'Yeni lezzet',secenek:[S('İçecek ekle',[['Büyük Ayran (27cl)',20],['Pepsi Zero Sugar (33cl)',65]]),EKSTRA_TAVUK],alt:'Mayburrito'}),
  u('Cheddarlı Mayburrito',465,{gramaj:'150 Gr.',aciklama:'Tavuk döner, patates kızartması, kırmızı lahana, mayonez, Hatay sos, turşu, kapya biber, cheddar',rozet:'Yeni lezzet',secenek:[S('İçecek ekle',[['Büyük Ayran (27cl)',20],['Pepsi Zero Sugar (33cl)',65]]),EKSTRA_TAVUK],alt:'Mayburrito'})]);
 k('Mayburger','',[
  u('Tavuk Döner Burger',230,{gramaj:'75 Gr.',aciklama:'Tavuk döner, turşu, marul, domates, meat sos',rozet:'Yeni lezzet',secenek:[MENU95_PET,EKSTRA_TAVUK],alt:'Döner Burger'}),
  u('Et Döner Burger',350,{gramaj:'75 Gr.',aciklama:'Et döner, turşu, marul, domates, meat sos',secenek:[MENU95_PET,EKSTRA_IKI],alt:'Döner Burger'}),
  u('Tenders Burger',230,{gramaj:'90 Gr.',aciklama:'Tenders, turşu, marul, cheddar peyniri, meat sos',secenek:[MENU95_PET],alt:'Tenders'})]);
 k('Porsiyonlar & Tabaklar','100 Gr. döner ile hazırlanır.',[
  u('Porsiyon',290,{gramaj:'100 Gr.',aciklama:'Döner, patates kızartması, turşu, sumaklı soğan, domates',secenek:[DONER(290,425),S('İçecek ekle',[['Pepsi Zero Sugar (33cl)',65]]),EKSTRA_IKI],alt:'Porsiyon'}),
  u('Pilav Üstü',310,{gramaj:'100 Gr.',aciklama:'Döner, tereyağlı pilav, patates kızartması, turşu, sumaklı soğan, domates',secenek:[DONER(310,450),S('İçecek ekle',[['Pepsi Zero Sugar (33cl)',65]]),EKSTRA_IKI],alt:'Porsiyon'}),
  u('İskender',320,{gramaj:'100 Gr.',aciklama:'İskender pidesi üzerinde döner, özel sos ve tereyağ, domates, biber, yoğurt',secenek:[DONER(320,485),S('İçecek ekle',[['Pepsi Zero Sugar (33cl)',65]]),EKSTRA_IKI],alt:'Soslu'}),
  u('Beyti',320,{gramaj:'100 Gr.',aciklama:'Lavaş arasında döner, özel sos ve tereyağ, domates, biber, yoğurt',secenek:[DONER(320,485),S('İçecek ekle',[['Pepsi Zero Sugar (33cl)',65]]),EKSTRA_IKI],alt:'Soslu'})]);
 k('Maytako',"Doritos'lu! 50 Gr./adet döner, Doritos, cheddar, turşu, sumaklı soğan ve acılı mayonez.",[
  u("Doritos'lu Maytako",165,{gramaj:'50 Gr.',secenek:[DONER(165,270),MENU95_PET],alt:'Maytako'}),
  u("2'li Doritos'lu Maytako",295,{gramaj:'2 × 50 Gr.',secenek:[DONER(295,485),MENU95_PET],alt:'Maytako'}),
  u("Doritos'lu Combo",390,{aciklama:'1 Tavuk Maytako + 1 Et Maytako',secenek:[MENU95_PET],alt:'Maytako'})]);
 k('Maypide, Tombik & Çocuk Menüsü','',[
  u('Maypide',230,{gramaj:'75 Gr.',aciklama:'Tırnak pide, domates, maydanoz, soğan',secenek:[DONER(230,350),MENU95_PET,EKSTRA_IKI],alt:'Pide'}),
  u('Tombik Sandviç',190,{gramaj:'50 Gr.',aciklama:'Domates, patates, turşu, soğan',secenek:[DONER(190,275),MENU95_PET],alt:'Tombik'}),
  u('Çocuklara Özel',375,{aciklama:'75 Gr. tavuk döner burger + patates kızartması + Lipton Ice Tea (33cl) + oyuncak',rozet:'Oyuncak hediye',alt:'Çocuk'})]);
 k('Paylaşımlı Menüler','',[
  u('Kankamla (2 Kişilik)',705,{aciklama:'2 Tavuk Döner Medium Dürüm + 2 Külah Patates Kızartması + 2 Pepsi Zero Sugar 33cl',alt:'Paylaşım'}),
  u('Çekirdek Ailemle (3 Kişilik)',905,{aciklama:'2 Tavuk Döner Medium Dürüm + 1 Tavuk Döner Burger + 2 Külah Patates Kızartması + Pepsi Zero Sugar 1 Lt.',alt:'Paylaşım'})]);
 k('Atıştırmalıklar & Çorba','',[
  u('Atıştırmalık Tabak',210,{gramaj:'370 Gr.',aciklama:"Mozzarella stick, Mac'n Cheese, silindir kroket, soğan halkası, kumpir topları, patates kızartması",alt:'Tabak'}),
  u('Patates Kızartması',90,{gramaj:'110 Gr./adet',secenek:[ADET(['Külah',90],["2'li Külah",150])],alt:'Patates'}),
  u('Soğan Halkası',60,{secenek:[ADET(["5'li",60],["8'li",80])],alt:'Soğan'}),
  u('Çorba',110,{gramaj:'300 ml',alt:'Çorba'})]);
 k('Ekstra Lezzetler & Soslar','',[
  u('Mozzarella Stick',60,{secenek:[ADET(["2'li",60],["4'lü",100])],alt:'Ekstra'}),
  u('Kumpir Topları',65,{secenek:[ADET(["2'li",65],["4'lü",110])],alt:'Ekstra'}),
  u("Mac'n Cheese Topları",60,{secenek:[ADET(["2'li",60],["4'lü",110])],alt:'Ekstra'}),
  u('Silindir Kroket',70,{secenek:[ADET(["5'li",70],["8'li",115])],alt:'Ekstra'}),
  u('Cheddar / Kaşar Peyniri',50,{gramaj:'35 Gr.',secenek:[S('Peynir',[['Cheddar',0],['Kaşar',0]],'tek',true)],alt:'Ekstra'}),
  u('Ketçap',10,{gramaj:'9 Gr.',alt:'Sos'}),u('Mayonez',10,{gramaj:'9 Gr.',alt:'Sos'}),
  u('Barbekü Sos',15,{gramaj:'22 Gr.',alt:'Sos'}),u('Acı Sos',15,{gramaj:'20 Gr.',alt:'Sos'}),
  u('Sarımsaklı Mayonez',15,{gramaj:'20 Gr.',alt:'Sos'}),u('Ranch Sos',15,{gramaj:'20 Gr.',alt:'Sos'}),u('Ballı Hardal',15,{gramaj:'20 Gr.',alt:'Sos'})]);
 const boy=S('Boy',[['33 cl kutu',0],['1 Lt.',30]],'tek',true);
 k('Soğuk İçecekler','',[
  u('Pepsi Zero Sugar',95,{secenek:[boy],alt:'Gazlı'}),u('Pepsi',95,{secenek:[boy],alt:'Gazlı'}),
  u('Yedigün',95,{secenek:[boy],alt:'Gazlı'}),u('7Up / Fruko',95,{secenek:[boy],alt:'Gazlı'}),
  u('Lipton Ice Tea',95,{gramaj:'33 cl',alt:'Soğuk çay & meyve suyu'}),u('Tropicana',95,{gramaj:'33 cl',alt:'Soğuk çay & meyve suyu'}),
  u('Büyük Ayran',50,{gramaj:'27 cl',alt:'Ayran'}),u('Küçük Ayran',45,{gramaj:'17 cl',alt:'Ayran'}),u('Ayran 1 Lt.',115,{gramaj:'1 Lt.',alt:'Ayran'}),
  u('Şalgam Suyu',60,{gramaj:'33 cl',alt:'Şalgam'}),
  u('Meyveli Soda',50,{gramaj:'20 cl',alt:'Soda'}),u('Soda',45,{gramaj:'20 cl',alt:'Soda'}),
  u('Su',25,{gramaj:'50 cl',alt:'Su'})]);
 k('Sıcak İçecekler','',[]);
 k('Tatlılar & Dondurmalar','',[
  u('Fırın Sütlaç',160,{alt:'Tatlı'}),u('Katmer Tatlısı',200,{alt:'Tatlı'}),
  u('Cup Pasta',160,{gramaj:'130 Gr.',secenek:[S('Çeşit',[['Çikolatalı',0],['Frambuazlı',0],['Karamelli',0],['Limonlu',0],['Fıstıklı',0]],'tek',true)],rozet:'Mutlaka dene',alt:'Tatlı'}),
  u('Maraş Usulü Cup',60,{gramaj:'100 ml',alt:'Algida'}),u('Maraş Usulü Dilim',65,{gramaj:'100 ml',alt:'Algida'}),
  u("Carte d'Or Meyve R.",70,{gramaj:'100 ml',alt:'Algida'}),u("Carte d'Or Çikolata R.",70,{gramaj:'100 ml',alt:'Algida'}),
  u('Magnum Mini Badem',70,{gramaj:'55 ml',alt:'Algida'}),u('Magnum Mini Cookie',70,{gramaj:'57,5 ml',alt:'Algida'})]);
 return K;
}

async function tohumla(env){
 const DB=env.DB;const st=[];
 const k0=await DB.prepare('SELECT COUNT(*) n FROM kategori').first();
 if(!k0.n){
  const K=menuTohum();
  for(let i=0;i<K.length;i++){
   const r=await DB.prepare('INSERT INTO kategori(ad,aciklama,sira,aktif,oto) VALUES(?,?,?,1,1)').bind(K[i].ad,K[i].aciklama||'',i+1).run();
   const kid=r.meta.last_row_id;
   K[i].urunler.forEach((x,j)=>st.push(DB.prepare('INSERT INTO urun(kategori_id,ad,aciklama,gramaj,fiyat,alt_grup,sira,aktif,stok,secenek,rozet) VALUES(?,?,?,?,?,?,?,1,1,?,?)')
    .bind(kid,x.ad,x.aciklama||'',x.gramaj||'',x.fiyat,x.alt||'',j+1,JSON.stringify(x.secenek||[]),x.rozet||'')));
  }
 }
 const b0=await DB.prepare('SELECT COUNT(*) n FROM bolum').first();
 if(!b0.n){
  const B=[['Giriş',['Masa 1','Masa 2','Masa 3','Masa 4']],['Üst Kat',['Masa 1','Masa 2','Masa 3','Masa 4']],['Üst Kat · Teras 1',['Masa 1','Masa 2','Masa 3']],['Üst Kat · Teras 2',['Masa 1','Masa 2','Masa 3']]];
  for(let i=0;i<B.length;i++){
   const r=await DB.prepare('INSERT INTO bolum(ad,sira) VALUES(?,?)').bind(B[i][0],i+1).run();
   B[i][1].forEach((m,j)=>st.push(DB.prepare('INSERT INTO masa(bolum_id,ad,sira,kod,aktif) VALUES(?,?,?,?,1)').bind(r.meta.last_row_id,m,j+1,rnd(8))));
  }
 }
 const u0=await DB.prepare('SELECT COUNT(*) n FROM kullanici').first();
 if(!u0.n){
  const pw=env.ILK_SIFRE||'maydonoz2026';
  st.push(DB.prepare('INSERT INTO kullanici(ad,kadi,pw,rol,aktif,ts) VALUES(?,?,?,?,1,?)').bind('Yönetici','yonetici',await hashPw(pw),'yonetici',now()));
 }
 st.push(DB.prepare(`INSERT OR REPLACE INTO ayar(k,v) VALUES('surum','1')`));
 for(let i=0;i<st.length;i+=50)await DB.batch(st.slice(i,i+50));
}

// ---------------------------------------------------------------- yardımcılar
async function masaBul(env,kod){return kod?await env.DB.prepare('SELECT m.*,b.ad bolum FROM masa m LEFT JOIN bolum b ON b.id=m.bolum_id WHERE m.kod=? AND m.aktif=1').bind(String(kod)).first():null}
async function oturumBul(env,token){if(!token)return null;return await env.DB.prepare(`SELECT * FROM oturum WHERE token=? AND durum='acik'`).bind(String(token)).first()}
async function oturumMasalari(env,oid){const r=await env.DB.prepare('SELECT m.id,m.ad,m.kod,m.sira,m.bolum_id,b.ad bolum FROM masa m LEFT JOIN bolum b ON b.id=m.bolum_id WHERE m.oturum_id=? ORDER BY b.sira,m.sira').bind(oid).all();return r.results}
function etiketYap(ms){if(!ms.length)return '';const b=ms[0].bolum||'';const ad=ms.map(m=>m.ad.replace(/^Masa\s*/i,'')).join(' + ');return (b?b+' · ':'')+(/^masa/i.test(ms[0].ad)?'Masa ':'')+ad}
async function etiketGuncelle(env,oid){const ms=await oturumMasalari(env,oid);const e=etiketYap(ms);await env.DB.prepare('UPDATE oturum SET etiket=? WHERE id=?').bind(e,oid).run();return {ms,e}}
async function oturumAc(env,masa){
 const tok=rnd(24);const r=await env.DB.prepare(`INSERT INTO oturum(token,durum,acildi,son) VALUES(?,'acik',?,?)`).bind(tok,now(),now()).run();
 const oid=r.meta.last_row_id;
 const u=await env.DB.prepare('UPDATE masa SET oturum_id=? WHERE id=? AND oturum_id IS NULL').bind(oid,masa.id).run();
 if(!u.meta.changes){await env.DB.prepare(`DELETE FROM oturum WHERE id=?`).bind(oid).run();const m=await env.DB.prepare('SELECT oturum_id FROM masa WHERE id=?').bind(masa.id).first();return await env.DB.prepare('SELECT * FROM oturum WHERE id=?').bind(m.oturum_id).first()}
 await etiketGuncelle(env,oid);
 return await env.DB.prepare('SELECT * FROM oturum WHERE id=?').bind(oid).first();
}
async function oturumKapat(env,oid,yontem){
 await env.DB.batch([
  env.DB.prepare(`UPDATE oturum SET durum='kapali',kapandi=?,odeme_yontem=COALESCE(?,odeme_yontem) WHERE id=?`).bind(now(),yontem||null,oid),
  env.DB.prepare('UPDATE masa SET oturum_id=NULL WHERE oturum_id=?').bind(oid),
  env.DB.prepare(`UPDATE cagri SET durum='tamam',bitis_ts=? WHERE oturum_id=? AND durum!='tamam'`).bind(now(),oid)]);
}
async function bildir(env,oid,tip,baslik,metin){await env.DB.prepare('INSERT INTO bildirim(oturum_id,ts,tip,baslik,metin) VALUES(?,?,?,?,?)').bind(oid,now(),tip,baslik,metin).run()}
// Hesabı ödenmiş ve uzun süredir hareketsiz masaları boşalt
async function otoKapat(env,a){
 const dk=+(a.oto_kapat_dk||60);if(!dk)return;const sinir=now()-dk*60000;
 const r=await env.DB.prepare(`SELECT o.id FROM oturum o WHERE o.durum='acik' AND o.son<? AND NOT EXISTS(SELECT 1 FROM siparis s WHERE s.oturum_id=o.id AND s.odendi=0 AND s.durum!='iptal')`).bind(sinir).all();
 for(const x of r.results)await oturumKapat(env,x.id);
}

// ---------------------------------------------------------------- menü + akıllı sıralama
async function menuGetir(env,yonetim=false){
 const kat=(await env.DB.prepare('SELECT * FROM kategori ORDER BY sira,id').all()).results;
 const ur=(await env.DB.prepare('SELECT id,kategori_id,ad,aciklama,gramaj,fiyat,alt_grup,sira,aktif,stok,secenek,rozet,(foto IS NOT NULL AND foto!=\'\') fotolu FROM urun ORDER BY sira,id').all()).results;
 const sat=(await env.DB.prepare(`SELECT k.urun_id,SUM(k.adet) n FROM kalem k JOIN siparis s ON s.id=k.siparis_id WHERE s.ts>? AND s.durum!='iptal' GROUP BY k.urun_id`).bind(now()-30*86400000).all()).results;
 const skor={};for(const x of sat)skor[x.urun_id]=x.n;
 const out=[];
 for(const k of kat){
  if(!yonetim&&!k.aktif)continue;
  let L=ur.filter(u=>u.kategori_id===k.id&&(yonetim||u.aktif)).map(u=>({...u,secenek:JSON.parse(u.secenek||'[]'),satis:skor[u.id]||0}));
  if(k.oto&&!yonetim)L=akilliSirala(L);
  if(!yonetim&&!L.length)continue;
  out.push({id:k.id,ad:k.ad,aciklama:k.aciklama,aktif:k.aktif,oto:k.oto,sira:k.sira,urunler:L});
 }
 return out;
}
// Aynı cins (alt_grup) ürünler birbirini takip eder. Grup sırası = gruptaki en çok satan ürün;
// grup içinde satış sırası; eşitlikte yöneticinin verdiği sıra.
function akilliSirala(L){
 const G=new Map();
 for(const u of L){const g=(u.alt_grup||'').trim().toLocaleLowerCase('tr')||('#'+u.id);if(!G.has(g))G.set(g,[]);G.get(g).push(u)}
 const gr=[...G.values()].map(a=>{a.sort((x,y)=>y.satis-x.satis||x.sira-y.sira||x.id-y.id);return {a,max:Math.max(...a.map(x=>x.satis)),sira:Math.min(...a.map(x=>x.sira))}});
 gr.sort((x,y)=>y.max-x.max||x.sira-y.sira);
 return gr.flatMap(g=>g.a);
}

// ---------------------------------------------------------------- fiyat hesabı (sunucu tarafı, güvenli)
function kalemHesapla(urun,secim){
 const sec=JSON.parse(urun.secenek||'[]');let birim=urun.fiyat;const yazi=[];
 secim=secim&&typeof secim==='object'?secim:{};
 sec.forEach((g,gi)=>{
  let sel=secim[gi];sel=Array.isArray(sel)?sel:(sel==null?[]:[sel]);
  sel=[...new Set(sel.map(Number).filter(i=>Number.isInteger(i)&&i>=0&&i<g.s.length))];
  if(g.tip!=='coklu')sel=sel.slice(0,1);
  if(g.zorunlu&&!sel.length)sel=[0];
  for(const i of sel){birim+=tl(g.s[i].ek);yazi.push(g.s[i].ad)}
 });
 return {birim,secim:yazi.join(', ')};
}

// ---------------------------------------------------------------- müşteri API
async function musteriDurum(env,ot,sonB,a){
 const ms=await oturumMasalari(env,ot.id);
 const sp=(await env.DB.prepare(`SELECT id,no,ts,durum,notu,toplam,odendi FROM siparis WHERE oturum_id=? ORDER BY id`).bind(ot.id).all()).results;
 const kl=sp.length?(await env.DB.prepare(`SELECT id,siparis_id,ad,secim,adet,tutar,hazir,notu FROM kalem WHERE siparis_id IN (SELECT id FROM siparis WHERE oturum_id=?) ORDER BY id`).bind(ot.id).all()).results:[];
 for(const s of sp)s.kalemler=kl.filter(k=>k.siparis_id===s.id);
 const cg=(await env.DB.prepare(`SELECT c.id,c.tur,c.durum,c.ts,c.notu,u.ad garson FROM cagri c LEFT JOIN kullanici u ON u.id=c.kullanici_id WHERE c.oturum_id=? AND c.ts>? ORDER BY c.id DESC LIMIT 5`).bind(ot.id,now()-3*3600000).all()).results;
 if(a.garson_adi_goster!=='1')cg.forEach(c=>c.garson=null);
 const bl=(await env.DB.prepare('SELECT id,tip,baslik,metin,ts FROM bildirim WHERE oturum_id=? AND id>? ORDER BY id LIMIT 20').bind(ot.id,+sonB||0).all()).results;
 const top=sp.filter(s=>s.durum!=='iptal').reduce((t,s)=>t+s.toplam,0),od=sp.filter(s=>s.durum!=='iptal'&&s.odendi).reduce((t,s)=>t+s.toplam,0);
 return {token:ot.token,etiket:etiketYap(ms),masalar:ms.map(m=>({id:m.id,ad:m.ad,bolum:m.bolum,kod:m.kod})),siparisler:sp,cagrilar:cg,bildirimler:bl,toplam:top,odenen:od};
}

async function musteriAPI(p,req,env,url){
 const a=await ayarlar(env);
 if(a.mod==='sadakat')return HATA('QR menü şu anda kapalı.',403);
 const get=req.method==='GET';let b={};if(!get){try{b=await req.json()}catch(e){}}
 const q=k=>get?url.searchParams.get(k):b[k];
 if(p==='/api/q/foto'){const r=await env.DB.prepare('SELECT foto FROM urun WHERE id=?').bind(+q('id')).first();if(!r||!r.foto)return new Response('',{status:404});
  const m=r.foto.match(/^data:(image\/[a-z]+);base64,(.*)$/);if(!m)return new Response('',{status:404});
  return new Response(b64ToBytes(m[2]),{headers:{'content-type':m[1],'cache-control':'public, max-age=604800'}})}
 const masa=await masaBul(env,q('k'));
 if(!masa)return HATA('Masa bulunamadı. Lütfen masadaki QR kodu tekrar okutun.',404);
 let ot=await oturumBul(env,q('t'));
 // Müşterinin elindeki oturum bu masayı içermiyorsa: masanın kendi açık oturumu varsa ona katıl
 if(ot){const ic=await env.DB.prepare('SELECT 1 FROM masa WHERE id=? AND oturum_id=?').bind(masa.id,ot.id).first();if(!ic&&p==='/api/q/masa')ot=null}
 if(!ot&&masa.oturum_id)ot=await env.DB.prepare(`SELECT * FROM oturum WHERE id=? AND durum='acik'`).bind(masa.oturum_id).first();
 const dokun=async()=>{if(ot)await env.DB.prepare('UPDATE oturum SET son=? WHERE id=?').bind(now(),ot.id).run()};

 if(p==='/api/q/masa'){
  const menu=await menuGetir(env);
  const ayar={isletme:a.isletme,mod:a.mod,odeme_mod:a.odeme_mod,siparis_acik:a.siparis_acik==='1',alt_bilgi:a.alt_bilgi};
  return J({ayar,masa:{id:masa.id,ad:masa.ad,bolum:masa.bolum,kod:masa.kod},durum:ot?await musteriDurum(env,ot,q('b'),a):null,menu});
 }
 if(p==='/api/q/durum'){
  if(!ot)return J({durum:null});
  return J({durum:await musteriDurum(env,ot,q('b'),a)});
 }
 if(p==='/api/q/siparis'&&!get){
  if(a.siparis_acik!=='1')return HATA('Şu anda QR ile sipariş alınmıyor. Lütfen kasaya başvurun.');
  const L=Array.isArray(b.kalemler)?b.kalemler.slice(0,60):[];if(!L.length)return HATA('Sepetiniz boş.');
  const ids=[...new Set(L.map(x=>+x.u).filter(Boolean))];
  const ur=(await env.DB.prepare(`SELECT u.* FROM urun u JOIN kategori k ON k.id=u.kategori_id WHERE u.id IN (${ids.map(()=>'?').join(',')}) AND u.aktif=1 AND u.stok=1 AND k.aktif=1`).bind(...ids).all()).results;
  const UM={};for(const u of ur)UM[u.id]=u;
  const satir=[];let top=0;
  for(const x of L){const u=UM[+x.u];if(!u)return HATA('Sepetinizdeki bazı ürünler artık mevcut değil. Lütfen sepeti kontrol edin.');
   const adet=Math.max(1,Math.min(50,parseInt(x.adet)||1));const h=kalemHesapla(u,x.s);satir.push({u,adet,...h,notu:temiz(x.notu,120)});top+=h.birim*adet}
  if(!ot)ot=await oturumAc(env,masa);
  const no=((await env.DB.prepare(`SELECT COUNT(*) n FROM siparis WHERE ts>?`).bind(gunBasi()).first()).n||0)+1;
  const et=(await etiketGuncelle(env,ot.id)).e;
  const r=await env.DB.prepare(`INSERT INTO siparis(oturum_id,masa_id,etiket,no,ts,durum,notu,toplam,odendi) VALUES(?,?,?,?,?,'yeni',?,?,0)`).bind(ot.id,masa.id,et,no,now(),temiz(b.notu,300),top).run();
  const sid=r.meta.last_row_id;
  await env.DB.batch(satir.map(s=>env.DB.prepare('INSERT INTO kalem(siparis_id,urun_id,ad,secim,adet,birim,tutar,notu) VALUES(?,?,?,?,?,?,?,?)').bind(sid,s.u.id,s.u.ad,s.secim,s.adet,s.birim,s.birim*s.adet,s.notu)));
  await dokun();
  const msj=a.odeme_mod==='self'?a.kasa_mesaj:a.normal_mesaj;
  await bildir(env,ot.id,'siparis','Sipariş #'+no+' alındı',msj);
  return J({ok:true,no,mesaj:msj,odeme_mod:a.odeme_mod,durum:await musteriDurum(env,ot,q('b'),a)});
 }
 if(p==='/api/q/cagri'&&!get){
  const tur=['garson','masa','hesap'].includes(b.tur)?b.tur:'garson';
  if(!ot)ot=await oturumAc(env,masa);
  const acik=await env.DB.prepare(`SELECT id FROM cagri WHERE oturum_id=? AND tur=? AND durum='bekliyor'`).bind(ot.id,tur).first();
  if(acik&&tur!=='masa'){if(b.notu)await env.DB.prepare('UPDATE cagri SET notu=? WHERE id=?').bind(temiz(b.notu,200),acik.id).run();return J({ok:true,zaten:true,durum:await musteriDurum(env,ot,q('b'),a)})}
  let hedef=null;if(tur==='masa'&&b.hedef){const h=await env.DB.prepare('SELECT id FROM masa WHERE id=? AND aktif=1').bind(+b.hedef).first();hedef=h?h.id:null}
  const et=(await etiketGuncelle(env,ot.id)).e;
  await env.DB.prepare(`INSERT INTO cagri(oturum_id,masa_id,etiket,tur,notu,hedef_masa,ts,durum) VALUES(?,?,?,?,?,?,?,'bekliyor')`).bind(ot.id,masa.id,et,tur,temiz(b.notu,200),hedef,now()).run();
  await dokun();
  return J({ok:true,durum:await musteriDurum(env,ot,q('b'),a)});
 }
 if(p==='/api/q/bos'){
  const kendi=ot?(await oturumMasalari(env,ot.id)).map(m=>m.id):[masa.id];
  const ref=await env.DB.prepare('SELECT sira,bolum_id FROM masa WHERE id=?').bind(masa.id).first();
  const r=(await env.DB.prepare('SELECT m.id,m.ad,m.sira,b.ad bolum FROM masa m LEFT JOIN bolum b ON b.id=m.bolum_id WHERE m.bolum_id=? AND m.aktif=1 AND m.oturum_id IS NULL ORDER BY m.sira').bind(ref.bolum_id).all()).results.filter(m=>!kendi.includes(m.id));
  r.sort((x,y)=>Math.abs(x.sira-ref.sira)-Math.abs(y.sira-ref.sira)||x.sira-y.sira);
  const tum=(await env.DB.prepare('SELECT m.id,m.ad,b.ad bolum,(m.oturum_id IS NOT NULL) dolu FROM masa m LEFT JOIN bolum b ON b.id=m.bolum_id WHERE m.aktif=1 ORDER BY b.sira,m.sira').all()).results;
  return J({bos:r,tum});
 }
 if(p==='/api/q/birlestir'&&!get){
  const ids=(Array.isArray(b.masalar)?b.masalar:[]).map(Number).filter(Boolean).slice(0,12);if(!ids.length)return HATA('Masa seçmediniz.');
  if(!ot)ot=await oturumAc(env,masa);
  const ref=await env.DB.prepare('SELECT bolum_id FROM masa WHERE id=?').bind(masa.id).first();
  const st=ids.map(id=>env.DB.prepare('UPDATE masa SET oturum_id=? WHERE id=? AND bolum_id=? AND aktif=1 AND oturum_id IS NULL').bind(ot.id,id,ref.bolum_id));
  const r=await env.DB.batch(st);const n=r.reduce((t,x)=>t+(x.meta.changes||0),0);
  await etiketGuncelle(env,ot.id);await dokun();
  return J({ok:true,eklenen:n,dolu:ids.length-n,durum:await musteriDurum(env,ot,q('b'),a)});
 }
 if(p==='/api/q/ayir'&&!get){
  if(!ot)return HATA('Birleşik masa yok.');
  const ms=await oturumMasalari(env,ot.id);const id=+b.masa;
  if(ms.length<2||!ms.some(m=>m.id===id))return HATA('Bu masa ayrılamaz.');
  if(id===masa.id)return HATA('Oturduğunuz masayı ayıramazsınız.');
  await env.DB.prepare('UPDATE masa SET oturum_id=NULL WHERE id=? AND oturum_id=?').bind(id,ot.id).run();
  await etiketGuncelle(env,ot.id);
  return J({ok:true,durum:await musteriDurum(env,ot,q('b'),a)});
 }
 return HATA('Bilinmeyen istek',404);
}
function gunBasi(){const t=now()+TR;return t-(t%86400000)-TR}

// ---------------------------------------------------------------- personel API
async function personelAPI(p,req,env,url){
 const get=req.method==='GET';let b={};if(!get){try{b=await req.json()}catch(e){}}
 if(p==='/api/p/giris'&&!get){
  const u=await env.DB.prepare('SELECT * FROM kullanici WHERE kadi=? AND aktif=1').bind(temiz(b.kadi,40).toLocaleLowerCase('tr')).first();
  if(!u||!await checkPw(String(b.sifre||''),u.pw)){await new Promise(r=>setTimeout(r,400));return HATA('Kullanıcı adı veya şifre hatalı.',401)}
  const exp=now()+1000*60*60*14;const v=u.id+'.'+exp;const sig=await sign(v,await gizli(env));
  await env.DB.prepare('UPDATE kullanici SET son=? WHERE id=?').bind(now(),u.id).run();
  return J({ok:true,ben:{id:u.id,ad:u.ad,rol:u.rol}},200,{'set-cookie':`${PSESSION}=${encodeURIComponent(v+'.'+sig)}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=50400`});
 }
 if(p==='/api/p/cikis')return J({ok:true},200,{'set-cookie':`${PSESSION}=; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=0`});
 const ben=await personel(req,env);if(!ben)return HATA('Oturum gerekli',401);
 const a=await ayarlar(env);
 const rol=ben.rol, Y=rol==='yonetici';
 const izin=(...r)=>Y||r.includes(rol);
 if(p==='/api/p/ben')return J({ben:{id:ben.id,ad:ben.ad,rol:ben.rol},ayar:{isletme:a.isletme,mod:a.mod,odeme_mod:a.odeme_mod}});

 if(p==='/api/p/akis'){
  await otoKapat(env,a);
  const cg=(await env.DB.prepare(`SELECT c.*,u.ad garson,hm.ad hedef_ad,hb.ad hedef_bolum FROM cagri c LEFT JOIN kullanici u ON u.id=c.kullanici_id LEFT JOIN masa hm ON hm.id=c.hedef_masa LEFT JOIN bolum hb ON hb.id=hm.bolum_id WHERE c.durum!='tamam' OR c.bitis_ts>? ORDER BY c.id DESC LIMIT 60`).bind(now()-15*60000).all()).results;
  const sp=(await env.DB.prepare(`SELECT s.*,o.etiket oetiket,o.durum odurum FROM siparis s JOIN oturum o ON o.id=s.oturum_id WHERE s.durum!='iptal' AND (o.durum='acik' OR (s.ts>? AND (s.teslim_ts IS NULL OR s.teslim_ts>?))) ORDER BY s.id DESC LIMIT 200`).bind(now()-3600000,now()-20*60000).all()).results;
  const kl=sp.length?(await env.DB.prepare(`SELECT * FROM kalem WHERE siparis_id IN (${sp.map(()=>'?').join(',')}) ORDER BY id`).bind(...sp.map(s=>s.id)).all()).results:[];
  for(const s of sp)s.kalemler=kl.filter(k=>k.siparis_id===s.id);
  const ot=(await env.DB.prepare(`SELECT o.*,(SELECT COALESCE(SUM(toplam),0) FROM siparis WHERE oturum_id=o.id AND durum!='iptal') toplam,(SELECT COALESCE(SUM(toplam),0) FROM siparis WHERE oturum_id=o.id AND durum!='iptal' AND odendi=1) odenen,(SELECT COUNT(*) FROM siparis WHERE oturum_id=o.id AND durum!='iptal') sayi FROM oturum o WHERE o.durum='acik' ORDER BY o.acildi`).all()).results;
  const masalar=(await env.DB.prepare('SELECT m.id,m.ad,m.sira,m.oturum_id,m.bolum_id,b.ad bolum FROM masa m LEFT JOIN bolum b ON b.id=m.bolum_id WHERE m.aktif=1 ORDER BY b.sira,m.sira').all()).results;
  const cevrim=(await env.DB.prepare('SELECT id,ad,rol FROM kullanici WHERE aktif=1 AND son>? ORDER BY ad').bind(now()-150000).all()).results;
  return J({ben:{id:ben.id,ad:ben.ad,rol:ben.rol},odeme_mod:a.odeme_mod,cagrilar:cg,siparisler:sp,oturumlar:ot,masalar,cevrim,t:now()});
 }
 if(p==='/api/p/ustlen'&&!get){
  const c=await env.DB.prepare('SELECT * FROM cagri WHERE id=?').bind(+b.id).first();if(!c)return HATA('Çağrı bulunamadı');
  const r=await env.DB.prepare(`UPDATE cagri SET durum='ustlenildi',kullanici_id=?,ustlenme_ts=? WHERE id=? AND durum='bekliyor'`).bind(ben.id,now(),c.id).run();
  if(!r.meta.changes){const k=await env.DB.prepare('SELECT u.ad FROM cagri c LEFT JOIN kullanici u ON u.id=c.kullanici_id WHERE c.id=?').bind(c.id).first();return HATA('Bu çağrıyı '+(k&&k.ad||'başka biri')+' üstlendi.',409)}
  const ad=a.garson_adi_goster==='1'?' ('+ben.ad+')':'';
  const m=c.tur==='hesap'?'Hesap isteğiniz alındı, garsonumuz'+ad+' geliyor.':c.tur==='masa'?'Masa bildiriminiz alındı, garsonumuz'+ad+' ilgileniyor.':a.cagri_mesaj+(ad?' Garson:'+ad.replace(/[()]/g,''):'');
  await bildir(env,c.oturum_id,'cagri','Çağrınız yanıtlandı',m);
  return J({ok:true});
 }
 if(p==='/api/p/cagri_bitir'&&!get){
  await env.DB.prepare(`UPDATE cagri SET durum='tamam',bitis_ts=?,kullanici_id=COALESCE(kullanici_id,?),ustlenme_ts=COALESCE(ustlenme_ts,?) WHERE id=?`).bind(now(),ben.id,now(),+b.id).run();
  return J({ok:true});
 }
 if(p==='/api/p/hazir'&&!get){
  if(!izin('mutfak','garson','kasa'))return HATA('Yetki yok',403);
  const s=await env.DB.prepare('SELECT * FROM siparis WHERE id=?').bind(+b.siparis).first();if(!s)return HATA('Sipariş yok');
  const kl=(await env.DB.prepare('SELECT * FROM kalem WHERE siparis_id=?').bind(s.id).all()).results;
  let sec=b.hepsi?kl.filter(k=>!k.hazir).map(k=>k.id):(Array.isArray(b.kalemler)?b.kalemler.map(Number):[]);
  sec=sec.filter(id=>kl.some(k=>k.id===id&&!k.hazir));
  if(!sec.length)return HATA('Hazır işaretlenecek ürün seçmediniz.');
  await env.DB.batch(sec.map(id=>env.DB.prepare('UPDATE kalem SET hazir=1,hazir_ts=?,hazir_kim=? WHERE id=?').bind(now(),ben.id,id)));
  const hz=kl.filter(k=>k.hazir||sec.includes(k.id));const hepsi=hz.length===kl.length;
  const yeni=kl.filter(k=>sec.includes(k.id)).map(k=>k.adet+'× '+k.ad+(k.secim?' ('+k.secim+')':'')).join(', ');
  const topA=kl.reduce((t,k)=>t+k.adet,0),hzA=hz.reduce((t,k)=>t+k.adet,0);
  await env.DB.prepare(`UPDATE siparis SET durum=?,hazir_ts=CASE WHEN ? THEN ? ELSE hazir_ts END WHERE id=?`).bind(hepsi?'hazir':'kismi',hepsi?1:0,now(),s.id).run();
  if(hepsi)await bildir(env,s.oturum_id,'hazir','Sipariş #'+s.no+' hazır!',a.hazir_mesaj+(sec.length<kl.length?' Son hazırlananlar: '+yeni:''));
  else await bildir(env,s.oturum_id,'kismi','Siparişinizin bir kısmı hazır ('+hzA+'/'+topA+')','Hazır olanlar: '+yeni+'. Teslim alabilirsiniz, kalanlar hazırlanıyor.');
  return J({ok:true,hepsi});
 }
 if(p==='/api/p/hazirlaniyor'&&!get){await env.DB.prepare(`UPDATE siparis SET durum='hazirlaniyor' WHERE id=? AND durum='yeni'`).bind(+b.siparis).run();return J({ok:true})}
 if(p==='/api/p/teslim'&&!get){
  const s=await env.DB.prepare('SELECT * FROM siparis WHERE id=?').bind(+b.siparis).first();if(!s)return HATA('Sipariş yok');
  await env.DB.batch([env.DB.prepare(`UPDATE siparis SET durum='teslim',teslim_ts=? WHERE id=?`).bind(now(),s.id),env.DB.prepare('UPDATE kalem SET hazir=1,hazir_ts=COALESCE(hazir_ts,?) WHERE siparis_id=?').bind(now(),s.id)]);
  return J({ok:true});
 }
 if(p==='/api/p/iptal'&&!get){
  if(!izin('kasa'))return HATA('Yalnızca kasa veya yönetici iptal edebilir.',403);
  const s=await env.DB.prepare('SELECT * FROM siparis WHERE id=?').bind(+b.siparis).first();if(!s)return HATA('Sipariş yok');
  await env.DB.prepare(`UPDATE siparis SET durum='iptal' WHERE id=?`).bind(s.id).run();
  await bildir(env,s.oturum_id,'iptal','Sipariş #'+s.no+' iptal edildi',temiz(b.neden,150)||'Ayrıntı için lütfen kasaya başvurun.');
  return J({ok:true});
 }
 if(p==='/api/p/odeme'&&!get){
  if(!izin('kasa'))return HATA('Ödemeyi kasa veya yönetici alır.',403);
  const y=['nakit','kart','diger'].includes(b.yontem)?b.yontem:'nakit';
  if(b.siparis){await env.DB.prepare(`UPDATE siparis SET odendi=?,odeme_yontem=?,odeme_ts=? WHERE id=?`).bind(b.geri?0:1,b.geri?null:y,b.geri?null:now(),+b.siparis).run();
   const s=await env.DB.prepare('SELECT oturum_id,no FROM siparis WHERE id=?').bind(+b.siparis).first();
   if(s&&!b.geri)await bildir(env,s.oturum_id,'odeme','Ödemeniz alındı','Sipariş #'+s.no+' için ödemeniz alındı. Afiyet olsun!');
   return J({ok:true})}
  if(b.oturum){await env.DB.prepare(`UPDATE siparis SET odendi=1,odeme_yontem=?,odeme_ts=? WHERE oturum_id=? AND odendi=0 AND durum!='iptal'`).bind(y,now(),+b.oturum).run();
   await bildir(env,+b.oturum,'odeme','Hesabınız kapatıldı','Ödemeniz alındı. Bizi tercih ettiğiniz için teşekkürler, yine bekleriz!');
   if(b.kapat)await oturumKapat(env,+b.oturum,y);
   return J({ok:true})}
  return HATA('Eksik bilgi');
 }
 if(p==='/api/p/kapat'&&!get){
  if(!izin('kasa','garson'))return HATA('Yetki yok',403);
  const ac=await env.DB.prepare(`SELECT COUNT(*) n FROM siparis WHERE oturum_id=? AND odendi=0 AND durum!='iptal'`).bind(+b.oturum).first();
  if(ac.n&&!b.zorla)return HATA('Bu masada ödenmemiş '+ac.n+' sipariş var.',409);
  await oturumKapat(env,+b.oturum);return J({ok:true});
 }
 if(p==='/api/p/tasi'&&!get){
  // Oturumu (müşterinin masasını) başka boş masaya taşı – "masa numaram hatalı" bildirimi için
  const hedef=await env.DB.prepare('SELECT * FROM masa WHERE id=? AND aktif=1').bind(+b.masa).first();if(!hedef)return HATA('Masa yok');
  if(hedef.oturum_id&&hedef.oturum_id!==+b.oturum)return HATA('Hedef masa dolu. Önce o masayı boşaltın veya birleştirin.',409);
  const kaynak=b.kaynak?+b.kaynak:null;
  const st=[];
  if(kaynak)st.push(env.DB.prepare('UPDATE masa SET oturum_id=NULL WHERE id=? AND oturum_id=?').bind(kaynak,+b.oturum));
  else st.push(env.DB.prepare('UPDATE masa SET oturum_id=NULL WHERE oturum_id=?').bind(+b.oturum));
  st.push(env.DB.prepare('UPDATE masa SET oturum_id=? WHERE id=?').bind(+b.oturum,hedef.id));
  if(b.cagri)st.push(env.DB.prepare(`UPDATE cagri SET durum='tamam',bitis_ts=?,kullanici_id=COALESCE(kullanici_id,?),ustlenme_ts=COALESCE(ustlenme_ts,?) WHERE id=?`).bind(now(),ben.id,now(),+b.cagri));
  await env.DB.batch(st);
  const {e}=await etiketGuncelle(env,+b.oturum);
  await bildir(env,+b.oturum,'masa','Masanız güncellendi','Masanız '+e+' olarak düzeltildi.');
  return J({ok:true});
 }
 if(p==='/api/p/birlestir'&&!get){
  const ids=(b.masalar||[]).map(Number);
  const r=await env.DB.batch(ids.map(id=>env.DB.prepare('UPDATE masa SET oturum_id=? WHERE id=? AND oturum_id IS NULL').bind(+b.oturum,id)));
  await etiketGuncelle(env,+b.oturum);return J({ok:true,eklenen:r.reduce((t,x)=>t+(x.meta.changes||0),0)});
 }
 if(p==='/api/p/ayir'&&!get){
  const m=await env.DB.prepare('SELECT * FROM masa WHERE id=?').bind(+b.masa).first();if(!m||!m.oturum_id)return HATA('Masa zaten boş');
  const ms=await oturumMasalari(env,m.oturum_id);if(ms.length<2)return HATA('Tek masalı oturum ayrılamaz; masayı kapatın.');
  await env.DB.prepare('UPDATE masa SET oturum_id=NULL WHERE id=?').bind(m.id).run();await etiketGuncelle(env,m.oturum_id);return J({ok:true});
 }
 if(p==='/api/p/sifre'&&!get){
  const u=await env.DB.prepare('SELECT pw FROM kullanici WHERE id=?').bind(ben.id).first();
  if(!await checkPw(String(b.eski||''),u.pw))return HATA('Mevcut şifre hatalı.');
  if(String(b.yeni||'').length<6)return HATA('Yeni şifre en az 6 karakter olmalı.');
  await env.DB.prepare('UPDATE kullanici SET pw=? WHERE id=?').bind(await hashPw(String(b.yeni)),ben.id).run();return J({ok:true});
 }
 if(p.startsWith('/api/y/')){if(!Y)return HATA('Bu işlem yalnızca yönetici içindir.',403);return yonetimAPI(p,req,env,url,b,ben,a)}
 return HATA('Bilinmeyen istek',404);
}

// ---------------------------------------------------------------- yönetici API
async function yonetimAPI(p,req,env,url,b,ben,a){
 const DB=env.DB;
 if(p==='/api/y/hepsi'){
  const bol=(await DB.prepare('SELECT * FROM bolum ORDER BY sira,id').all()).results;
  const ms=(await DB.prepare('SELECT id,bolum_id,ad,sira,kod,aktif,oturum_id FROM masa ORDER BY sira,id').all()).results;
  const ku=(await DB.prepare('SELECT id,ad,kadi,rol,aktif,son FROM kullanici ORDER BY rol,ad').all()).results;
  const ay={...a};delete ay.gizli;delete ay.surum;
  return J({ayar:ay,bolumler:bol,masalar:ms,kullanicilar:ku,menu:await menuGetir(env,true)});
 }
 if(p==='/api/y/ayar'){
  const izinli=['isletme','mod','odeme_mod','kasa_mesaj','normal_mesaj','hazir_mesaj','cagri_mesaj','siparis_acik','garson_adi_goster','oto_kapat_dk','alt_bilgi'];
  const st=[];for(const k of izinli)if(b[k]!=null){let v=temiz(b[k],400);
   if(k==='mod'&&!['sadakat','menu','ikisi'].includes(v))continue;if(k==='odeme_mod'&&!['self','normal'].includes(v))continue;
   st.push(DB.prepare('INSERT OR REPLACE INTO ayar(k,v) VALUES(?,?)').bind(k,v))}
  if(st.length)await DB.batch(st);return J({ok:true});
 }
 if(p==='/api/y/bolum'){
  if(b.id){await DB.prepare('UPDATE bolum SET ad=? WHERE id=?').bind(temiz(b.ad,60),+b.id).run();return J({ok:true})}
  const s=await DB.prepare('SELECT COALESCE(MAX(sira),0)+1 n FROM bolum').first();
  const r=await DB.prepare('INSERT INTO bolum(ad,sira) VALUES(?,?)').bind(temiz(b.ad,60)||'Yeni bölüm',s.n).run();return J({ok:true,id:r.meta.last_row_id});
 }
 if(p==='/api/y/bolum_sil'){
  const d=await DB.prepare('SELECT COUNT(*) n FROM masa WHERE bolum_id=? AND oturum_id IS NOT NULL').bind(+b.id).first();if(d.n)return HATA('Bu bölümde dolu masa var.');
  await DB.batch([DB.prepare('DELETE FROM masa WHERE bolum_id=?').bind(+b.id),DB.prepare('DELETE FROM bolum WHERE id=?').bind(+b.id)]);return J({ok:true});
 }
 if(p==='/api/y/masa'){
  if(b.id){await DB.prepare('UPDATE masa SET ad=?,bolum_id=COALESCE(?,bolum_id),aktif=COALESCE(?,aktif) WHERE id=?').bind(temiz(b.ad,40),b.bolum_id?+b.bolum_id:null,b.aktif==null?null:(b.aktif?1:0),+b.id).run();return J({ok:true})}
  const adet=Math.max(1,Math.min(40,parseInt(b.adet)||1));const bid=+b.bolum_id;
  const s=await DB.prepare('SELECT COALESCE(MAX(sira),0) n,COUNT(*) c FROM masa WHERE bolum_id=?').bind(bid).first();
  const onek=temiz(b.onek,30)||'Masa';const st=[];
  for(let i=1;i<=adet;i++)st.push(DB.prepare('INSERT INTO masa(bolum_id,ad,sira,kod,aktif) VALUES(?,?,?,?,1)').bind(bid,adet===1&&b.ad?temiz(b.ad,40):onek+' '+(s.c+i),s.n+i,rnd(8)));
  await DB.batch(st);return J({ok:true});
 }
 if(p==='/api/y/masa_sil'){const m=await DB.prepare('SELECT oturum_id FROM masa WHERE id=?').bind(+b.id).first();if(m&&m.oturum_id)return HATA('Masa dolu, önce kapatın.');await DB.prepare('DELETE FROM masa WHERE id=?').bind(+b.id).run();return J({ok:true})}
 if(p==='/api/y/masa_kod'){await DB.prepare('UPDATE masa SET kod=? WHERE id=?').bind(rnd(8),+b.id).run();return J({ok:true})}
 if(p==='/api/y/sirala'){
  const T={bolum:'bolum',masa:'masa',kategori:'kategori',urun:'urun'}[b.tablo];if(!T)return HATA('Geçersiz');
  const ids=(b.ids||[]).map(Number).filter(Boolean);
  await DB.batch(ids.map((id,i)=>DB.prepare(`UPDATE ${T} SET sira=? WHERE id=?`).bind(i+1,id)));return J({ok:true});
 }
 if(p==='/api/y/kategori'){
  if(b.id){await DB.prepare('UPDATE kategori SET ad=COALESCE(?,ad),aciklama=COALESCE(?,aciklama),aktif=COALESCE(?,aktif),oto=COALESCE(?,oto) WHERE id=?')
   .bind(b.ad==null?null:temiz(b.ad,60),b.aciklama==null?null:temiz(b.aciklama,300),b.aktif==null?null:(b.aktif?1:0),b.oto==null?null:(b.oto?1:0),+b.id).run();return J({ok:true})}
  const s=await DB.prepare('SELECT COALESCE(MAX(sira),0)+1 n FROM kategori').first();
  const r=await DB.prepare('INSERT INTO kategori(ad,aciklama,sira,aktif,oto) VALUES(?,?,?,1,1)').bind(temiz(b.ad,60)||'Yeni kategori',temiz(b.aciklama,300),s.n).run();return J({ok:true,id:r.meta.last_row_id});
 }
 if(p==='/api/y/kategori_sil'){const n=await DB.prepare('SELECT COUNT(*) n FROM urun WHERE kategori_id=?').bind(+b.id).first();if(n.n&&!b.zorla)return HATA('Kategoride '+n.n+' ürün var.',409);
  await DB.batch([DB.prepare('DELETE FROM urun WHERE kategori_id=?').bind(+b.id),DB.prepare('DELETE FROM kategori WHERE id=?').bind(+b.id)]);return J({ok:true})}
 if(p==='/api/y/urun'){
  let sec=[];try{sec=(Array.isArray(b.secenek)?b.secenek:[]).slice(0,8).map(g=>({ad:temiz(g.ad,60)||'Seçenek',tip:g.tip==='coklu'?'coklu':'tek',zorunlu:!!g.zorunlu,s:(g.s||[]).slice(0,20).map(x=>({ad:temiz(x.ad,80),ek:tl(x.ek)})).filter(x=>x.ad)})).filter(g=>g.s.length)}catch(e){}
  const f=[+b.kategori_id,temiz(b.ad,80),temiz(b.aciklama,400),temiz(b.gramaj,40),tl(b.fiyat),temiz(b.alt_grup,40),b.aktif===false||b.aktif===0?0:1,b.stok===false||b.stok===0?0:1,JSON.stringify(sec),temiz(b.rozet,30)];
  if(!f[1])return HATA('Ürün adı gerekli.');
  let id=+b.id;
  if(id)await DB.prepare('UPDATE urun SET kategori_id=?,ad=?,aciklama=?,gramaj=?,fiyat=?,alt_grup=?,aktif=?,stok=?,secenek=?,rozet=? WHERE id=?').bind(...f,id).run();
  else{const s=await DB.prepare('SELECT COALESCE(MAX(sira),0)+1 n FROM urun WHERE kategori_id=?').bind(f[0]).first();
   const r=await DB.prepare('INSERT INTO urun(kategori_id,ad,aciklama,gramaj,fiyat,alt_grup,aktif,stok,secenek,rozet,sira) VALUES(?,?,?,?,?,?,?,?,?,?,?)').bind(...f,s.n).run();id=r.meta.last_row_id}
  if(b.foto===null)await DB.prepare('UPDATE urun SET foto=NULL WHERE id=?').bind(id).run();
  else if(typeof b.foto==='string'&&/^data:image\/(jpeg|png|webp);base64,/.test(b.foto)&&b.foto.length<600000)await DB.prepare('UPDATE urun SET foto=? WHERE id=?').bind(b.foto,id).run();
  return J({ok:true,id});
 }
 if(p==='/api/y/urun_hizli'){// stok / aktif / fiyat hızlı değişim
  const u=await DB.prepare('SELECT id FROM urun WHERE id=?').bind(+b.id).first();if(!u)return HATA('Ürün yok');
  if(b.stok!=null)await DB.prepare('UPDATE urun SET stok=? WHERE id=?').bind(b.stok?1:0,u.id).run();
  if(b.aktif!=null)await DB.prepare('UPDATE urun SET aktif=? WHERE id=?').bind(b.aktif?1:0,u.id).run();
  if(b.fiyat!=null)await DB.prepare('UPDATE urun SET fiyat=? WHERE id=?').bind(tl(b.fiyat),u.id).run();
  return J({ok:true});
 }
 if(p==='/api/y/urun_sil'){await DB.prepare('DELETE FROM urun WHERE id=?').bind(+b.id).run();return J({ok:true})}
 if(p==='/api/y/kullanici'){
  const rol=['yonetici','garson','mutfak','kasa'].includes(b.rol)?b.rol:'garson';
  const kadi=temiz(b.kadi,40).toLocaleLowerCase('tr').replace(/\s+/g,'');
  if(b.id){
   if(+b.id===ben.id&&(rol!=='yonetici'||b.aktif===false))return HATA('Kendi yönetici yetkinizi kaldıramazsınız.');
   await DB.prepare('UPDATE kullanici SET ad=?,kadi=?,rol=?,aktif=? WHERE id=?').bind(temiz(b.ad,60),kadi,rol,b.aktif===false?0:1,+b.id).run().catch(()=>{throw new Error('kadi')});
   if(b.sifre){if(String(b.sifre).length<6)return HATA('Şifre en az 6 karakter.');await DB.prepare('UPDATE kullanici SET pw=? WHERE id=?').bind(await hashPw(String(b.sifre)),+b.id).run()}
   return J({ok:true});
  }
  if(!kadi||String(b.sifre||'').length<6)return HATA('Kullanıcı adı ve en az 6 karakterli şifre gerekli.');
  const v=await DB.prepare('SELECT id FROM kullanici WHERE kadi=?').bind(kadi).first();if(v)return HATA('Bu kullanıcı adı kullanılıyor.');
  await DB.prepare('INSERT INTO kullanici(ad,kadi,pw,rol,aktif,ts) VALUES(?,?,?,?,1,?)').bind(temiz(b.ad,60)||kadi,kadi,await hashPw(String(b.sifre)),rol,now()).run();return J({ok:true});
 }
 if(p==='/api/y/kullanici_sil'){if(+b.id===ben.id)return HATA('Kendinizi silemezsiniz.');await DB.prepare('UPDATE kullanici SET aktif=0,kadi=kadi||\'#silindi\'||id WHERE id=?').bind(+b.id).run();return J({ok:true})}
 if(p==='/api/y/rapor'){
  const gun=Math.max(1,Math.min(90,+url.searchParams.get('gun')||1));const bas=gun===1?gunBasi():now()-gun*86400000;
  const oz=await DB.prepare(`SELECT COUNT(*) siparis,COALESCE(SUM(toplam),0) ciro,COALESCE(SUM(CASE WHEN odendi=1 THEN toplam END),0) odenen,COUNT(DISTINCT oturum_id) masa FROM siparis WHERE ts>? AND durum!='iptal'`).bind(bas).first();
  const yontem=(await DB.prepare(`SELECT COALESCE(odeme_yontem,'ödenmedi') y,COALESCE(SUM(toplam),0) t FROM siparis WHERE ts>? AND durum!='iptal' GROUP BY odeme_yontem`).bind(bas).all()).results;
  const urunler=(await DB.prepare(`SELECT k.ad,SUM(k.adet) adet,SUM(k.tutar) tutar FROM kalem k JOIN siparis s ON s.id=k.siparis_id WHERE s.ts>? AND s.durum!='iptal' GROUP BY k.ad ORDER BY adet DESC LIMIT 15`).bind(bas).all()).results;
  const saat=(await DB.prepare(`SELECT CAST(((ts+${TR})/3600000)%24 AS INTEGER) h,COUNT(*) n,SUM(toplam) t FROM siparis WHERE ts>? AND durum!='iptal' GROUP BY h ORDER BY h`).bind(bas).all()).results;
  const garson=(await DB.prepare(`SELECT u.id,u.ad,u.rol,COUNT(c.id) cagri,ROUND(AVG((c.ustlenme_ts-c.ts)/1000.0)) ort_sn,MAX(c.ustlenme_ts) son FROM kullanici u LEFT JOIN cagri c ON c.kullanici_id=u.id AND c.ts>? WHERE u.aktif=1 GROUP BY u.id ORDER BY cagri DESC`).bind(bas).all()).results;
  const hazir=(await DB.prepare(`SELECT hazir_kim id,COUNT(*) n FROM kalem k JOIN siparis s ON s.id=k.siparis_id WHERE s.ts>? AND hazir_kim IS NOT NULL GROUP BY hazir_kim`).bind(bas).all()).results;
  for(const g of garson){const h=hazir.find(x=>x.id===g.id);g.hazir=h?h.n:0}
  const cg=await DB.prepare(`SELECT COUNT(*) n,SUM(CASE WHEN durum='bekliyor' THEN 1 ELSE 0 END) bek,ROUND(AVG(CASE WHEN ustlenme_ts IS NOT NULL THEN (ustlenme_ts-ts)/1000.0 END)) ort FROM cagri WHERE ts>?`).bind(bas).first();
  const hz=await DB.prepare(`SELECT ROUND(AVG((hazir_ts-ts)/60000.0),1) dk FROM siparis WHERE ts>? AND hazir_ts IS NOT NULL`).bind(bas).first();
  const gecmis=(await DB.prepare(`SELECT c.id,c.etiket,c.tur,c.notu,c.ts,c.durum,c.ustlenme_ts,u.ad garson FROM cagri c LEFT JOIN kullanici u ON u.id=c.kullanici_id WHERE c.ts>? ORDER BY c.id DESC LIMIT 100`).bind(bas).all()).results;
  return J({ozet:oz,yontem,urunler,saat,garson,cagri:cg,hazir_dk:hz.dk,gecmis});
 }
 return HATA('Bilinmeyen istek',404);
}

// ---------------------------------------------------------------- sayfalar
const KAPALI=(baslik,metin)=>new Response(`<!doctype html><html lang="tr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${baslik}</title><body style="margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#11100E;color:#fff;font-family:system-ui,sans-serif;text-align:center;padding:24px"><div><img src="/logo.png" alt="" style="width:120px"><h2 style="margin:16px 0 8px">${baslik}</h2><p style="color:#cfc6b3;max-width:340px;line-height:1.5">${metin}</p></div></body></html>`,{status:200,headers:{'content-type':'text/html; charset=utf-8','cache-control':'no-store'}});

export default {
 async fetch(req, env){
  const url=new URL(req.url);let p=url.pathname;try{p=decodeURIComponent(p)}catch(e){}
  // QR masa linki: /m/KOD  (büyük/küçük harf korunur)
  const mm=p.match(/^\/m\/([a-z0-9]{4,16})\/?$/i);
  p=p.replace(/[\s:;,.!?)\]>'"]+$/,'').replace(/\/+$/,'').toLowerCase()||'/';
  if(!mm&&p!==(url.pathname.replace(/\/+$/,'')||'/')&&!p.startsWith('/api/')){const R={'/demo':1,'/demo-yonetim':1,'/':1,'/yonetim':1,'/personel':1};const t=R[p]?p:(p.startsWith('/demo-y')||p.startsWith('/demoy')?'/demo-yonetim':p.startsWith('/demo')?'/demo':null);if(t)return Response.redirect(url.origin+t,302)}
  // ---- eski sadakat demosu (dokunulmadı)
  if(p==='/api/login'&&req.method==='POST'){
   let b={};try{b=await req.json()}catch(e){}
   if(b.u===DEMO_USER&&b.p===DEMO_PASS){const exp=Date.now()+1000*60*60*8;const v='demo.'+exp;const sig=await sign(v,env.SESSION_SECRET||'maydonoz-demo-secret');
    return new Response(JSON.stringify({ok:true}),{headers:{'content-type':'application/json','set-cookie':`${SESSION}=${encodeURIComponent(v+'.'+sig)}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=28800`}})}
   return new Response(JSON.stringify({ok:false}),{status:401,headers:{'content-type':'application/json'}})}
  if(p==='/api/logout'&&req.method==='POST')return new Response('{}',{headers:{'content-type':'application/json','set-cookie':`${SESSION}=; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=0`}});
  if(p==='/api/me')return (await authed(req,env))?new Response('{"user":"demo"}',{headers:{'content-type':'application/json'}}):new Response('{}',{status:401,headers:{'content-type':'application/json'}});

  // ---- QR sistemi
  const statik={'/logo.png':'logo-256.png','/icon-192.png':'icon-192.png','/icon-512.png':'icon-512.png','/sw.js':'sw.js','/chart.umd.js':'chart.umd.js','/qrcode.js':'qrcode.js'};
  if(statik[p])return serve(statik[p],p==='/sw.js'?{'service-worker-allowed':'/'}:{});
  if(!env.DB){if(p.startsWith('/api/q/')||p.startsWith('/api/p/')||mm||p==='/yonetim'||p==='/personel')return KAPALI('Kurulum bekleniyor','Veritabanı bağlantısı henüz yapılmadı.')}
  else await hazirla(env);
  if(p.startsWith('/api/q/'))return musteriAPI(p,req,env,url);
  if(p.startsWith('/api/p/')||p.startsWith('/api/y/'))return personelAPI(p.startsWith('/api/y/')?p:p,req,env,url).catch(e=>HATA(e.message==='kadi'?'Bu kullanıcı adı kullanılıyor.':'Sunucu hatası: '+e.message,500));
  const a=env.DB?await ayarlar(env):VARSAYILAN;
  if(mm){if(a.mod==='sadakat')return KAPALI('QR menü şu anda kapalı','Siparişiniz için lütfen kasaya başvurun. Afiyet olsun!');return serve('qr.html')}
  if(p==='/menu-manifest.webmanifest')return new Response(JSON.stringify({name:a.isletme+' QR Menü',short_name:'Menü',start_url:'/',display:'standalone',background_color:'#11100E',theme_color:'#F6BB05',icons:[{src:'/icon-192.png',sizes:'192x192',type:'image/png'},{src:'/icon-512.png',sizes:'512x512',type:'image/png'}]}),{headers:{'content-type':'application/manifest+json'}});
  if(p==='/yonetim')return serve('yonetim.html');
  if(p==='/personel')return serve('personel.html');
  if(p==='/demo'&&a.mod==='menu')return KAPALI('Sadakat kartı şu anda kapalı','Bu işletme şu anda yalnızca QR menü kullanıyor.');
  const routes={'/':'index.html','/demo':'demo.html','/demo-yonetim':'admin.html','/manifest.webmanifest':'manifest.webmanifest'};
  if(p==='/')return serve('index.html',{},h=>h.replace('<!--MOD-->',anaSayfaEk(a.mod)).replace(/<!--SADAKAT-->[\s\S]*?<!--\/SADAKAT-->/,m=>a.mod==='menu'?'':m));
  if(routes[p])return serve(routes[p]);
  return new Response('<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width"><body style="font-family:sans-serif;padding:24px"><h3>Sayfa bulunamadı</h3><p><a href="/demo">Müşteri demosu</a></p><p><a href="/demo-yonetim">Yönetim paneli</a></p><p><a href="/yonetim">QR menü yönetimi</a></p></body>',{status:404,headers:{'content-type':'text/html; charset=utf-8'}});
 }
};
function anaSayfaEk(mod){
 if(mod==='sadakat')return '';
 return '<div class="ctas" style="margin-top:14px"><a class="a2" href="/yonetim">QR menü yönetimi</a><a class="a2" href="/personel">Personel ekranı</a></div>';
}
