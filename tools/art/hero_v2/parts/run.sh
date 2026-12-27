#!/bin/bash
# 改了 gear.sculta 才要跑：量素體 → Sculta 做零件 → 覆蓋 ../gear.glb。接著跑 ../build.py。
cd "$(dirname "$0")" || exit 1
REPO="$(cygpath -m "$PWD/../../../..")"
SCULTA="${SCULTA:-$REPO/.autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs}"
W="$REPO/.autotest/hero_v2"; mkdir -p "$W"
python fit.py > "$W/all.sculta" && cat gear.sculta >> "$W/all.sculta"
node "$SCULTA" eval --scene --strict --out "$W/parts.glb" "$W/all.sculta" > "$W/parts.log" || { cat "$W/parts.log"; exit 1; }
python bake.py "$W/parts.glb"
