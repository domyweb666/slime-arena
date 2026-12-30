#!/bin/sh
G="/e/老虎機釣魚/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
cd "$(dirname "$0")/.." || exit 1
mkdir -p .autotest
until mkdir .autotest/.godot_lock 2>/dev/null; do sleep 2; done
# 存檔（user://）每次用全新的空資料夾，跑完清掉：不碰多米真正的存檔，也不會跟同時在跑的其他副本互相蓋。
DATA=$(mktemp -d "$PWD/.autotest/appdata.XXXXXX") || { rmdir .autotest/.godot_lock; exit 1; }
trap 'rm -rf "$DATA"; rmdir .autotest/.godot_lock' EXIT
export APPDATA="$(cygpath -w "$DATA")"
L=.autotest/final; mkdir -p $L
one() { n=$1; t=$2; shift 2; timeout $t "$G" --path . "$@" > $L/$n.log 2>&1; echo "$n exit=$? $(grep '=====' $L/$n.log | sort -u | tail -1) PASS=$(grep -c 'PASS' $L/$n.log) FAIL=$(grep -c 'FAIL:' $L/$n.log) ERR=$(grep 'SCRIPT ERROR\|^ERROR' $L/$n.log | grep -vc 'at exit')"; grep "FAIL:\|SCRIPT ERROR\|^ERROR" $L/$n.log | grep -v "at exit" | sort -u | head -5; }
one main 520 --fixed-fps 60 -- --autotest --art=flat
one timeup 480 --fixed-fps 60 -- --autotest --timeup --art=flat
one ai4 300 --headless --fixed-fps 60 -- --autotest --aitest --art=flat
one ai10 400 --headless --fixed-fps 60 -- --autotest --aitest --art=flat --fighters=10 --arena=28 --kills=12
one menu16 400 --resolution 1280x720 -- --menutest --art=flat
one menunotch 400 --resolution 1559x720 -- --menutest --art=flat --safe-area=108,0,108,38
one league 300 --headless res://scenes/debug/LeagueTest.tscn -- --menutest-league
one career 300 --headless res://scenes/debug/CareerTest.tscn -- --autotest-career
one run 300 --headless res://scenes/debug/RunTest.tscn -- --autotest-run
one route 400 --headless res://scenes/debug/RouteTest.tscn -- --autotest-run
one skill 300 --headless --fixed-fps 60 res://scenes/debug/SkillTest.tscn -- --autotest-skill
one ragdoll 400 --headless --fixed-fps 60 res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll
one elite 500 --headless --fixed-fps 60 res://scenes/debug/EliteTest.tscn -- --autotest-elite
one elitelook 300 --headless --fixed-fps 60 res://scenes/debug/EliteLookTest.tscn -- --autotest-elitelook
one eliteintro 300 --headless --fixed-fps 60 res://scenes/debug/EliteIntroTest.tscn -- --autotest-eliteintro --elite-intro
one sudden 400 --headless --fixed-fps 60 res://scenes/debug/SuddenTest.tscn -- --autotest-sudden
one arena 300 --resolution 1280x720 res://scenes/debug/ArenaTest.tscn -- --autotest-arena
one foekind 300 --headless --fixed-fps 60 res://scenes/debug/FoeKindTest.tscn -- --autotest-foe-kind
one rules 200 --headless res://scenes/debug/RulesTest.tscn -- --autotest-rules
one ach 300 --headless res://scenes/debug/AchievementTest.tscn -- --achievementtest
one perk 400 --headless --fixed-fps 60 res://scenes/debug/PerkTest.tscn -- --autotest-run
one hazard 500 --headless --fixed-fps 60 res://scenes/debug/HazardTest.tscn -- --autotest-hazard
one crowd 400 --headless --fixed-fps 60 res://scenes/debug/CrowdTest.tscn -- --autotest-crowd
one kind 300 --headless --fixed-fps 60 res://scenes/debug/KindTest.tscn -- --autotest-kind
one rule2 400 --headless --fixed-fps 60 res://scenes/debug/Rule2Test.tscn -- --autotest-rule2
one boon 300 --headless --fixed-fps 60 res://scenes/debug/BoonTest.tscn -- --autotest-run
one boss 400 --headless --fixed-fps 60 res://scenes/debug/BossTest.tscn -- --autotest-boss
one roadwrap 300 --headless res://scenes/debug/RoadWrapTest.tscn -- --autotest-roadwrap
one leader 400 --headless --fixed-fps 60 res://scenes/debug/LeaderTest.tscn -- --autotest-leader
one prefs 200 --headless res://scenes/debug/PrefsTest.tscn -- --autotest-prefs
one aitier 200 --headless --fixed-fps 60 res://scenes/debug/AiTierTest.tscn -- --autotest-aitier
echo ALLDONE
