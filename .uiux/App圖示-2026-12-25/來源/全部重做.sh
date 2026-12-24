#!/bin/sh
# 重做四個圖示候選與總覽圖。需要 Blender 5.3、Python（numpy、opencv-python、Pillow）。
# 只想調背景或顏色：跳過第一段，直接跑 post.py 和 overview.py。
cd "$(dirname "$0")" || exit 1
BL="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
for x in a b c d; do "$BL" -b --python-exit-code 1 --python render_$x.py || exit 1; done
python post.py && python overview.py
