#!/bin/bash
# 重做觀眾丟的三樣東西：drops.sculta → assets/crowd/drops.glb。要先裝 Sculta（看 ../rome_sculta/README.md），跑完開一次 Godot 的 --headless --import。
cd "$(dirname "$0")" || exit 1
REPO="$(cygpath -m "$PWD/../../..")"
SCULTA="${SCULTA:-$REPO/.autotest/tools/sculta/node_modules/sculta-3d/bin/sculta.mjs}"
node "$SCULTA" eval --scene --strict --out "$REPO/assets/crowd/drops.glb" "$@" drops.sculta
