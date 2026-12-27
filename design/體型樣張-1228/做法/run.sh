#!/bin/bash
# 從頭重做：清臉 → 捏身體畫皮膚 → Sculta 零件 → Godot 拍圖、錄影格 → 拼圖、影片。
cd "$(dirname "$0")/../../.." || exit 1
D=design/體型樣張-1228/做法; W=.autotest/bodies; mkdir -p $W/shot/film
python $D/base.py && python $D/bodies.py && bash $D/gear.sh || exit 1
bash $D/shoot.sh 1920x1080 --only=measure,near,face,move,game; bash $D/shoot.sh 1280x720 --only=game
for w in 大塊頭 瘦猴 瘋牛; do bash $D/shoot.sh 1280x720 --only=film --who=$w; done
python $D/compose.py; bash $D/film.sh
