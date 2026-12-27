"""影格 → 4_動作.mp4：三隻接在一起，左上角寫名字和動作。python film.py [壓縮品質，預設 24]"""
import json, os, subprocess, sys
from PIL import Image, ImageDraw, ImageFont
os.chdir(os.path.dirname(os.path.abspath(__file__))+"/../../.."); S, OUT = ".autotest/final/shot/", "design/體型定案-1228/4_動作.mp4"; F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n); INK = (28, 22, 40)
WORD = {"idle": "待機", "run": "跑步", "leap_start": "起跳", "leap_air": "空中", "leap_slam": "落地斬", "hit": "受擊", "death": "倒下", "victory": "勝利", "bull_ready": "衝撞準備", "bull_charge": "衝撞", "bull_crash": "撞到"}
p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1280x720", "-r", "30", "-i", "-", "-an", "-c:v", "libx264", "-preset", "slow", "-crf", sys.argv[1] if len(sys.argv) > 1 else "24", "-pix_fmt", "yuv420p", "-movflags", "+faststart", OUT], stdin=subprocess.PIPE)
def tag(d, y, text, size, fill=INK): w = d.textlength(text, font=F(size)); d.rounded_rectangle((24, y, 24+w+size*.9, y+size*1.55), size*.35, fill=fill); d.text((24+size*.45, y+size*.08), text, font=F(size), fill="white")
for k, who in enumerate(("大塊頭", "瘦猴", "瘋牛")):
    rows = json.load(open(S+"film_%s.json" % who, encoding="utf8"))
    for i, (clip, speed) in enumerate(rows):
        im = Image.open(S+"film/%04d.jpg" % (k*1000+i)).convert("RGB"); d = ImageDraw.Draw(im); tag(d, 22, who, 40); tag(d, 98, WORD[clip], 28)
        if speed < 1: tag(d, 154, "慢動作 %.1f 倍" % speed, 24, (176, 40, 30))
        p.stdin.write(im.tobytes())
p.stdin.close(); p.wait(); print(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=codec_type,width,height,r_frame_rate:format=duration,size", "-of", "csv=p=0", OUT], capture_output=True, text=True).stdout)
