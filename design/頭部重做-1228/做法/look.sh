#!/bin/bash
# 用法：look.sh 新兵 recruit：tripo/新兵_壓縮.glb → 原始.glb，四個角度的圖拼成 .autotest/heads/recruit.png
cd "$(dirname "$0")/.." || exit 1; P=$(pwd -W); O=$(cd ../../.autotest/heads && pwd -W)
"/c/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b -P 做法/render.py -- "$P/tripo/$1_壓縮.glb" "$P/tripo/$1_原始.glb" "$O/$2.png" 2>&1 | grep -E "OBJ|IMG|BOX|rror"
python -c "
import sys
from PIL import Image
p=sys.argv[1]; c=Image.new('RGB',(2800,700))
for i in range(4):
    im=Image.open(p+'_%d.png'%i).convert('RGBA'); b=Image.new('RGBA',im.size,(150,150,155,255)); b.alpha_composite(im); c.paste(b.convert('RGB'),(700*i,0))
c.save(p+'.png')" "$O/$2"
