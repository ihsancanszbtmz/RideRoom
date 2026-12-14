"""Lets the web build play sideways on a phone held upright.

When a touch screen is taller than wide (an iPhone with rotation lock on),
the page turns the game canvas 90 degrees (CSS in export_presets.cfg) and
this patch makes Godot's engine script size the canvas for the turned view
and map touches back into it. Run on the exported index.js."""
import sys

path = sys.argv[1]
s = open(path, encoding="utf-8").read()

old_size = "width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)"
new_size = ("const skr=window.skRot?window.skRot():false;"
	"width=Math.floor((skr?window.innerHeight:window.innerWidth)*scale);"
	"height=Math.floor((skr?window.innerWidth:window.innerHeight)*scale)")
old_pos = "computePosition:function(evt,rect){const canvas=GodotConfig.canvas;"
new_pos = (old_pos + "if(document.body.classList.contains(\"sk-rot\")){"
	"return[(evt.clientY-rect.y)*canvas.width/rect.height,"
	"(rect.x+rect.width-evt.clientX)*canvas.height/rect.width]}")
for old, new in ((old_size, new_size), (old_pos, new_pos)):
	if s.count(old) != 1:
		sys.exit("web_rotate_patch: engine script changed, cannot find: " + old[:60])
	s = s.replace(old, new)
open(path, "w", encoding="utf-8").write(s)
