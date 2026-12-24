#!/bin/bash
# 八個菁英加獨立物件一起匯出（平行跑）。用法：BLENDER=<blender.exe> bash run_anims.sh [id ...]
D=$(cd "$(dirname "$0")" && pwd -W 2>/dev/null || pwd)
B=${BLENDER:-"/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"}
for i in ${@:-bull net spin wall triple crack spear champion items}; do
  "$B" --background --python-exit-code 3 --python "$D/3_anim.py" -- $i 2>&1 | grep -E "Error|error|line [0-9]|WARN（|SIZE|CLIPS|EXPORT|ITEM" &
done
wait
# 每格左手有沒有握著，合成一份給 5_check.py
python -c "
import json, os, sys
sys.path.insert(0, sys.argv[1])
from elite_common import EW, IDS
json.dump({e: json.load(open('%s/grip_%s.json' % (EW, e))) for e in IDS}, open(os.environ.get('ELITE_GRIPS', sys.argv[1] + '/elite_grips.json'), 'w'), separators=(',', ':'))
" "$D"
