#!/bin/sh
# 重做三張故事圖。只試畫：sh run.sh start draft（輸出一半大小）。只調顏色：直接跑 post.py。
cd "$(dirname "$0")" || exit 1
BL="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
for x in ${1:-start promote free}; do "$BL" -b --python-exit-code 1 --python render_$x.py -- $2 2>&1 | grep -i "error\|WARN 搆\|Traceback\|line \|dbg" ; done
