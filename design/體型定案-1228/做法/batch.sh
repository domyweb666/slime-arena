#!/bin/bash
# batch.sh "<解析度> <--only=…> [其他]" "…" …：一個引號是一次 Godot。每 2 秒試一次鎖，一次拿鎖最多 8 分鐘，沒拍完就放掉、等 20 秒再排。
cd "$(dirname "$0")/../../.." || exit 1
G="/e/老虎機釣魚/tools/godot/Godot_v4.7.2-stable_win64_console.exe"; W=.autotest/final; K=.autotest/.godot_lock; mkdir -p $W/shot/film; DATA=
free() { [ -n "$DATA" ] && rm -rf "$DATA"; DATA=; rmdir $K 2>/dev/null; trap - EXIT; }
while [ $# -gt 0 ]; do
  until mkdir $K 2>/dev/null; do sleep 2; done
  trap free EXIT; trap 'exit 1' INT TERM
  DATA=$(mktemp -d "$PWD/.autotest/appdata.XXXXXX") || exit 1
  export APPDATA="$(cygpath -w "$DATA")"; t0=$(date +%s); echo "拿到鎖 $(date +%T)"
  while [ $# -gt 0 ] && [ $(( $(date +%s) - t0 )) -lt 375 ]; do
    read -r r rest <<< "$1"; L=$W/log_$(echo "$rest" | tr -c 'a-z一-龥,\n' '_' | cut -c1-60).txt
    timeout 90 "$G" --path "$(cygpath -m "$PWD")" "res://design/體型定案-1228/FinalShot.tscn" --audio-driver Dummy --resolution $r -- --autotest-gear $rest > "$L" 2>&1 & P=$!
    while kill -0 $P 2>/dev/null; do sleep 1; grep -q "Parse Error" "$L" && kill $P; done; wait $P; c=$?      # 腳本寫壞了就提早收，不要佔著鎖
    echo "$rest exit=$c ERR=$(grep 'SCRIPT ERROR\|^ERROR' "$L" | grep -vc 'at exit') $(date +%T)"; grep 'SCRIPT ERROR\|^ERROR\|Parse Error' -A2 "$L" | grep -v 'at exit' | sort -u | head -6; grep '\[measure\]' "$L"; shift
  done
  free; echo "放鎖 $(date +%T)"; [ $# -gt 0 ] && sleep 20
done
exit 0
