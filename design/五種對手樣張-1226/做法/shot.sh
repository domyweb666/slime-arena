#!/bin/sh
# shot.sh <名單> [其他參數]
cd /d/claude-tmp/leap-foes-1226
mkdir -p appdata; export APPDATA="D:\\claude-tmp\\leap-foes-1226\\appdata"
G="/e/老虎機釣魚/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
l=$1; shift
timeout 90 "$G" --path "D:/claude-tmp/leap-foes-1226" --resolution 1280x720 res://scenes/debug/FoeShot.tscn -- --autotest-foe-shot --list=$l --out=$l "$@" > foes/out/$l.log 2>&1
echo exit=$?; grep -E "ERROR|error" -A2 foes/out/$l.log | head -20; ls foes/out
