#!/bin/bash
# 重做裝備與四張圖：量素體 → Sculta 做零件 → 裝備.glb → Godot 截圖 → 拼圖。約兩分鐘。
cd "$(dirname "$0")/../../.." || exit 1
D=design/裝備系統樣張-1228; W=.autotest/gear; mkdir -p $W/shot .autotest/tripo
python $D/做法/fit.py > $W/all.sculta && cat $D/做法/gear.sculta >> $W/all.sculta
node .autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs eval --scene --strict --out $W/parts.glb $W/all.sculta > $W/parts.log || { cat $W/parts.log; exit 1; }
python $D/做法/bake.py $W/parts.glb || exit 1
shoot() { until sh .autotest/onelife-rules/g.sh gear 280 "res://$D/GearShot.tscn" --resolution $1 -- --autotest-gear $2 > $W/run.tmp; ! grep -q LOCKED $W/run.tmp; do sleep 5; done; head -1 $W/run.tmp; }
rm -rf $W/shot/film; shoot 1280x720 --only=game,film; cp $W/shot/game.png $W/shot/game_720.png
shoot 1920x1080; python $D/做法/compose.py
ffmpeg -y -loglevel error -framerate 30 -i $W/shot/film/%04d.png -c:v libx264 -crf 18 -pix_fmt yuv420p -movflags +faststart $D/5_動作.mp4
