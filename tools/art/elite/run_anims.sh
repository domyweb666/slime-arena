#!/bin/bash
# 八個菁英加獨立物件一起匯出（平行跑）。用法：BLENDER=<blender.exe> bash run_anims.sh [id ...]
D=$(cd "$(dirname "$0")" && pwd -W 2>/dev/null || pwd)
B=${BLENDER:-"/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"}
for i in ${@:-bull net spin wall triple crack spear champion items}; do
  "$B" --background --python-exit-code 3 --python "$D/3_anim.py" -- $i 2>&1 | grep -E "Error|error|line [0-9]|WARN（|SIZE|CLIPS|EXPORT|ITEM" &
done
wait
