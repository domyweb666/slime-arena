#!/bin/sh
G="/e/老虎機釣魚/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
cd "/e/跳斬大戰"
until mkdir .autotest/.godot_lock 2>/dev/null; do sleep 2; done
trap 'rmdir "/e/跳斬大戰/.autotest/.godot_lock"' EXIT
L=.autotest/final; mkdir -p $L
one() { n=$1; t=$2; shift 2; timeout $t "$G" --path . "$@" > $L/$n.log 2>&1; echo "$n exit=$? $(grep '=====' $L/$n.log | sort -u | tail -1) PASS=$(grep -c 'PASS' $L/$n.log) FAIL=$(grep -c 'FAIL:' $L/$n.log) ERR=$(grep -c 'SCRIPT ERROR' $L/$n.log)"; grep "FAIL:\|SCRIPT ERROR" $L/$n.log | sort -u | head -5; }
one main 520 -- --autotest --art=flat --scene=old
one timeup 480 -- --autotest --timeup --art=flat --scene=old
one aitest 300 --headless -- --autotest --aitest --art=flat --scene=old
one ach 300 --headless res://scenes/debug/AchievementTest.tscn -- --achievementtest
one rules 200 --headless res://scenes/debug/RulesTest.tscn -- --autotest-rules
one menu16 400 --resolution 1280x720 -- --menutest --art=flat
one menunotch 400 --resolution 1559x720 -- --menutest --art=flat --safe-area=108,0,108,38
one menunight 400 --resolution 1559x720 -- --menutest --art=flat --look=night --safe-area=108,0,108,38
echo ALLDONE
