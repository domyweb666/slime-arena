#!/bin/bash
# 只重做零件：Sculta → 零件.glb
cd "$(dirname "$0")/../../.." || exit 1
D=design/體型樣張-1228/做法; W=.autotest/bodies; cat $D/_head.sculta $D/gear.sculta > $W/all.sculta; python $D/rims.py >> $W/all.sculta
node .autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs eval --scene --strict --out $W/parts.glb $W/all.sculta > $W/parts.log 2>&1 || { tail -c 1500 $W/parts.log; exit 1; }
python $D/bake.py $W/parts.glb
