"""把 Godot 錄的兩段影片拼成交件的三個檔。在專案根目錄跑（run.sh 會叫）。"""
import json, os, subprocess, sys
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
W, D = ".autotest/motion/", "design/動作誇張-1228/"; V = ("現在", "大一點", "很誇張"); INK = (28, 22, 40)
F = lambda n: ImageFont.truetype("C:/Windows/Fonts/msjhbd.ttc", n)
def bar(w, h, items):
    im = Image.new("RGB", (w, h), INK); d = ImageDraw.Draw(im)
    for x, text, size, color in items: d.text((x, h / 2), text, font=F(size), fill=color, anchor="mm")
    return np.asarray(im)
def frames(path):
    c = cv2.VideoCapture(path); out = []
    while True:
        ok, f = c.read()
        if not ok: return out
        out.append(f[..., ::-1])
class Out:
    def __init__(s, path, w, h, crf=20): s.p = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (w, h), "-r", "30", "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", str(crf), "-pix_fmt", "yuv420p", "-movflags", "+faststart", path], stdin=subprocess.PIPE)
    def add(s, f): s.p.stdin.write(np.ascontiguousarray(f, np.uint8).tobytes())
    def end(s): s.p.stdin.close(); s.p.wait()
WHITE, GOLD = (255, 255, 255), (255, 205, 80)
def three(f): f = f.copy(); w = f.shape[1] // 3; f[:, w-3:w+3] = INK; f[:, 2*w-3:2*w+3] = INK; return f
def near():
    N = json.load(open(W + "near.json", encoding="utf8")); film = [np.asarray(Image.open(W + "near/%04d.jpg" % i).convert("RGB")) for i in range(N[-1]["frame"])]; h, w = film[0].shape[:2]; top = bar(w, 64, [(w * (i + .5) / 3, v, 40, WHITE) for i, v in enumerate(V)]); o = Out(D + "1_對照.mp4", w, h + 64 + 76, 25); total = 0
    for a, b in zip(N, N[1:]):
        foot = bar(w, 76, [(w / 2, a["title"] + ("" if a["speed"] == 1 else "（慢速）"), 46, GOLD if a["speed"] < 1 else WHITE)])
        for f in film[a["frame"] + SHIFT:b["frame"] + SHIFT]: o.add(np.vstack([top, three(f), foot])); total += 1
    o.end(); print("1_對照.mp4 %.1f 秒" % (total / 30))
    # 每段最有力的一格（秒）
    BEST = [("idle", 1.55, "待機"), ("run", .5, "跑步"), ("leap_start", .1, "起跳準備"), ("leap_air", .2, "空中"), ("leap_slam", .1, "砸地"), ("attack_1", .2, "橫斬"), ("attack_2", .3, "反手斬"), ("attack_3", .2, "直劈"), ("hit", .1, "被打"), ("death", .2, "倒下"), ("victory", .47, "勝利")]
    cw, ch = 300, 338; left = 130; S = Image.new("RGB", (left + cw * 11 + 6 * 10, 70 + 3 * ch + 12), INK); d = ImageDraw.Draw(S)
    for i, (clip, t, title) in enumerate(BEST):
        a = min((n for n in N if n.get("clip") == clip), key=lambda n: n["speed"]); f = film[a["frame"] + SHIFT + round(t / a["speed"] * 30)]; x = left + i * (cw + 6); d.text((x + cw / 2, 35), title, font=F(36), fill=WHITE, anchor="mm")
        for v in range(3):
            q = w // 3; c = f[:, v * q:(v + 1) * q]; k = min(q, int(h * cw / ch)); m = (q - k) // 2; S.paste(Image.fromarray(c[:, m:m + k].copy()).resize((cw, ch), Image.LANCZOS), (x, 70 + v * (ch + 6)))
    for v in range(3): d.text((left / 2, 70 + v * (ch + 6) + ch / 2), V[v], font=F(36), fill=WHITE, anchor="mm")
    S.save(D + "2_對照.png")
def game():
    N = json.load(open(W + "game.json", encoding="utf8")); film = frames(W + "game.avi"); G = {v: [n for n in N if n.get("version") == v] for v in V}; h, w = film[0].shape[:2]; k = 640; o = Out(D + "3_遊戲大小.mp4", 1920, h + 64 + 76, 22); total = 0
    top = bar(1920, 64, [(1920 * (i + .5) / 3, v, 40, WHITE) for i, v in enumerate(V)])
    for i in range(4):
        n = min(G[v][i + 1]["frame"] - G[v][i]["frame"] for v in V); foot = bar(1920, 76, [(960, G[V[0]][i]["title"], 46, WHITE)])
        for j in range(n): m = (w - k) // 2; o.add(np.vstack([top, three(np.hstack([film[G[v][i]["frame"] + SHIFT + j][:, m:m + k] for v in V])), foot])); total += 1
    o.end(); print("3_遊戲大小.mp4 %.1f 秒" % (total / 30))
SHIFT = 0
if os.path.exists(W + "near.json"): near()
if os.path.exists(W + "game.avi"): game()
