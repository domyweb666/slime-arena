#!/bin/sh
G="/e/老虎機釣魚/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
cd "/e/跳斬大戰"
until mkdir .autotest/.godot_lock 2>/dev/null; do sleep 2; done
trap 'rmdir "/e/跳斬大戰/.autotest/.godot_lock"' EXIT
L=.autotest/final; mkdir -p $L
one() { n=$1; t=$2; shift 2; timeout $t "$G" --path . "$@" > $L/$n.log 2>&1; echo "$n exit=$? $(grep '=====' $L/$n.log | sort -u | tail -1) PASS=$(grep -c 'PASS' $L/$n.log) FAIL=$(grep -c 'FAIL:' $L/$n.log) ERR=$(grep -c 'SCRIPT ERROR' $L/$n.log)"; grep "FAIL:\|SCRIPT ERROR" $L/$n.log | sort -u | head -5; }
one main 520 -- --mode=classic --autotest --art=flat --scene=old
one timeup 480 -- --mode=classic --autotest --timeup --art=flat --scene=old
one aitest 300 --headless -- --mode=classic --autotest --aitest --art=flat --scene=old
for k in classic night wood gummy; do one jelly_$k 300 -- --autotest --jellyshot --art=flat --scene=old --look=$k; done
one ach 300 --headless res://scenes/debug/AchievementTest.tscn -- --achievementtest
one ach_c 300 --headless res://scenes/debug/AchievementTest.tscn -- --achievementtest --mode=classic
one menu16 400 --resolution 1280x720 -- --menutest --art=flat
one menunotch 400 --resolution 1559x720 -- --menutest --art=flat --safe-area=108,0,108,38
one menu16c 400 --resolution 1280x720 -- --mode=classic --menutest --art=flat
one menunotchc 400 --resolution 1559x720 -- --mode=classic --menutest --art=flat --safe-area=108,0,108,38
one menunight 400 --resolution 1559x720 -- --menutest --art=flat --look=night --safe-area=108,0,108,38
echo ALLDONE
