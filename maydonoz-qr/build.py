#!/usr/bin/env python3
"""Maydonoz worker derleyici.
Canlıdaki sadakat demosunun dosyalarını (legacy/worker_canli_yedek.js) + yeni QR menü
sayfalarını (src/) tek bir Cloudflare Worker dosyasında birleştirir: dist/worker.js
"""
import json, os
K = os.path.dirname(os.path.abspath(__file__))
oku = lambda p: open(os.path.join(K, p), encoding='utf-8').read()

eski = oku('legacy/worker_canli_yedek.js')
i = eski.find('const FILES = ') + len('const FILES = ')
FILES, _ = json.JSONDecoder().raw_decode(eski, i)

# Ana sayfa: mod'a göre bölümler
idx = FILES['index.html']['data']
a = '<p class="lead">'
b = 'Yönetim paneli demosu</a></div>'
assert a in idx and b in idx
idx = idx.replace(a, '<!--SADAKAT-->' + a, 1).replace(b, b + '<!--/SADAKAT--><!--MOD-->', 1)
FILES['index.html']['data'] = idx

# Eski sadakat paneline QR menü yönetimi bağlantısı
adm = FILES['admin.html']['data']
c = '</nav>\n  <div class="foot">'
assert c in adm
adm = adm.replace(c, '<a href="/yonetim" style="display:flex;align-items:center;gap:12px;margin-top:10px;background:#F6BB05;color:#11100E;padding:12px;border-radius:12px;font-weight:900;font-size:14px;text-decoration:none">🍽 QR Menü & Sistem Ayarları ›</a>' + c, 1)
FILES['admin.html']['data'] = adm

H = 'text/html; charset=utf-8'
FILES['qr.html'] = {'type': H, 'data': oku('src/qr.html')}
FILES['personel.html'] = {'type': H, 'data': oku('src/personel.html')}
FILES['yonetim.html'] = {'type': H, 'data': oku('src/yonetim.html')}
FILES['qrcode.js'] = {'type': 'application/javascript; charset=utf-8', 'data': oku('vendor/qrcode.js')}

os.makedirs(os.path.join(K, 'dist'), exist_ok=True)
out = '// Maydonoz Döner · Sadakat + QR Menü – Cloudflare Worker (build.py ile üretildi)\nconst FILES = ' + json.dumps(FILES, ensure_ascii=False) + ';\n' + oku('src/app.js')
open(os.path.join(K, 'dist/worker.js'), 'w', encoding='utf-8').write(out)
print('dist/worker.js', len(out.encode()) // 1024, 'KB')
