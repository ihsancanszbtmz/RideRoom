"""Makes web/shell.html (the page Godot exports the web build into) from
web/shell.src.html: puts in the few letters of the title font it needs."""
import base64, os, subprocess, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
F = os.path.join(ROOT, "assets/fonts")
from fontTools import merge, subset
from fontTools.ttLib import TTFont

with tempfile.TemporaryDirectory() as tmp:
	parts = []
	for name, text in (("cinzel-latin-900-normal.woff2", "SINR KALE"), ("cinzel-latin-ext-900-normal.woff2", "İ")):
		out = os.path.join(tmp, name + ".ttf")
		opt = subset.Options(layout_features=["kern"], hinting=False)
		font = subset.load_font(os.path.join(F, name), opt)
		s = subset.Subsetter(opt)
		s.populate(text=text)
		s.subset(font)
		font.flavor = None
		font.save(out)
		parts.append(out)
	font = merge.Merger().merge(parts)
	font.flavor = "woff2"
	out = os.path.join(tmp, "title.woff2")
	font.save(out)
	data = base64.b64encode(open(out, "rb").read()).decode()
src = open(os.path.join(ROOT, "web/shell.src.html"), encoding="utf-8").read()
open(os.path.join(ROOT, "web/shell.html"), "w", encoding="utf-8").write(src.replace("@@FONT@@", data))
print("web/shell.html: title font %d bytes" % len(data))
