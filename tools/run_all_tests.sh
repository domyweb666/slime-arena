#!/bin/sh
G="/e/老虎機釣魚/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
cd "/e/跳斬大戰"
until mkdir .autotest/.godot_lock 2>/dev/null; do sleep 2; done
trap 'rmdir "/e/跳斬大戰/.autotest/.godot_lock"' EXIT
L=.autotest/final; mkdir -p $L
one() { n=$1; t=$2; shift 2; timeout $t "$G" --path . "$@" > $L/$n.log 2>&1; echo "$n exit=$? $(grep '=====' $L/$n.log | sort -u | tail -1) PASS=$(grep -c 'PASS' $L/$n.log) FAIL=$(grep -c 'FAIL:' $L/$n.log) ERR=$(grep 'SCRIPT ERROR\|^ERROR' $L/$n.log | grep -vc 'at exit')"; grep "FAIL:\|SCRIPT ERROR\|^ERROR" $L/$n.log | grep -v "at exit" | sort -u | head -5; }
one main 520 -- --autotest --art=flat
one timeup 480 -- --autotest --timeup --art=flat
one ai4 300 --headless -- --autotest --aitest --art=flat
one ai10 400 --headless -- --autotest --aitest --art=flat --fighters=10 --arena=28 --kills=12
one menu16 400 --resolution 1280x720 -- --menutest --art=flat
one menunotch 400 --resolution 1559x720 -- --menutest --art=flat --safe-area=108,0,108,38
one league 300 --headless res://scenes/debug/LeagueTest.tscn -- --menutest-league
one melee 300 --headless res://scenes/debug/MeleeTest.tscn -- --autotest-melee
one ragdoll 400 --headless --fixed-fps 60 res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll
one arena 300 --resolution 1280x720 res://scenes/debug/ArenaTest.tscn -- --autotest-arena
one rules 200 --headless res://scenes/debug/RulesTest.tscn -- --autotest-rules
one ach 300 --headless res://scenes/debug/AchievementTest.tscn -- --achievementtest
echo ALLDONE
