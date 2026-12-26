#!/bin/bash
# 整套重做：Sculta 做零件 → 擺進場地 glb → 重畫地面的影子。不用 Blender。要先裝 Sculta，看 README.md。
cd "$(dirname "$0")" || exit 1
REPO="$(cygpath -m "$PWD/../../..")"
SCULTA="${SCULTA:-$REPO/.autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs}"
export STYLE2_WORK="${STYLE2_WORK:-$REPO/.autotest/tools/rome_sculta_work}"
export STYLE2_OUT="$STYLE2_WORK/out"
mkdir -p "$STYLE2_OUT/assets/arena/rome"
for f in stone monument crowd; do
	node "$SCULTA" eval --scene --strict --out "$STYLE2_WORK/$f.glb" "$f.sculta" > "$STYLE2_WORK/$f.log" || { cat "$STYLE2_WORK/$f.log"; exit 1; }
done
python build.py "$STYLE2_WORK" || exit 1
# 地面圖沿用 rome_ground.py（花紋一模一樣，只有影子跟著新的東西變）；它順便寫的 glb 在暫存區，不用
python ../style2/rome_ground.py || exit 1
cp "$STYLE2_OUT/assets/arena/rome/ground.png" "$REPO/assets/arena/rome/ground.png"
