#!/bin/bash
# 重做全部：動作 → 量數字 → 錄影（Godot，兩次）→ 拼影片與圖。只改了強度表也是跑這支。
cd "$(dirname "$0")/../../.." || exit 1
export PYTHONUTF8=1; D=design/動作誇張-1228; W=.autotest/motion; mkdir -p $W
[ "$1" = compose ] || { python $D/做法/exaggerate.py && python $D/做法/measure.py > $D/量測.txt || exit 1; }
shoot() { until sh .autotest/onelife-rules/g.sh motion_$1 90 "res://$D/Show.tscn" --audio-driver Dummy --resolution $2 --fixed-fps 30 $([ $1 = game ] && echo --write-movie $W/game.avi) -- --autotest-gear --$1 > $W/run.tmp; ! grep -q LOCKED $W/run.tmp; do sleep 1; done; cat $W/run.tmp; }
case "$1" in compose) ;; near|game) shoot $1 $([ $1 = near ] && echo 1920x720 || echo 1280x720);; *) shoot near 1920x720; shoot game 1280x720;; esac
python $D/做法/compose.py
