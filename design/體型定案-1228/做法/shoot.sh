#!/bin/bash
# 只重拍：Godot 拍圖、量測、錄影格 → 四個成品檔。
cd "$(dirname "$0")/../../.." || exit 1
export PYTHONUTF8=1; D=design/體型定案-1228/做法; mkdir -p .autotest/final/shot/film; rm -f .autotest/final/shot/film/*.jpg .autotest/final/shot/move_*
bash $D/batch.sh "1280x720 --only=dump,measure,move" "1280x720 --only=slam" "1920x1080 --only=near,face,game" "1280x720 --only=game" "1280x720 --only=film --cast=大塊頭" "1280x720 --only=film --cast=瘦猴" "1280x720 --only=film --cast=瘋牛" | tee .autotest/final/batch.txt
grep -q 'exit=[1-9]\|ERR=[1-9]' .autotest/final/batch.txt && { echo 有一批沒拍成，成品檔不動; exit 1; }
grep '\[measure\]' .autotest/final/batch.txt > design/體型定案-1228/量測_定案.txt
python $D/compose.py; python $D/film.py; echo DONE
