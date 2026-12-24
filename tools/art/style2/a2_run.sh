#!/bin/bash
# 四個場地整套重做：bash a2_run.sh 16 20 24 28。STYLE2_OUT＝輸出到哪（預設 payload/），STYLE2_WORK＝中間檔。
# grass.png 沿用 1_tiles.py 的，這裡不重畫。
B="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
cd "$(dirname "$0")" || exit 1
python a2_atlas.py && python a2_tiles.py && python a2_props.py && "$B" --background --python a2_build.py -- "$@" 2>&1 | grep -E "ARENA|BAKE|Error|line|Trace" && python a2_ground.py "$@" && python imports.py
