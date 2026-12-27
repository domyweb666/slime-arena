#!/bin/bash
# Tripo 下載回來的 tripo/X_壓縮.glb → tripo/X_原始.glb（Blender 解壓）
cd "$(dirname "$0")/.." || exit 1
for f in tripo/*_壓縮.glb; do o=${f/壓縮/原始}; [ -f "$o" ] || "/c/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b -P 做法/decode.py -- "$(cygpath -w "$PWD/$f")" "$(cygpath -w "$PWD/$o")" 2>&1 | grep -iE "error"; done; ls -la tripo
