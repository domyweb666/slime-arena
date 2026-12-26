#!/bin/bash
# 重做主角、四個頭目、五種對手的模型：Sculta 做零件 → 改身體比例、裝上去 → assets/foes/*.glb。約 5 秒。做完要跑一次 Godot --headless --import。
cd "$(dirname "$0")" || exit 1
REPO="$(cygpath -m "$PWD/../../..")"
SCULTA="${SCULTA:-$REPO/.autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs}"
WORK="$REPO/.autotest/tools/foes_work"
mkdir -p "$WORK"
node "$SCULTA" eval --scene --strict --out "$WORK/props.glb" props.sculta > "$WORK/props.log" || { cat "$WORK/props.log"; exit 1; }
python build.py "$WORK/props.glb"
