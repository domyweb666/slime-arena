#!/bin/bash
# check.sh 出圖前綴 角色,角色 [轉幾度]：原本、很誇張兩套動作各拍一輪檢查圖（同一次拿鎖）。
cd "$(dirname "$0")/../../.." || exit 1
D=design/體型定案-1228/做法; rm -f .autotest/final/shot/check_*
bash $D/batch.sh "1280x720 --only=dump,check,measure --cast=$2 --motion= --yaw=${3:-25}" "1280x720 --only=dump,check,measure --cast=$2 --motion=很誇張 --yaw=${3:-25}"
for m in 原本 很誇張; do python $D/sheet.py "$1_$m.png" $m ${H:-400} ${C:-.5}; done; echo DONE
