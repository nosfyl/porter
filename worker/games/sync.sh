#!/usr/bin/env bash
# the rules come from Gambit, as they are. run this after they change there: worker/games/sync.sh [gambit folder]
set -euo pipefail
cd "$(dirname "$0")"; from=${1:-../../../gambit}/desk/web
for f in chess rules; do { echo "// from Gambit's desk/web/$f.js, by sync.sh. change it there"; sed "s#'\./chess'#'./chess.mjs'#" "$from/$f.js"; } > "$f.mjs"; done
