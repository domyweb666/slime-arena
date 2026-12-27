#!/bin/bash
# 影格 → 4_動作.mp4（三隻接在一起；左邊原本、右邊很誇張）
cd "$(dirname "$0")/../../.." || exit 1
W=.autotest/final; S=$W/shot/film; : > $W/list.txt; F="fontfile='C\:/Windows/Fonts/msjhbd.ttc':fontcolor=white:box=1:boxcolor=0x1c1628:boxborderw=12"
printf '原本的動作' > $W/a.txt; printf '很誇張的動作' > $W/b.txt; i=0
for w in 大塊頭 瘦猴 瘋牛; do printf '%s' "$w" > $W/name$i.txt
  ffmpeg -y -loglevel error -framerate 30 -start_number $((i*1000)) -i $S/%04d.jpg -vf "drawtext=$F:textfile=$W/name$i.txt:x=(w-tw)/2:y=26:fontsize=42,drawtext=$F:textfile=$W/a.txt:x=w*0.27-tw/2:y=h-70:fontsize=30,drawtext=$F:textfile=$W/b.txt:x=w*0.73-tw/2:y=h-70:fontsize=30" -c:v libx264 -crf ${CRF:-22} -pix_fmt yuv420p $W/part$i.mp4 || exit 1
  echo "file part$i.mp4" >> $W/list.txt; i=$((i+1)); done
ffmpeg -y -loglevel error -f concat -safe 0 -i $W/list.txt -c copy -movflags +faststart design/體型定案-1228/4_動作.mp4; ffprobe -v error -show_entries format=duration,size -of csv=p=0 design/體型定案-1228/4_動作.mp4
