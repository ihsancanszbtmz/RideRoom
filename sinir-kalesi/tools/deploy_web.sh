#!/bin/bash
# Puts the web build (server/public, made by tools/build_web.sh) into the
# worker's WEB key-value store. Usage: tools/deploy_web.sh [--remote|--local]
# Every APK release runs this too, so the web version never falls behind.
set -euo pipefail
MODE=${1:---remote}
cd "$(dirname "$0")/../server"
export WRANGLER_HIDE_BANNER=true
W="npx wrangler"
put() {   # key file
  local md5
  md5=$(md5sum "$2" | cut -c1-16)
  $W kv key put --binding WEB "$MODE" "$1" --path "$2" --metadata "{\"etag\":\"$md5\"}" > /dev/null
  echo "  $1 ($(stat -c %s "$2") bytes)"
}
cd public
# the game data in versioned parts, then the list that points at them
ver=$(cat index.pck.part* | md5sum | cut -c1-16)
n=0; size=0
for f in index.pck.part*; do
  ( cd .. && put "index.pck.$ver.part$n" "public/$f" )
  size=$((size + $(stat -c %s "$f"))); n=$((n + 1))
done
for f in *; do
  case "$f" in index.pck.part*|index.html|index.service.worker.js) continue ;; esac
  ( cd .. && put "$f" "public/$f" )
done
cd ..
$W kv key put --binding WEB "$MODE" "index.pck.parts" "{\"n\":$n,\"size\":$size,\"etag\":\"$ver\",\"prefix\":\"index.pck.$ver\"}" > /dev/null
echo "  index.pck.parts -> $ver ($n parts, $size bytes)"
put "index.html" "public/index.html"
# last: seeing a new service worker is what makes phones fetch the new files.
# The store needs up to a minute to show new files everywhere.
[ "$MODE" = "--remote" ] && sleep 60
put "index.service.worker.js" "public/index.service.worker.js"
# old versions of the game data
for k in $($W kv key list --binding WEB "$MODE" --prefix "index.pck." 2>/dev/null | python3 -c "import sys,json; [print(x['name']) for x in json.load(sys.stdin)]"); do
  case "$k" in "index.pck.$ver".*|index.pck.parts) ;; *) $W kv key delete --binding WEB "$MODE" "$k" > /dev/null && echo "  removed $k" ;; esac
done
echo "web build $ver is live ($MODE)"
