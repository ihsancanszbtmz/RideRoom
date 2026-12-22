#!/bin/bash
# Builds the web version into server/public for the Cloudflare worker.
# Files over 25 MiB cannot be static assets, so the engine (.wasm) is stored
# gzip-compressed and the game data (.pck) in parts; the worker serves both
# back as normal files (see server/src/index.js).
set -euo pipefail
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.."
ls assets/audio_el/v_alp_hi.wav > /dev/null || { echo "assets/audio_el is missing: see tools/master_elevenlabs.py" >&2; exit 1; }
STAGE=$(mktemp -d)
python3 tools/make_web_shell.py
"$GODOT" --headless --path . --export-release "Web" "$STAGE/index.html"
python3 tools/web_rotate_patch.py "$STAGE/index.js"
gzip -9 "$STAGE/index.wasm"
split -b 20000000 -d -a 1 "$STAGE/index.pck" "$STAGE/index.pck.part"
rm "$STAGE/index.pck"
rm -rf server/public
mkdir -p server/public
mv "$STAGE"/* server/public/
rmdir "$STAGE"
ls -la server/public
