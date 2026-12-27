#!/bin/bash
# 從 tripo/ 的檔案重做全部：解壓 → 修權重 → 做裝備 → Godot 拍圖（原本、很誇張各一次）、錄影格 → 拼圖、影片。
cd "$(dirname "$0")/../../.." || exit 1
export PYTHONUTF8=1; D=design/體型定案-1228/做法; mkdir -p .autotest/final/shot/film
bash $D/decode.sh > /dev/null; python $D/bodies.py && bash $D/gear.sh || exit 1
rm -f .autotest/final/shot/film/*.jpg
bash $D/batch.sh "1920x1080 --only=near,face,game" "1280x720 --only=game" "1280x720 --only=measure,move --motion=" "1280x720 --only=measure,move --motion=很誇張" "1280x720 --only=film --cast=大塊頭" "1280x720 --only=film --cast=瘦猴" "1280x720 --only=film --cast=瘋牛" | tee .autotest/final/batch.txt
for m in 原本 很誇張; do awk -v m=$m '/exit=/{on=(m=="原本")?($0 ~ /--motion= /):($0 ~ /--motion=很誇張/)} /\[measure\]/&&on' .autotest/final/batch.txt > design/體型定案-1228/量測_$m.txt; done
python $D/compose.py; bash $D/film.sh; echo DONE
