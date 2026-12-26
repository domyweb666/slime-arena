#!/bin/bash
# 羅馬第二版整套重做。直接寫進專案的 assets/arena/rome/。
B="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
cd "$(dirname "$0")" || exit 1
export STYLE2_OUT="${STYLE2_OUT:-$(cygpath -m "$PWD/../../..")}"
[ "$1" = notex ] || python rome_tex.py || exit 1
"$B" --background --python rome_build.py 2>&1 | grep -E "ARENA|BAKE|Error|line|Trace"
python rome_ground.py
