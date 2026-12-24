#!/bin/bash
# 整套重做：bash run.sh 16 20 24 28（出圖另外跑 5_shots.py）
B="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
cd "$(dirname "$0")" || exit 1
python 1_atlas.py && "$B" --background --python 2_build.py -- "$@" 2>&1 | grep -E "ARENA|BAKE|Error|line|Trace" && python 3_ground.py "$@" && python 4_export.py "$@"
