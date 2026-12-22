"""Fits Godot's web engine script to our page (web/shell.src.html). Run on the
exported index.js. Three changes:

1. The canvas takes the size the page gives it (skBox): inside the safe area,
   and turned 90 degrees while a phone is held upright.
2. Touches are mapped back into the turned canvas.
3. On touch screens the engine's own hidden text field stays off. It grabs the
   focus back ten times a second, so nothing typed on an iPhone reached the
   page's text box while the keys went into the game behind it."""
import sys

path = sys.argv[1]
s = open(path, encoding="utf-8").read()

old_size = "width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)"
new_size = ("const skb=window.skBox();width=Math.floor(skb.w*scale);height=Math.floor(skb.h*scale)")
old_pos = "computePosition:function(evt,rect){const canvas=GodotConfig.canvas;"
new_pos = (old_pos + "if(document.body.classList.contains(\"sk-rot\")){"
	"return[(evt.clientY-rect.y)*canvas.width/rect.height,"
	"(rect.x+rect.width-evt.clientX)*canvas.height/rect.width]}")
old_ime = "ime_active:function(active){"
new_ime = old_ime + "if(window.skTouch)return;"
for old, new in ((old_size, new_size), (old_pos, new_pos), (old_ime, new_ime)):
	if s.count(old) != 1:
		sys.exit("web_rotate_patch: engine script changed, cannot find: " + old[:60])
	s = s.replace(old, new)
open(path, "w", encoding="utf-8").write(s)

# 4. The service worker: a phone that has played before keeps the whole game in
#    its cache, and Godot's default waits for every page to close before it
#    changes to a new version. Ours changes at once and reloads the page (the
#    browser looks for a new version when the page is opened).
sw = path.replace("index.js", "index.service.worker.js")
s = open(sw, encoding="utf-8").read()
old_in = "event.waitUntil(caches.open(CACHE_NAME).then((cache) => cache.addAll(CACHED_FILES)));"
new_in = "self.skipWaiting();\n\t" + old_in
old_act = "\tevent.waitUntil(caches.keys().then("
new_act = "\tlet updated = false;\n" + old_act
old_keys = "// Remove old caches.\n"
new_keys = old_keys + "\t\t\tupdated = keys.some((key) => key.startsWith(CACHE_PREFIX) && key !== CACHE_NAME);\n"
old_end = "self.registration.navigationPreload.enable() : Promise.resolve();\n\t}));"
new_end = ("self.registration.navigationPreload.enable() : Promise.resolve();\n\t}).then(() => self.clients.claim()).then(async () => {\n"
	"\t\tif (updated) for (const c of await self.clients.matchAll({ type: 'window' })) c.navigate(c.url).catch(() => {});\n\t}));")
for old, new in ((old_in, new_in), (old_act, new_act), (old_keys, new_keys), (old_end, new_end)):
	if s.count(old) != 1:
		sys.exit("web_rotate_patch: service worker changed, cannot find: " + old[:60])
	s = s.replace(old, new)
open(sw, "w", encoding="utf-8").write(s)
