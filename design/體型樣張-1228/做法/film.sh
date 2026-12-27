#!/bin/bash
# 影格 → 4_動作.mp4（三隻接在一起，左下角標名字）
cd "$(dirname "$0")/../../.." || exit 1
W=.autotest/bodies; S=$W/shot/film; : > $W/list.txt
i=0; for w in 大塊頭 瘦猴 瘋牛; do
  printf '%s' "$w" > $W/name$i.txt
  ffmpeg -y -loglevel error -framerate 30 -start_number $((i*1000+8)) -i $S/%04d.jpg -vf "drawtext=fontfile='C\:/Windows/Fonts/msjhbd.ttc':textfile=$W/name$i.txt:x=36:y=h-90:fontsize=44:fontcolor=white:box=1:boxcolor=0x1c1628:boxborderw=14" -c:v libx264 -crf 20 -pix_fmt yuv420p $W/part$i.mp4
  echo "file part$i.mp4" >> $W/list.txt; i=$((i+1)); done
ffmpeg -y -loglevel error -f concat -safe 0 -i $W/list.txt -c copy -movflags +faststart design/體型樣張-1228/4_動作.mp4
