#!/bin/bash
# 重做五顆頭跟三張圖：清臉 → 捏臉畫臉 → Sculta 做頭髮鬍子 → Godot 截圖 → 拼圖。
cd "$(dirname "$0")/../../.." || exit 1
D=design/頭部樣張-1228; W=.autotest/heads; mkdir -p $W/shot
python $D/做法/base.py && python $D/做法/heads.py || exit 1
cat $D/做法/hair.sculta > $W/all.sculta; python $D/做法/rims.py >> $W/all.sculta
node .autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs eval --scene --strict --out $W/parts.glb $W/all.sculta > $W/parts.log 2>&1 || { tail -c 1500 $W/parts.log; exit 1; }
python $D/做法/bake.py $W/parts.glb || exit 1
shoot() { until sh .autotest/onelife-rules/g.sh heads 90 "res://$D/HeadShot.tscn" --audio-driver Dummy --resolution $1 -- --autotest-gear $2 > $W/run.tmp; ! grep -q LOCKED $W/run.tmp; do sleep 0.5; done; cat $W/run.tmp; }
shoot 1280x720 --only=game; shoot 1920x1080; python $D/做法/compose.py
