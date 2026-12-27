#!/bin/bash
# 從 tripo/ 的檔案重做全部：解壓 → 修權重 → 做裝備 → Godot 拍圖、錄影格 → 拼圖、影片。動作讀 assets/foes/hero_v2.glb，跟主角同一份。
cd "$(dirname "$0")/../../.." || exit 1
export PYTHONUTF8=1; D=design/體型定案-1228/做法; mkdir -p .autotest/final/shot/film
bash $D/decode.sh > /dev/null; python $D/bodies.py && bash $D/gear.sh || exit 1
bash $D/shoot.sh
