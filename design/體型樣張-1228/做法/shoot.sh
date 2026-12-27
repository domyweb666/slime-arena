#!/bin/bash
# shoot.sh <解析度> <--only=…> [其他]：等鎖、拍圖。
cd "$(dirname "$0")/../../.." || exit 1
W=.autotest/bodies; r=$1; shift
until sh .autotest/onelife-rules/g.sh bodies 90 "res://design/體型樣張-1228/ShapeShot.tscn" --audio-driver Dummy --resolution $r -- --autotest-gear "$@" > $W/run.tmp; ! grep -q LOCKED $W/run.tmp; do sleep 2; done; cat $W/run.tmp
