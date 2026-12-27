#!/bin/bash
# check.sh 出圖.png 角色,角色 [轉幾度] [動作檔，預設 定案]：拍一輪檢查圖。
cd "$(dirname "$0")/../../.." || exit 1
D=design/體型定案-1228/做法; M=${4:-定案}; rm -f .autotest/final/shot/check_${M}_*
bash $D/batch.sh "1280x720 --only=dump,check,measure --cast=$2 --motion=$M --yaw=${3:-25}"
python $D/sheet.py "$1" $M ${H:-400} ${C:-.5}; echo DONE
