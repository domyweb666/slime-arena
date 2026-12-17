# HD-2D 版打擊特效（多米 2026-12-17：「命中、死亡那些特效沒有重畫」）。
# 七種特效一格一格用程式畫，格數、每格大小、排法、每格停留時間都跟卡通版（assets/vfx/）一樣，
# 所以遊戲讀 manifest 的方式不用改。先畫小一號（解析度一半），再用最近鄰放大到原本的格子大小。
# 遊戲用 alpha 剪裁（不是半透明），所以淡出一律用 4x4 有序抖色把像素一顆顆拿掉，不用平滑透明度。
# 特效在遊戲裡不會被染色（sprite_vfx.gd 沒設 albedo_color），直接畫成最後的顏色。
# 色帶延續 draw_hd2d.py：暗部偏冷、亮部偏暖、不用純黑，光從左上來。
# 輸出：assets/hd2d/vfx/<特效名>/sprite-sheet.png＋manifest.json（從卡通版複製，每格的範圍與雜湊重算）。
# 用法：python tools/art/draw_hd2d_vfx.py
import copy
import hashlib
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from art_lib import BAYER4, Canvas, ramp_pick, sphere_light, value_noise
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "vfx")
OUT = os.path.join(ROOT, "assets", "hd2d", "vfx")

# ── 色帶（暗 → 亮）──────────────────────────────
WHITE = "fbf8f0"
# 火花：深橘 → 金黃 → 奶白
HOT = ["7a2a14", "a8401c", "d0642a", "ec913e", "f6c060", "fde7a0", WHITE]
# 爆擊：暗紅 → 橘 → 奶白
CRIT = ["5a1418", "8a2420", "b83a26", "de6a30", "f4a048", "fcd886", WHITE]
# 死亡煙：冷紫灰 → 暖白
SMOKE = ["2b2a3a", "403e52", "5a586c", "777589", "9795a6", "b9b7c4", "dad8e0", "f2f0f2"]
# 塵土：灰褐
DUST = ["3b3029", "574639", "73604d", "907a62", "ad967b", "c8b297", "e0d0b6"]
# 碎石（跟地板卵石同一家）
STONE = ["2a2e3d", "3b4052", "50566a", "686d7f", "838696", "a3a3ab", "c4c0b8"]
# 震波圈：奶油白，在藍灰卵石地上比較跳
RING = ["6b5a3c", "9c8458", "c9b07c", "e8d6a4", "f8efd0", WHITE]
# 復活光：薄荷青
MINT = ["14404a", "1d6a6a", "2e9a88", "56c4a6", "92e2c8", "cff6e8", WHITE]
# 星星：金
GOLDY = ["7a4a12", "b07620", "dca238", "f4cc5a", "fde89a", WHITE]


# ── 小工具 ──────────────────────────────────────
def bayer(x, y):
    return (BAYER4[y % 4][x % 4] + 0.5) / 16


def put(cv, x, y, c, a=1.0):
    """a 是覆蓋率 0～1：小於 1 時用有序抖色決定這顆要不要畫（淡出用）。"""
    if a >= 1.0 or a > bayer(x, y):
        cv.set(x, y, c)


def ease_out(u, p=2.0):
    u = min(max(u, 0.0), 1.0)
    return 1 - (1 - u) ** p


def fade_after(u, start):
    """u 過了 start 才開始淡，到 1 時剩一成（最後一格還留幾顆像素，不會整格空白）。"""
    if u <= start:
        return 1.0
    return max(0.1, 1 - (u - start) / (1 - start))


def star(cv, cx, cy, core, main, minor, rot, ramp, a=1.0, heat=1.0):
    """四芒＋四短芒的光爆：主芒在 rot 與每 90 度，短芒在中間。heat 小於 1 時顏色整體偏暗（冷掉）。"""
    reach = max(core, main, minor) + 1
    for y in range(int(cy - reach) - 1, int(cy + reach) + 2):
        for x in range(int(cx - reach) - 1, int(cx + reach) + 2):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(dx, dy)
            phi = math.atan2(dy, dx) - rot
            r = core + max(0.0, main - core) * abs(math.cos(2 * phi)) ** 14 \
                + max(0.0, minor - core) * abs(math.sin(2 * phi)) ** 14
            if d > r:
                continue
            v = (1 - d / max(r, 0.01)) ** 0.55
            if d < core * 0.6:
                v = 1.0
            put(cv, x, y, ramp_pick(ramp, v * heat, x, y), a)


def plot_line(cv, x0, y0, x1, y1, c, a=1.0):
    steps = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for k in range(steps + 1):
        t = k / steps
        put(cv, int(math.floor(x0 + (x1 - x0) * t)), int(math.floor(y0 + (y1 - y0) * t)), c, a)


def ground_ring(cv, cx, cy, radius, thick, aspect, ramp, a=1.0, v_scale=1.0):
    """平貼地面的圈：畫成縱向壓扁 aspect 倍的橢圓（遊戲裡會拉回正圓），粗細在地面上一樣。外緣最亮。"""
    reach_x = radius + 1
    reach_y = radius / aspect + 1
    for y in range(int(cy - reach_y) - 1, int(cy + reach_y) + 2):
        for x in range(int(cx - reach_x) - 1, int(cx + reach_x) + 2):
            d = math.hypot(x + 0.5 - cx, (y + 0.5 - cy) * aspect)
            if radius - thick <= d <= radius:
                v = (d - (radius - thick)) / max(thick, 0.01)
                put(cv, x, y, ramp_pick(ramp, (0.35 + 0.65 * v) * v_scale, x, y), a)


def sparkle(cv, x, y, size, ramp, a=1.0):
    """小閃光：size 0 一顆點、1 小十字、2 大十字（中心白、臂用色帶）。"""
    put(cv, x, y, WHITE, a)
    if size >= 1:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            put(cv, x + dx, y + dy, ramp[-2], a)
    if size >= 2:
        for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)):
            put(cv, x + dx, y + dy, ramp[-4], a)


def blobs(cv, items, ramp, noise, nshift, a, v_scale=1.0, floor_y=None):
    """一團團雲（煙、塵土）：每團當半顆球打光，後畫的蓋前面的；邊緣先被抖色吃掉。
    items：(cx, cy, r)。noise 讓消散時破得不規則。floor_y 以下不畫（貼地的平底）。"""
    owner = {}
    for idx, (bx, by, r) in enumerate(items):
        if r <= 0.3:
            continue
        for y in range(int(by - r) - 1, int(by + r) + 2):
            for x in range(int(bx - r) - 1, int(bx + r) + 2):
                if not cv.inside(x, y) or (floor_y is not None and y + 0.5 > floor_y):
                    continue
                d = math.hypot(x + 0.5 - bx, y + 0.5 - by)
                if d <= r:
                    owner[(x, y)] = (bx, by, r, d)
    for (x, y), (bx, by, r, d) in owner.items():
        n = noise[(y + nshift) % len(noise)][x % len(noise)]
        density = a + 0.6 * (1 - d / r) - 0.4 + 0.9 * (n - 0.5)
        if a < 1.0 and density <= bayer(x, y):
            continue
        light = sphere_light(x, y, bx, by, r)
        v = (0.18 + 0.82 * light) * v_scale
        cv.set(x, y, ramp_pick(ramp, v, x, y))
    return set(owner)


class Particle:
    def __init__(self, angle_deg, speed, delay=0, size=1):
        self.dx = math.cos(math.radians(angle_deg))
        self.dy = math.sin(math.radians(angle_deg))
        self.speed = speed
        self.delay = delay
        self.size = size


# ── 七種特效（每個函式回傳一格一格的 Canvas，小一號）────────────
def hit_spark(n):
    """命中：尖的四芒光爆，幾顆碎屑往外飛。"""
    w = h = 32
    cx, cy = 16.0, 16.0
    rot = math.radians(-18)
    rnd = random.Random(7)
    debris = [Particle(a + rnd.uniform(-10, 10), rnd.uniform(2.2, 3.4), size=rnd.choice((1, 2)))
              for a in (-60, 10, 75, 140, 200, 255, 320)]
    # 每格：核心、主芒、短芒、覆蓋率、熱度
    stars = [(2.2, 6, 3, 1.0, 1.0), (3.6, 15, 7, 1.0, 1.0), (3.0, 13, 6, 1.0, 0.95),
             (2.0, 10, 4, 0.85, 0.85), (1.2, 7, 3, 0.65, 0.7), (0.6, 4, 2, 0.4, 0.6)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        if i < len(stars):
            core, main, minor, a, heat = stars[i]
            star(cv, cx, cy, core, main, minor, rot, HOT, a, heat)
        if i >= 1:
            k = i - 1
            for p in debris:
                dist = 5 + p.speed * k - 0.16 * p.speed * k * k
                x = cx + p.dx * dist
                y = cy + p.dy * dist + 0.25 * k * k
                c = HOT[-1] if k <= 1 else HOT[4] if k <= 3 else HOT[2]
                a = 1.0 if k <= 3 else 0.6 if k <= 4 else 0.35
                put(cv, int(x), int(y), c, a)
                if p.size == 2 and k <= 3:
                    put(cv, int(x - p.dx * 1.5), int(y - p.dy * 1.5), HOT[3], a)
        frames.append(cv)
    return frames


def crit_hit(n):
    """擊殺一擊：大光爆＋斜斬一道＋往外擴的圈，碎塊飛散。"""
    w, h = 48, 40
    cx, cy = 24.0, 20.0
    rot = math.radians(-22)
    rnd = random.Random(11)
    debris = [Particle(a + rnd.uniform(-12, 12), rnd.uniform(2.6, 3.8), size=rnd.choice((1, 2, 2)))
              for a in range(0, 360, 36)]
    stars = [(3.0, 9, 4, 1.0, 1.0), (5.0, 21, 10, 1.0, 1.0), (5.0, 19, 9, 1.0, 1.0), (3.6, 14, 6, 1.0, 0.9),
             (2.4, 10, 4, 0.85, 0.8), (1.4, 6, 3, 0.7, 0.7), (0.8, 3, 2, 0.45, 0.6)]
    # 圈：半徑、粗細、覆蓋率、熱度（從第 2 格開始）
    rings = {2: (8, 3.0, 1.0, 1.0), 3: (12, 2.6, 1.0, 0.95), 4: (15, 2.2, 1.0, 0.85), 5: (17.5, 2.0, 0.85, 0.75),
             6: (19.5, 1.6, 0.7, 0.65), 7: (21, 1.3, 0.5, 0.55), 8: (22, 1.1, 0.3, 0.5)}
    # 斜斬：長度、粗細（第 1～3 格）
    slashes = {1: (26, 2), 2: (22, 1.5), 3: (14, 1)}
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        if i in rings:
            r, th, a, heat = rings[i]
            ground_ring(cv, cx, cy, r, th, 1 / 0.82, CRIT, a, heat)
        if i < len(stars):
            core, main, minor, a, heat = stars[i]
            star(cv, cx, cy, core, main, minor, rot, CRIT, a, heat)
        if i in slashes:
            length, width = slashes[i]
            ang = math.radians(-28)
            ux, uy = math.cos(ang), math.sin(ang)
            for s in range(-int(length), int(length) + 1):
                taper = 1 - abs(s) / (length + 1)
                for t in range(-int(width), int(width) + 1):
                    if abs(t) > width * taper + 0.3:
                        continue
                    x = int(cx + ux * s - uy * t * 0.7)
                    y = int(cy + uy * s + ux * t * 0.7)
                    put(cv, x, y, WHITE if abs(t) < width * taper * 0.5 + 0.3 else CRIT[5])
        if i >= 1:
            k = i - 1
            for p in debris:
                dist = 7 + p.speed * k - 0.12 * p.speed * k * k
                x = cx + p.dx * dist
                y = cy + p.dy * dist * 0.85 + 0.2 * k * k
                c = CRIT[6] if k <= 1 else CRIT[4] if k <= 3 else CRIT[3] if k <= 5 else CRIT[1]
                a = 1.0 if k <= 5 else 0.6 if k <= 7 else 0.3
                put(cv, int(x), int(y), c, a)
                if p.size == 2 and k <= 5:
                    put(cv, int(x) + 1, int(y), CRIT[2], a)
                    put(cv, int(x), int(y) + 1, CRIT[1], a)
        frames.append(cv)
    return frames


def death_poof(n):
    """死亡：一閃之後一團煙往外漲、往上飄，邊緣抖色消散，旁邊幾顆閃光。原尺寸畫（48 格），細節多一點。"""
    w = h = 48
    cx, cy = 24.0, 26.0
    noise = value_noise(48, 6, 31)
    # 最後的位置（相對中心）與半徑；越下面越後畫（蓋在前面）。
    puffs = sorted([(0, -3, 10), (-12, 0, 7.5), (12, 0, 7.5), (-6, -11, 7), (7, -10, 6.5),
                    (-17, -6, 5), (17, -5, 5), (-5, 7, 6), (6, 7, 6)], key=lambda p: p[1])
    sparks = [(-18, -16, 3), (17, -18, 4), (-21, 4, 5), (20, 6, 6), (0, -22, 6), (-10, 14, 8), (12, 15, 7)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        if i == 0:
            star(cv, cx, cy, 3, 10, 4, math.radians(45), SMOKE[4:] + [WHITE])
        elif i == 1:
            star(cv, cx, cy, 5, 19, 8, math.radians(45), SMOKE[4:] + [WHITE])
        if i >= 1:
            u = (i - 1) / (n - 2)
            g = ease_out(min(1.0, u * 1.6), 2.5)
            shrink = 1 - 0.35 * max(0.0, (u - 0.55) / 0.45)
            rise = -4 * u
            a = fade_after(u, 0.35)
            items = []
            for fx, fy, fr in puffs:
                items.append((cx + fx * (0.3 + 0.7 * g), cy + fy * (0.3 + 0.7 * g) + rise,
                              fr * (0.4 + 0.6 * g) * shrink))
            area = blobs(cv, items, SMOKE, noise, i * 2, a, v_scale=1 - 0.25 * u)
            if a >= 1.0:
                # 還很濃的時候，下半圈描一道暗邊，在地板上比較看得出輪廓。
                for x, y in area:
                    for nx, ny in ((x + 1, y), (x, y + 1), (x - 1, y), (x, y - 1)):
                        if (nx, ny) not in area and cv.inside(nx, ny) and ny >= cy - 2:
                            cv.set(nx, ny, SMOKE[1])
        for sx, sy, start in sparks:
            k = i - start
            if 0 <= k <= 4:
                size = (1, 2, 1, 2, 0)[k]
                sparkle(cv, int(cx + sx), int(cy + sy - k), size, SMOKE, 1.0 if k < 4 else 0.6)
        frames.append(cv)
    return frames


def dust_puff(n):
    """塵土：貼地冒出幾團灰褐小雲往兩邊散開，順便噴兩三顆碎石。"""
    w, h = 36, 20
    cx, ground = 18.0, 16.5
    noise = value_noise(36, 6, 53)
    puffs = [(-13, -1, 3.5), (13, -1, 3.5), (-7, -2, 4.6), (7, -2, 4.6), (0, -3, 5.2)]
    pebbles = [Particle(-150, 1.6), Particle(-35, 1.8), Particle(-100, 1.2)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        u = i / (n - 1)
        g = ease_out(u * 1.3, 3)
        a = fade_after(u, 0.35)
        items = []
        for fx, fy, fr in puffs:
            r = fr * (0.3 + 0.7 * min(1.0, g * 1.3)) * (1 - 0.3 * u)
            items.append((cx + fx * (0.3 + 0.7 * g), ground + fy - 2.5 * u, r))
        blobs(cv, items, DUST, noise, i, a, v_scale=1 - 0.15 * u, floor_y=ground + 0.5)
        if 1 <= i <= 6:
            k = i - 1
            for p in pebbles:
                x = cx + p.dx * p.speed * k * 2.2
                y = ground - 2 + p.dy * p.speed * k * 2.2 + 0.7 * k * k
                if y < ground:
                    put(cv, int(x), int(y), STONE[4] if k < 3 else STONE[2])
        frames.append(cv)
    return frames


def shockwave_ring(n):
    """落地震波：平貼地面往外擴的一圈（遊戲裡縱向拉長 3.4 倍變回正圓），圈內一層淡淡的氣浪，碎石沿圈彈開。
    這張用原尺寸畫（120 格）：遊戲裡縱向會拉長 3.4 倍，畫小一號的話圈頂的鋸齒會被拉成一大階一大階。"""
    w, h = 120, 52
    cx, cy = 60.0, 30.0
    aspect = 3.4
    chips = [Particle(a, 1.0) for a in range(15, 360, 45)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        u = i / (n - 1)
        radius = 6 + 52 * ease_out(u, 2.4)
        thick = 6.4 * (1 - 0.5 * u) + 1.6
        a = fade_after(u, 0.45)
        # 圈內的氣浪：越靠圈越濃，前半段才有。
        haze = 0.4 * (1 - u * 1.6)
        if haze > 0:
            for y in range(h):
                for x in range(w):
                    d = math.hypot(x + 0.5 - cx, (y + 0.5 - cy) * aspect)
                    if radius * 0.5 < d < radius - thick:
                        put(cv, x, y, RING[2], haze * (d / radius - 0.5) / 0.5)
        ground_ring(cv, cx, cy, radius, thick, aspect, RING, a, v_scale=1 - 0.3 * u)
        if i == 0:
            for dy in (-2, -1):
                plot_line(cv, cx - 10, cy + dy, cx + 10, cy + dy, WHITE)
            for dx in (-1, 0):
                plot_line(cv, cx + dx, cy - 4, cx + dx, cy + 1, WHITE)
        if 1 <= i <= 9:
            k = i - 1
            hop = 2.5 * math.sin(math.pi * min(1.0, k / 5))
            for p in chips:
                d = radius + 3
                x = int(cx + p.dx * d)
                y = int(cy + p.dy * d / aspect - hop)
                # 碎石畫成橫的兩格：縱向拉長 3.4 倍後才不會變成一根細柱。
                for dx, c in ((0, STONE[5]), (1, STONE[3])):
                    put(cv, x + dx, y, c if k < 4 else STONE[3], 1.0 if k < 6 else 0.5)
        frames.append(cv)
    return frames


def respawn_shimmer(n):
    """復活：地上先亮一圈，接著一道光柱從地面往上衝再收細，一路有小閃光往上飄。"""
    w, h = 32, 32
    cx, ground = 16.0, 27.0
    rnd = random.Random(23)
    motes = [(rnd.uniform(-8, 8), rnd.randint(0, 10), rnd.uniform(1.0, 1.9)) for _ in range(11)]
    # 光柱（第 3～11 格）：高度、寬度、覆蓋率
    beam = {3: (8, 3, 1.0), 4: (18, 5, 1.0), 5: (26, 7, 1.0), 6: (26, 7, 1.0), 7: (26, 5, 1.0),
            8: (26, 4, 0.9), 9: (25, 3, 0.75), 10: (24, 2, 0.55), 11: (22, 1, 0.35)}
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        # 地上的圈
        rx = 2 + 7 * ease_out(i / 4, 2) if i < 4 else 9 + 0.15 * (i - 4)
        ground_ring(cv, cx, ground, rx, 1.6, 3.0, MINT, fade_after(i / (n - 1), 0.6), 1.0)
        if i in beam:
            bh, bw, a = beam[i]
            half = bw / 2
            for y in range(int(ground - bh), int(ground) + 1):
                up = (ground - y) / bh
                top_fade = 1 - max(0.0, (up - 0.55) / 0.45) ** 1.2 * 0.95
                for x in range(int(cx - half) - 1, int(cx + half) + 1):
                    dx = abs(x + 0.5 - cx)
                    if dx > half:
                        continue
                    v = 0.45 + 0.55 * (1 - dx / max(half, 0.5))
                    put(cv, x, y, ramp_pick(MINT, v, x, y), a * top_fade)
        for k, (mx, start, speed) in enumerate(motes):
            age = i - start
            if 0 <= age <= 5:
                y = ground - 2 - age * speed * 2.2
                size = (0, 1, 2, 1, 0, 0)[age] if (k + age) % 2 == 0 else (0, 1, 1, 0, 0, 0)[age]
                sparkle(cv, int(cx + mx), int(y), size, MINT, 1.0 if age < 4 else 0.5)
        frames.append(cv)
    return frames


def small_star(cv, x, y, size, a=1.0):
    """撿東西的小星星：size 2 是五角感的大星、1 小十字、0 一顆點。"""
    if size >= 2:
        for dx, dy in ((0, -2), (-2, -1), (2, -1), (-1, 1), (1, 1), (-2, 2), (2, 2)):
            put(cv, x + dx, y + dy, GOLDY[1], a)
    if size >= 1:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            put(cv, x + dx, y + dy, GOLDY[3], a)
    put(cv, x, y, WHITE, a)


def star_burst_pickup(n):
    """撿到：先一顆閃光長大，啪一聲，五顆小星星往外噴，邊飛邊縮小閃爍。"""
    w = h = 20
    cx, cy = 10.0, 13.0
    stars = [Particle(270 + k * 72, 1.0) for k in range(5)]
    frames = []
    for i in range(n):
        cv = Canvas(w, h)
        if i == 0:
            sparkle(cv, int(cx), int(cy), 1, GOLDY)
        elif i == 1:
            sparkle(cv, int(cx), int(cy - 1), 2, GOLDY)
        elif i == 2:
            star(cv, cx, cy - 1.5, 1.2, 5, 2.5, 0.0, GOLDY)
        elif i == 3:
            ground_ring(cv, cx, cy - 1, 5, 1.4, 1.0, GOLDY, 1.0)
            star(cv, cx, cy - 1, 1.6, 8, 3.5, 0.0, GOLDY)
        if i >= 4:
            k = i - 4
            if k <= 2:
                ground_ring(cv, cx, cy - 1, 6 + 1.2 * k, 1.0, 1.0, GOLDY, (0.8, 0.5, 0.25)[k])
            dist = 2 + 7 * ease_out(k / 8, 2)
            for j, p in enumerate(stars):
                x = cx + p.dx * dist
                y = cy - 1 + p.dy * dist + 0.12 * k * k
                if k <= 2:
                    size = 2
                elif k <= 5:
                    size = 1
                else:
                    # 最後幾格一閃一閃
                    if (k + j) % 2:
                        continue
                    size = 0
                small_star(cv, int(round(x)), int(round(y)), size)
        frames.append(cv)
    return frames


# 特效名 → (畫法, 放大倍數)
EFFECTS = {
    "hit-spark": (hit_spark, 2),
    "crit-hit": (crit_hit, 2),
    "death-poof": (death_poof, 1),
    "dust-puff": (dust_puff, 2),
    "shockwave-ring": (shockwave_ring, 1),
    "respawn-shimmer": (respawn_shimmer, 2),
    "star-burst-pickup": (star_burst_pickup, 2),
}


def build(name):
    draw, scale = EFFECTS[name]
    src_dir = os.path.join(SRC, name)
    with open(os.path.join(src_dir, "manifest.json"), encoding="utf-8") as f:
        manifest = json.load(f)
    cell_w, cell_h = manifest["source_size"]
    pivot = manifest["pivot"]
    entries = manifest["frames"]
    with Image.open(os.path.join(src_dir, "sprite-sheet.png")) as src_sheet:
        sheet_size = src_sheet.size

    frames = draw(len(entries))
    assert len(frames) == len(entries), f"{name}：畫了 {len(frames)} 格，manifest 要 {len(entries)} 格"
    sheet = Image.new("RGBA", sheet_size, (0, 0, 0, 0))
    out_manifest = copy.deepcopy(manifest)
    # 原本是 PVFX Foundry 的產生資訊，這裡改成我們自己的畫法，避免看起來像那個工具產的。
    for key in ("profile", "renderer", "revision", "clip_hash", "seed", "options", "overrides"):
        out_manifest.pop(key, None)
    out_manifest["program"] = f"tools/art/draw_hd2d_vfx.py:{name}"
    for cv, entry in zip(frames, out_manifest["frames"]):
        assert cv.w * scale == cell_w and cv.h * scale == cell_h, f"{name}：格子大小對不上"
        cell = cv.to_image(scale)
        place = entry["sheet"]
        assert place["width"] == cell_w and place["height"] == cell_h, f"{name}：manifest 不是 grid 版"
        sheet.paste(cell, (place["x"], place["y"]))
        # 每格的可見範圍、雜湊跟著新圖重算（遊戲沒讀，但留著舊值會誤導）。
        box = cell.getbbox() or (0, 0, 0, 0)
        entry["visible_bounds"] = list(box)
        entry["trim_bounds"] = list(box)
        entry["trimmed_pivot"] = [pivot[0] - box[0], pivot[1] - box[1]]
        entry["pixel_hash"] = "sha256:" + hashlib.sha256(cell.tobytes()).hexdigest()
        assert cell.getbbox() is not None, f"{name}：第 {entry['frame']} 格是空的"

    out_dir = os.path.join(OUT, name)
    os.makedirs(out_dir, exist_ok=True)
    sheet.save(os.path.join(out_dir, "sprite-sheet.png"))
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(out_manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"{name}: {len(frames)} 格 {cell_w}x{cell_h}（畫 {cell_w // scale}x{cell_h // scale} 放大 {scale} 倍）")


if __name__ == "__main__":
    for effect in EFFECTS:
        build(effect)
