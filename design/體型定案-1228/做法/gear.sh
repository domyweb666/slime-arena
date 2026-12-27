#!/bin/bash
# 只重做裝備：Sculta → 零件.glb
cd "$(dirname "$0")/../../.." || exit 1
D=design/體型定案-1228/做法; W=.autotest/final; mkdir -p $W/shot/film
node .autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs eval --scene --strict --out $W/parts.glb $D/gear.sculta > $W/parts.log 2>&1 || { tail -c 1500 $W/parts.log; exit 1; }
PYTHONUTF8=1 python $D/bake.py $W/parts.glb
