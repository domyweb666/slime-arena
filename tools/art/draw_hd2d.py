# HD-2D 版素材（多米 2026-12-17：「像素風的看起來很糟糕，顏色得改掉，不用任天堂顏色了」「能不能畫出 HD-2D 的感覺」）。
# 還是像素畫，但顏色自由：每種材質一條 6～9 階的色帶（暗部偏冷、亮部偏暖），兩階之間用有序抖色過渡，
# 光一律從左上來。全部用程式一格一格畫；放大用最近鄰，尺寸跟卡通版一樣。
# 輸出到 assets/hd2d/<跟卡通版同一個相對路徑>，總覽在 素材原圖/HD2D素材總覽.png。
# 用法：python tools/art/draw_hd2d.py
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from art_lib import (Canvas, circle, ellipse, fbm, line, outline_of, polygon, ramp_pick, rect, ring, save,
                     sphere_light, value_noise)
from PIL import Image, ImageDraw

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "hd2d")
made = []

# ── 色帶（暗 → 亮）──────────────────────────────
STONE = ["1c1f2b", "2a2e3d", "3b4052", "50566a", "686d7f", "838696", "a3a3ab", "c4c0b8"]
MOSS = ["1b2410", "2a3716", "3d4c1c", "546424", "6d7c2c", "8a9637", "a9ae4b", "c9c66a", "e2dc93"]
DIRT = ["241812", "38251b", "4f3424", "684631", "835a3d", "9e714c", "ba8c60"]
WATER = ["08111e", "0d1b2e", "142a44", "1c3a5a", "264e73", "3a678e", "6a97b8", "bfe0ec"]
WOOD = ["22150f", "3a2418", "553522", "704a2f", "8c613f", "a87b52"]
PINE = ["0b1714", "112420", "19332b", "234536", "2f5a41", "43704c", "5f8a58", "86a86a"]
GOLD = ["3d2a10", "64451a", "8e6526", "b98c36", "dbb255", "f2d687", "fff2c4"]
RED = ["2e0c12", "4f141b", "792226", "a33730", "c9573f", "e2836a", "f4b39a"]
PURP = ["150f24", "221838", "33254f", "47376b", "5e4b8a", "7d69aa", "a894cc"]
BLUE = ["0f1e36", "183257", "22497c", "2f64a2", "4a86c4", "7cb0dd", "bfe0f2"]
PINK = ["3a1030", "5e1a4a", "8a2a6a", "b4428c", "d66aac", "eea0cc", "fad2e6"]
ORANGE = ["3a170c", "632811", "8f3e16", "bb5a1e", "de7d2c", "f2a452", "fbcf8a"]
CYAN = ["0c2530", "124055", "1a6077", "2a84a0", "48a9c4", "7fcde0", "c4eef5"]
GREEN = ["12301a", "1d4f29", "2b7438", "3e9a48", "5cbd5c", "8bd77a", "c3eea6"]
YELLOW = ["3d2c0c", "6b4d12", "9c7318", "c99b22", "e8be3c", "f6db78", "fff4c0"]
GREY = ["1e1e24", "33333c", "4c4c56", "676772", "85858f", "a7a7ae", "cbcbd0", "efeff2"]
INK = "16121c"   # 描邊、表情用的深色（不用純黑）
WHITE = "fbf8f0"


def out(cv, rel, scale, opaque=False):
    save(cv, os.path.join(OUT, rel), scale, opaque)
    made.append((rel, cv))


def paint_lit(cv, pts, ramp, cx, cy, r, lo=0.12, hi=0.95, dither=True, light=(-0.55, -0.65, 0.52)):
    """把一塊形狀當半顆球打光上色。"""
    for x, y in pts:
        v = lo + (hi - lo) * sphere_light(x, y, cx, cy, r, light)
        cv.set(x, y, ramp_pick(ramp, v, x, y, dither))


def ink_outline(cv, color=INK, diagonal=False):
    pts = cv.mask()
    for p in outline_of(pts, diagonal):
        cv.set(*p, color)


def edge_dist(pts, maxd=6):
    """每個點離形狀邊緣幾格（最多 maxd）。"""
    d = {}
    frontier = {p for p in pts if any(q not in pts for q in ((p[0] + 1, p[1]), (p[0] - 1, p[1]), (p[0], p[1] + 1), (p[0], p[1] - 1)))}
    for p in frontier:
        d[p] = 1
    k = 1
    while frontier and k < maxd:
        k += 1
        nxt = set()
        for x, y in frontier:
            for q in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if q in pts and q not in d:
                    d[q] = k
                    nxt.add(q)
        frontier = nxt
    for p in pts:
        d.setdefault(p, maxd)
    return d


def bevel_shade(cv, pts, ramp, base, depth=0.25, maxd=4, noise=None, dither=True):
    """平面物件的立體感：左上緣亮、右下緣暗，離邊越遠越接近 base。"""
    dist = edge_dist(pts, maxd)
    for x, y in pts:
        dtl = min(dist.get((x - 1, y - 1), 0), maxd)
        dbr = min(dist.get((x + 1, y + 1), 0), maxd)
        v = base + depth * (dbr - dtl) / maxd
        if noise:
            v += noise(x, y)
        cv.set(x, y, ramp_pick(ramp, v, x, y, dither))


# ═══ 場地 ═══════════════════════════════════════
def wrap_cells(size, n, seed):
    rng = random.Random(seed)
    pts = [(rng.uniform(0, size), rng.uniform(0, size)) for _ in range(n)]
    owner, border = {}, {}
    for y in range(size):
        for x in range(size):
            best, second, bi = 1e9, 1e9, -1
            for i, (px, py) in enumerate(pts):
                dx = abs(x + 0.5 - px)
                dx = min(dx, size - dx)
                dy = abs(y + 0.5 - py)
                dy = min(dy, size - dy)
                d = math.sqrt(dx * dx + dy * dy)
                if d < best:
                    best, second, bi = d, best, i
                elif d < second:
                    second = d
            owner[(x, y)] = bi
            border[(x, y)] = second - best
    return owner, border


def floor():
    """場內地板（128 → 512，一張 4x4 公尺，可無縫）：藍灰卵石步道，石縫長青苔。
    多米 2026-12-17：卵石跟史萊姆比起來偏大 → 46 顆改 120 顆（一顆約 0.37 公尺）。"""
    s = 128
    cv = Canvas(s, s)
    owner, border = wrap_cells(s, 120, 21)
    moss_n = fbm(s, 5)
    grain = fbm(s, 9, ((16, 0.5), (32, 0.5)))
    rng = random.Random(4)
    tone = [rng.uniform(0.36, 0.58) for _ in range(120)]
    for y in range(s):
        for x in range(s):
            b = border[(x, y)]
            m = moss_n[y][x]
            if b < 1.0:
                if m > 0.58:
                    cv.set(x, y, ramp_pick(MOSS, 0.15 + (m - 0.5) * 1.1 + grain[y][x] * 0.15, x, y))
                else:
                    cv.set(x, y, ramp_pick(STONE, 0.04 + grain[y][x] * 0.1, x, y))
                continue
            lit = border[((x + 1) % s, (y + 1) % s)] - border[((x - 1) % s, (y - 1) % s)]
            v = tone[owner[(x, y)]] + 0.15 * max(-1.0, min(1.0, lit)) + 0.07 * min(b / 3, 1) + 0.16 * (grain[y][x] - 0.5)
            if m > 0.66 and b < 2.2:
                cv.set(x, y, ramp_pick(MOSS, 0.3 + (m - 0.6) * 1.2 + 0.15 * max(-1, min(1, lit)), x, y))
            else:
                cv.set(x, y, ramp_pick(STONE, v, x, y))
    out(cv, "tiles/floor.png", 4, opaque=True)


def floor_outside():
    """牆外的深水（128 → 512，可無縫）：暗藍，有起伏的波紋與零星反光。"""
    s = 128
    cv = Canvas(s, s)
    n = fbm(s, 31)
    rng = random.Random(8)
    for y in range(s):
        for x in range(s):
            w = math.sin((y / s) * 2 * math.pi * 10 + math.sin(x / s * 2 * math.pi * 3) * 1.4 + n[y][x] * 4)
            v = 0.12 + n[y][x] * 0.28 + (0.18 if w > 0.86 else 0) + (0.06 if w > 0.6 else 0)
            cv.set(x, y, ramp_pick(WATER, v, x, y))
    for _ in range(60):
        x, y = rng.randrange(s), rng.randrange(s)
        cv.set(x, y, WATER[6])
        if rng.random() < 0.3:
            cv.set((x + 1) % s, y, WATER[7])
    out(cv, "tiles/floor_outside.png", 4, opaque=True)


def stone_blocks(cv, y0, y1, block_w, block_h, noise, seed):
    """一面石塊牆：交錯排的長方石，每塊左上亮右下暗，縫是深色。"""
    rng = random.Random(seed)
    tones = {}
    for y in range(y0, y1):
        row = (y - y0) // block_h
        off = (block_w // 2) * (row % 2)
        for x in range(cv.w):
            bx = ((x + off) % cv.w) // block_w
            lx = (x + off) % block_w
            ly = (y - y0) % block_h
            if lx == 0 or ly == block_h - 1:
                cv.set(x, y, ramp_pick(STONE, 0.05 + noise(x, y) * 0.08, x, y))
                continue
            key = (row, bx)
            if key not in tones:
                tones[key] = rng.uniform(0.38, 0.6)
            v = tones[key] + 0.16 * (noise(x, y) - 0.5)
            if lx == 1 or ly == 0:
                v += 0.18
            elif lx == block_w - 1 or ly == block_h - 2:
                v -= 0.16
            cv.set(x, y, ramp_pick(STONE, v, x, y))


def moss_cap(cv, depth_max, noise, top_y=0):
    """牆頂垂下來的一層青苔，下緣參差、往下滴。"""
    for x in range(cv.w):
        d = int(4 + noise(x, 0) * depth_max)
        for y in range(top_y, top_y + d):
            v = 0.85 - 0.55 * (y - top_y) / max(d, 1)
            cv.set(x, y, ramp_pick(MOSS, v, x, y))
        cv.set(x, top_y + d, MOSS[1])


def wall_side():
    """圍牆側面（256x50 → 1024x200，左右無縫）：最上面一條亮色壓頂石，下面淺色石塊、深色石縫，最底下陰影。
    多米 2026-12-17：圍牆在畫面上不太明顯 → 石塊整體調亮、壓頂石一條亮邊，跟深色地板和深色水面拉開。"""
    cv = Canvas(256, 50)
    n = fbm(256, 41, ((8, 0.6), (32, 0.4)))
    noise = lambda x, y: n[y % 256][x % 256]
    stone_blocks(cv, 6, 50, 32, 11, lambda x, y: noise(x, y) + 0.35, 3)
    for x in range(256):  # 壓頂石：亮、厚，邊緣一條暗線
        for y in range(6):
            v = (0.98, 0.92, 0.85, 0.78, 0.7, 0.2)[y]
            cv.set(x, y, ramp_pick(STONE, v + (noise(x, y) - 0.5) * 0.08, x, y))
        if x % 48 == 0:
            for y in range(5):
                cv.set(x, y, STONE[3])
    edge = value_noise(256, 16, 7)
    for x in range(256):  # 壓頂石下緣垂一點青苔
        d = int(edge[0][x] * 5)
        for y in range(6, 6 + d):
            cv.set(x, y, ramp_pick(MOSS, 0.7 - 0.12 * (y - 6), x, y))
    for y in range(45, 50):  # 貼地的陰影
        for x in range(256):
            cv.set(x, y, ramp_pick(STONE, 0.18 - 0.04 * (y - 45), x, y))
    out(cv, "tiles/wall_side.png", 4)


def wall_top():
    """圍牆頂面（256x42 → 1024x168，左右無縫）：淺色壓頂石板，兩邊一道亮緣一道暗縫，零星青苔。
    多米 2026-12-17：圍牆不明顯 → 從滿滿青苔改成淺色石板，從上面看才分得出牆和草。"""
    cv = Canvas(256, 42)
    n = fbm(256, 51)
    moss = value_noise(256, 12, 5)
    for y in range(42):
        for x in range(256):
            v = 0.8 + (n[y][x] - 0.5) * 0.18
            if x % 32 == 0:
                v = 0.3
            elif x % 32 == 1 or y in (3, 4):
                v = 0.97
            elif x % 32 == 31 or y in (37, 38):
                v = 0.55
            if y < 3 or y > 38:
                v = 0.22 if y in (0, 41) else 0.45
            cv.set(x, y, ramp_pick(STONE, v, x, y))
            if 6 < y < 36 and moss[y % 256][x] > 0.72 and (x * 5 + y * 3) % 4:
                cv.set(x, y, ramp_pick(MOSS, 0.45 + (moss[y % 256][x] - 0.72), x, y))
    out(cv, "tiles/wall_top.png", 4)


def post():
    """角落石柱的表面（128 → 512）：大石塊，上緣青苔，中間一塊刻紋金飾。"""
    cv = Canvas(128, 128)
    n = fbm(128, 61, ((8, 0.6), (16, 0.4)))
    stone_blocks(cv, 0, 128, 64, 21, lambda x, y: n[y % 128][x % 128], 9)
    edge = value_noise(128, 8, 3)
    moss_cap(cv, 10, lambda x, y: edge[0][x])
    plate = rect(40, 44, 48, 48)
    bevel_shade(cv, plate, GOLD, 0.5, 0.35, 4)
    inner = rect(46, 50, 36, 36)
    bevel_shade(cv, inner, RED, 0.35, -0.25, 3)
    emblem = polygon([(64, 54), (78, 68), (64, 82), (50, 68)])
    bevel_shade(cv, emblem, GOLD, 0.6, 0.35, 3)
    for p in outline_of(plate):
        cv.set(*p, STONE[0])
    out(cv, "tiles/post.png", 4, opaque=True)


# ═══ 草叢 ═══════════════════════════════════════
def jagged(size, cx, cy, r, amp, seed, lobes=17):
    rng = random.Random(seed)
    ph = [rng.uniform(0, 6.28) for _ in range(3)]
    pts = set()
    for y in range(size):
        for x in range(size):
            a = math.atan2(y + 0.5 - cy, x + 0.5 - cx)
            rr = r + amp * (math.sin(a * lobes + ph[0]) * 0.5 + math.sin(a * 9 + ph[1]) * 0.3 + math.sin(a * 23 + ph[2]) * 0.2)
            if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= rr:
                pts.add((x, y))
    return pts


def grass_base():
    """俯視的圓形草皮（128 → 512，直徑約等於圖寬）：橄欖綠，一撮撮葉尖往左上受光，邊緣暗。"""
    s = 128
    cv = Canvas(s, s)
    disc = jagged(s, 64, 64, 59, 3.2, 1)
    n = fbm(s, 71)
    dist = edge_dist(disc, 10)
    for x, y in disc:
        v = 0.3 + (n[y][x] - 0.5) * 0.4 - 0.18 * (1 - dist[(x, y)] / 10)
        cv.set(x, y, ramp_pick(MOSS, v, x, y))
    rng = random.Random(5)
    for _ in range(900):  # 一撮撮葉子：短短往上的葉片，尖端亮
        x, y = rng.randrange(4, 124), rng.randrange(4, 124)
        if (x, y) not in disc or dist[(x, y)] < 2:
            continue
        h = rng.randrange(2, 5)
        lean = rng.choice((-1, 0, 0, 1))
        base_v = 0.35 + n[y][x] * 0.35
        for k in range(h):
            px, py = x + (lean if k == h - 1 else 0), y - k
            cv.set(px, py, ramp_pick(MOSS, base_v + 0.12 * k, px, py))
        cv.set(x, y + 1, MOSS[1])
    out(cv, "env/grass_base.png", 4)


def grass_flat():
    """被壓平的草皮：同一個圓，草橫躺、暗一階，夾一點枯草色。"""
    s = 128
    cv = Canvas(s, s)
    disc = jagged(s, 64, 64, 59, 3.2, 1)
    n = fbm(s, 72)
    for x, y in disc:
        cv.set(x, y, ramp_pick(MOSS, 0.15 + (n[y][x] - 0.5) * 0.3, x, y))
    rng = random.Random(9)
    for _ in range(420):
        x, y = rng.randrange(4, 124), rng.randrange(4, 124)
        ln = rng.randrange(3, 8)
        dx = rng.choice((1, -1))
        if not all((x + dx * i, y) in disc for i in range(ln)):
            continue
        dry = rng.random() < 0.15
        for i in range(ln):
            v = 0.25 + 0.3 * i / ln
            cv.set(x + dx * i, y, ramp_pick(DIRT if dry else MOSS, v + (0.3 if dry else 0), x + dx * i, y))
    out(cv, "env/grass_flat.png", 4)


def tuft(seed, n_blades, h_min, h_max, spread, rel):
    """一撮草的側面（64 → 512，底貼下緣、左右置中）：後排暗、前排亮，葉片從根部暗到葉尖亮。"""
    s = 64
    cv = Canvas(s, s)
    rng = random.Random(seed)
    blades = []
    for _ in range(n_blades):
        bx = 32 + rng.gauss(0, spread)
        h = rng.uniform(h_min, h_max)
        lean = rng.uniform(-10, 10) + (bx - 32) * 0.7
        blades.append((rng.random(), bx, h, lean, rng.uniform(2.2, 3.6)))
    blades.sort()
    for depth, bx, h, lean, w0 in blades:
        steps = int(h * 2.5)
        for k in range(steps + 1):
            t = k / steps
            x = bx + lean * t * t
            y = 63.5 - h * t
            wdt = w0 * (1 - t) + 0.5
            for dx in range(-3, 4):
                px = int(math.floor(x)) + dx
                if abs(px + 0.5 - x) <= wdt / 2:
                    side = (px + 0.5 - x) / max(wdt, 0.6)  # 左邊受光
                    v = 0.12 + depth * 0.35 + t * 0.45 - side * 0.12
                    cv.set(px, int(y), ramp_pick(MOSS, v, px, int(y)))
    for x in range(s):
        if cv.get(x, 63):
            cv.set(x, 63, MOSS[0])
    out(cv, rel, 8)


# ═══ 地面點綴（32 → 256，平貼在地上）══════════════
def deco_rock():
    cv = Canvas(32, 32)
    a = ellipse(14, 17, 9, 7) | ellipse(11, 14, 6, 5)
    paint_lit(cv, a, STONE, 12, 14, 9, 0.15, 0.85)
    for x, y in a:
        if y < 13 and (x + y) % 3:
            cv.set(x, y, ramp_pick(MOSS, 0.55, x, y))
    b = ellipse(25, 23, 3.5, 2.6)
    paint_lit(cv, b, STONE, 25, 22, 3.5, 0.15, 0.8)
    ink_outline(cv, STONE[0])
    out(cv, "env/floor_deco_1.png", 8)


def deco_crack():
    cv = Canvas(32, 32)
    segs = [(4, 6, 12, 14), (12, 14, 10, 22), (12, 14, 22, 16), (22, 16, 28, 24), (10, 22, 6, 28), (22, 16, 24, 9)]
    for x0, y0, x1, y1 in segs:
        cv.paint(line(x0, y0, x1, y1, 1.6), STONE[0])
    for x0, y0, x1, y1 in segs:  # 縫的下緣一道亮邊
        cv.paint({(x, y + 1) for x, y in line(x0, y0, x1, y1) if not cv.get(x, y + 1)}, STONE[5])
    out(cv, "env/floor_deco_2.png", 8)


def deco_flower():
    cv = Canvas(32, 32)
    rng = random.Random(2)
    for _ in range(9):  # 小葉子
        x, y = rng.randrange(6, 26), rng.randrange(8, 28)
        cv.paint(ellipse(x, y, 2.4, 1.2), MOSS[3])
        cv.set(x - 1, y - 1, MOSS[5])
    for cx, cy, petal, core in ((11, 12, YELLOW, ORANGE), (20, 17, ["c9c1d6", "e6e0ee", WHITE], YELLOW), (13, 22, PINK[3:], YELLOW)):
        for k in range(5):
            a = k / 5 * 6.283 - 1.57
            p = circle(cx + math.cos(a) * 2.2, cy + math.sin(a) * 2.2, 1.5)
            for x, y in p:
                cv.set(x, y, ramp_pick(petal, 0.4 + 0.5 * (1 if (x - cx + y - cy) < 0 else 0), x, y))
        cv.set(cx, cy, core[3])
        cv.set(cx - 1, cy, core[4])
    out(cv, "env/floor_deco_3.png", 8)


def deco_leaves():
    cv = Canvas(32, 32)
    for (x0, y0, x1, y1), ramp in (((4, 20, 16, 8), ORANGE), ((14, 28, 27, 18), YELLOW), ((6, 27, 12, 21), RED)):
        leaf = set()
        for t in range(21):
            tt = t / 20
            leaf |= circle(x0 + (x1 - x0) * tt, y0 + (y1 - y0) * tt, 0.6 + 3.6 * math.sin(math.pi * tt) ** 0.8)
        for x, y in leaf:
            side = (x - x0) * (y1 - y0) - (y - y0) * (x1 - x0)
            cv.set(x, y, ramp_pick(ramp, 0.65 if side < 0 else 0.42, x, y))
        cv.paint(line(x0, y0, x1, y1), ramp[1])
    out(cv, "env/floor_deco_4.png", 8)


def deco_pebbles():
    cv = Canvas(32, 32)
    for cx, cy, rx, ry in ((10, 12, 4.5, 3.4), (21, 17, 3.4, 2.6), (12, 23, 2.8, 2.2), (24, 9, 2, 1.6)):
        paint_lit(cv, ellipse(cx, cy, rx, ry), DIRT, cx, cy, max(rx, ry), 0.3, 0.98)
    ink_outline(cv, DIRT[0])
    out(cv, "env/floor_deco_5.png", 8)


def deco_dry_grass():
    cv = Canvas(32, 32)
    rng = random.Random(6)
    for _ in range(14):
        bx = 16 + rng.gauss(0, 3)
        tx, ty = bx + rng.uniform(-9, 9), rng.uniform(4, 12)
        for x, y in line(bx, 28, tx, ty):
            t = (28 - y) / 24
            cv.set(x, y, ramp_pick(YELLOW, 0.3 + t * 0.55, x, y))
    for x in range(10, 23):
        cv.set(x, 28, DIRT[2])
    out(cv, "env/floor_deco_6.png", 8)


# ═══ 場外裝飾（64 → 512，底貼下緣）═══════════════
def prop_tree():
    """針葉樹：四層三角樹冠，左邊受光，樹幹露一截。"""
    cv = Canvas(64, 64)
    trunk = rect(29, 50, 6, 14)
    for x, y in trunk:
        cv.set(x, y, ramp_pick(WOOD, 0.75 if x < 31 else 0.3, x, y))
    rng = random.Random(3)
    for tier, (top, bot, half) in enumerate(((2, 20, 9), (10, 32, 15), (20, 44, 21), (30, 55, 27))):
        tri = set()
        for y in range(top, bot):
            t = (y - top) / (bot - top)
            w = half * t + 1
            jag = rng.choice((0, 0, 1, -1)) if y == bot - 1 else 0
            for x in range(int(32 - w) - jag, int(32 + w) + 1 + jag):
                tri.add((x, y))
        for y in range(bot - 1, bot + 1):  # 下緣參差的針葉
            for x in range(int(32 - half), int(32 + half) + 1, 3):
                tri.add((x, y + 1))
        for x, y in tri:
            dx = (x + 0.5 - 32) / half
            v = 0.62 - 0.45 * dx - 0.25 * (y - top) / (bot - top) + 0.18 * (1 if (x * 3 + y * 5) % 7 == 0 else 0)
            cv.set(x, y, ramp_pick(PINE, v, x, y))
    ink_outline(cv, PINE[0])
    out(cv, "env/prop_tree.png", 8)


def prop_boulder():
    """長青苔的大石頭。"""
    cv = Canvas(64, 64)
    rock = ellipse(30, 44, 25, 17) | ellipse(21, 38, 15, 15) | ellipse(46, 50, 13, 11)
    rock = {p for p in rock if p[1] <= 62}
    paint_lit(cv, rock, STONE, 26, 38, 26, 0.12, 0.9)
    n = value_noise(64, 8, 4)
    for x, y in rock:
        if y < 34 + n[y][x] * 8 and (x, y - 3) not in rock or y < 26 + n[y][x] * 10:
            cv.set(x, y, ramp_pick(MOSS, 0.4 + sphere_light(x, y, 26, 38, 26) * 0.5, x, y))
    for x in range(64):
        if cv.get(x, 62):
            cv.set(x, 62, STONE[0])
    ink_outline(cv, STONE[0])
    out(cv, "env/prop_boulder.png", 8)


def crystal(cv, cx, base_y, w, h, lean, ramp):
    top = (cx + lean, base_y - h)
    pts = polygon([(cx - w, base_y), (cx - w + lean * 0.8, base_y - h + w * 1.6), top,
                   (cx + w + lean * 0.8, base_y - h + w * 1.6), (cx + w, base_y)])
    for x, y in pts:
        mid = cx + lean * (base_y - y) / h
        v = 0.85 if x < mid - 0.5 else (0.5 if x < mid + w * 0.5 else 0.25)
        if y < base_y - h + w * 1.6 + 1:
            v += 0.1
        cv.set(x, y, ramp_pick(ramp, v, x, y))
    return pts


def prop_crystal():
    cv = Canvas(64, 64)
    crystal(cv, 18, 58, 6, 28, -6, PINK)
    crystal(cv, 45, 58, 6, 30, 6, CYAN)
    crystal(cv, 31, 58, 8, 48, 0, CYAN)
    rocks = (ellipse(18, 60, 13, 4.5) | ellipse(44, 60, 14, 4.5) | ellipse(31, 61, 10, 3.5))
    paint_lit(cv, {p for p in rocks if p[1] <= 62}, STONE, 31, 58, 16, 0.15, 0.7)
    ink_outline(cv, PURP[0])
    out(cv, "env/prop_crystal.png", 8)


# ═══ 圖案（程式畫，任意大小）════════════════════════
def sym_bolt(s):
    k = s / 10
    return polygon([(6.5 * k, 0), (1.5 * k, 5.6 * k), (4.6 * k, 5.6 * k), (3 * k, 10 * k),
                    (8.6 * k, 3.9 * k), (5.4 * k, 3.9 * k), (7.6 * k, 0)])


def sym_double(s):
    k = s / 10
    w = max(1.6, 1.7 * k)
    return line(0.8 * k, 6.2 * k, 6.4 * k, 0.6 * k, w) | line(3.6 * k, 9.4 * k, 9.2 * k, 3.8 * k, w)


def sym_shock(s):
    k = s / 10
    pts = ring(5 * k, 6.6 * k, 4.9 * k, 4.9 * k - max(1.2, 1.2 * k))
    pts = {(x, y) for x, y in pts if abs(y + 0.5 - 6.6 * k) <= 2.6 * k}
    pts |= ellipse(5 * k, 6.6 * k, 1.4 * k, 0.9 * k)
    for cx in (2.2 * k, 7.8 * k):
        r = max(1, round(1.2 * k))
        cy = 1.8 * k
        pts |= line(cx - r, cy, cx + r, cy, 1.4) | line(cx, cy - r, cx, cy + r, 1.4)
    return pts


def sym_skull(s):
    k = s / 10
    head = ellipse(5 * k, 4.2 * k, 4.6 * k, 4.2 * k) | rect(round(2.4 * k), round(6 * k), round(5.2 * k), round(2.6 * k))
    holes = ellipse(3.1 * k, 4.6 * k, 1.25 * k, 1.35 * k) | ellipse(6.9 * k, 4.6 * k, 1.25 * k, 1.35 * k)
    holes |= ellipse(5 * k, 6.7 * k, 0.5 * k, 0.6 * k)
    teeth = {(x, round(8.6 * k) - 1) for x in range(round(2.4 * k), round(7.6 * k)) if (x - round(2.4 * k)) % max(2, round(k)) == 0}
    return head - holes - teeth


def sym_chain(s):
    k = s / 10
    t = max(1.1, 1.3 * k)
    return ring(3.3 * k, 3.6 * k, 3.2 * k, 3.2 * k - t) | ring(6.7 * k, 6.4 * k, 3.2 * k, 3.2 * k - t)


def sym_shield(s):
    k = s / 12
    return polygon([(1 * k, 1.5 * k), (6 * k, 0), (11 * k, 1.5 * k), (10.5 * k, 7 * k), (6 * k, 12 * k), (1.5 * k, 7 * k)])


def sym_spring(s):
    k = s / 12
    pts = rect(round(1 * k), 0, round(10 * k), max(2, round(1.2 * k))) | rect(round(1 * k), round(12 * k) - max(2, round(1.2 * k)), round(10 * k), max(2, round(1.2 * k)))
    ys = [1.6 * k + i * (12 * k - 3.6 * k) / 4 for i in range(5)]
    for i in range(4):
        x0, x1 = (1.8 * k, 9.6 * k) if i % 2 == 0 else (9.6 * k, 1.8 * k)
        pts |= line(x0, ys[i], x1, ys[i + 1], max(1.4, 1.1 * k))
    return pts


def sym_puddle(s):
    k = s / 12
    pts = ellipse(6 * k, 8.5 * k, 6 * k, 3.2 * k) | ellipse(3.5 * k, 7 * k, 2.6 * k, 2 * k)
    return pts | circle(8.5 * k, 3.6 * k, 1.8 * k) | circle(5 * k, 2 * k, 1.2 * k)


def sym_quake(s):
    k = s / 12
    c = (6 * k, 7.5 * k)
    pts = set()
    for ang, ln in ((-160, 5.6), (-20, 5.6), (90, 4.2), (200, 3.6), (-90, 3.2), (30, 4.0)):
        a = math.radians(ang)
        mid = (c[0] + math.cos(a + 0.35) * ln * 0.5 * k, c[1] + math.sin(a + 0.35) * ln * 0.5 * k)
        end = (c[0] + math.cos(a) * ln * k, c[1] + math.sin(a) * ln * k)
        pts |= line(c[0], c[1], mid[0], mid[1], max(1.6, 1.2 * k)) | line(mid[0], mid[1], end[0], end[1], max(1.2, 0.8 * k))
    pts |= rect(round(1.5 * k), round(1 * k), max(2, round(1.2 * k)), max(2, round(1.2 * k)))
    pts |= rect(round(9 * k), round(0.5 * k), max(2, round(1.2 * k)), max(2, round(1.2 * k)))
    return pts


def sym_grow(s):
    k = s / 12
    dome = set()
    for y in range(round(12 * k)):
        for x in range(round(12 * k)):
            u = (x + 0.5 - 6 * k) / (3.6 * k)
            top = 4 * k + 3.2 * k * (u * u) ** 1.3
            if abs(u) <= 1 and top <= y + 0.5 <= 9 * k:
                dome.add((x, y))
    eyes = ellipse(4.8 * k, 6.6 * k, 0.5 * k, 0.7 * k) | ellipse(7.2 * k, 6.6 * k, 0.5 * k, 0.7 * k)
    arrows = set()
    a = max(2, round(2.2 * k))
    t = max(1.2, 0.9 * k)
    for sx in (0, 1):
        for sy in (0, 1):
            cx = 0 if sx == 0 else 12 * k - 1
            cy = 0 if sy == 0 else 12 * k - 1
            dx = 1 if sx == 0 else -1
            dy = 1 if sy == 0 else -1
            arrows |= line(cx, cy, cx + dx * a, cy, t) | line(cx, cy, cx, cy + dy * a, t) | line(cx, cy, cx + dx * a * 0.9, cy + dy * a * 0.9, t)
    return (dome - eyes) | arrows


def centered(sym, s, cx, cy):
    pts = sym(s)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    ox = round(cx - (min(xs) + max(xs) + 1) / 2)
    oy = round(cy - (min(ys) + max(ys) + 1) / 2)
    return {(x + ox, y + oy) for x, y in pts}


def emboss(cv, pts, ramp, outline=INK, shadow=True, lo=0.35, hi=0.95):
    """金屬／浮雕圖案：上亮下暗的漸層，左上緣再亮一點，外面一圈深色、右下落影。"""
    ys = [p[1] for p in pts]
    y0, y1 = min(ys), max(ys)
    if shadow:
        for x, y in pts:
            for q in ((x + 1, y + 1), (x + 2, y + 2)):
                if q not in pts:
                    cv.set(*q, outline)
    if outline:
        for p in outline_of(pts, True):
            cv.set(*p, outline)
    for x, y in pts:
        v = hi - (hi - lo) * (y - y0) / max(1, y1 - y0)
        if (x - 1, y - 1) not in pts:
            v += 0.2
        elif (x + 1, y + 1) not in pts:
            v -= 0.2
        cv.set(x, y, ramp_pick(ramp, v, x, y))


# ═══ 撿的東西 ═══════════════════════════════════
BOOKS = {
    "book_instant": (sym_bolt, BLUE),
    "book_double": (sym_double, ORANGE),
    "book_shock": (sym_shock, PURP),
    "book_lethal": (sym_skull, RED),
    "book_chain": (sym_chain, PINK),
}


def book_cover(name, sym, ramp):
    """皮革書封（64x96 → 512x768）：皮紋、金框、四角金飾、中間燙金大圖案。"""
    cv = Canvas(64, 96)
    n = fbm(96, 81 + len(name), ((12, 0.5), (24, 0.5)))
    whole = rect(0, 0, 64, 96)
    bevel_shade(cv, whole, ramp, 0.45, 0.3, 5, noise=lambda x, y: (n[y][x] - 0.5) * 0.18)
    frame = rect(5, 5, 54, 86) - rect(7, 7, 50, 82)
    bevel_shade(cv, frame, GOLD, 0.6, 0.4, 1)
    for cx, cy in ((3, 3), (51, 3), (3, 83), (51, 83)):
        corner = polygon([(cx, cy), (cx + 10, cy), (cx + 10, cy + 3), (cx + 3, cy + 10), (cx, cy + 10)])
        if cx > 30:
            corner = {(2 * cx + 10 - 1 - x, y) for x, y in corner}
        if cy > 50:
            corner = {(x, 2 * cy + 10 - 1 - y) for x, y in corner}
        emboss(cv, corner, GOLD, ramp[0], False)
    disc = circle(32, 47, 19)
    paint_lit(cv, disc, ramp, 32, 47, 19, 0.15, 0.55)
    for p in ring(32, 47, 20, 18.6):
        cv.set(*p, GOLD[4])
    emboss(cv, centered(sym, 26, 32, 47), GOLD, ramp[0])
    for p in outline_of(whole):
        pass
    cv.paint(rect(0, 0, 64, 1) | rect(0, 95, 64, 1) | rect(0, 0, 1, 96) | rect(63, 0, 1, 96), ramp[0])
    out(cv, f"props/{name}.png", 8, opaque=True)


def book_icon(name, sym, ramp):
    """左上已撿書欄的小書（32 → 128）：皮封面、右邊書頁、金色小圖案。"""
    cv = Canvas(32, 32)
    pages = rect(8, 5, 20, 25)
    for x, y in pages:
        cv.set(x, y, ramp_pick(["b9ad94", "ddd2b8", WHITE], 0.4 if (y % 2) else 0.8, x, y))
    cover = rect(4, 2, 21, 26)
    bevel_shade(cv, cover, ramp, 0.5, 0.35, 3)
    cv.paint(rect(4, 2, 3, 26), ramp[1])
    ink_outline(cv)
    emboss(cv, centered(sym, 13, 15.5, 15), GOLD, ramp[0], shadow=False)
    out(cv, f"ui/icon_{name}.png", 4)


def itembox():
    """問號箱的一面（64 → 512）：木箱、金屬包角與鉚釘，中間金色問號。"""
    cv = Canvas(64, 64)
    n = fbm(64, 91, ((8, 0.5), (32, 0.5)))
    for y in range(64):
        for x in range(64):
            plank = y // 16
            v = 0.45 + (n[y][x] - 0.5) * 0.3 + (0.12 if plank % 2 else 0) + (0.2 if y % 16 == 0 else 0) - (0.25 if y % 16 == 15 else 0)
            if (x * 3 + plank * 11) % 23 == 0:
                v -= 0.2
            cv.set(x, y, ramp_pick(WOOD, v, x, y))
    band = (rect(0, 0, 64, 6) | rect(0, 58, 64, 6) | rect(0, 0, 6, 64) | rect(58, 0, 6, 64))
    bevel_shade(cv, band, GOLD, 0.5, 0.35, 2)
    for cx, cy in ((3, 3), (60, 3), (3, 60), (60, 60), (32, 3), (32, 60), (3, 32), (60, 32)):
        paint_lit(cv, circle(cx, cy, 1.8), GREY, cx, cy, 1.8, 0.3, 1.0)
    q = """
    ..######..
    .########.
    ###....###
    ###....###
    .......###
    .....####.
    ....####..
    ....###...
    ....###...
    ..........
    ....###...
    ....###...
    """
    rows = [r.strip() for r in q.split("\n") if r.strip()]
    pts = set()
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch == "#":
                for dy in range(2):
                    for dx in range(2):
                        pts.add((22 + x * 2 + dx, 9 + y * 2 + dy + (2 if y >= 10 else 0)))
    emboss(cv, pts, YELLOW, INK)
    out(cv, "props/itembox.png", 8, opaque=True)


def mine():
    """黏液地雷（64 → 256，俯視）：一灘亮綠果凍、球形反光、幾顆泡泡。"""
    cv = Canvas(64, 64)
    blob = ellipse(32, 36, 24, 15) | ellipse(18, 30, 10, 8) | ellipse(46, 41, 12, 8) | ellipse(30, 51, 8, 5)
    paint_lit(cv, blob, GREEN, 28, 30, 26, 0.2, 0.95)
    for cx, cy, r in ((24, 30, 4.4), (40, 35, 3.2), (34, 24, 2.4), (16, 36, 2)):
        paint_lit(cv, circle(cx, cy, r), GREEN, cx, cy, r, 0.45, 1.0)
        cv.set(int(cx - r * 0.4), int(cy - r * 0.4), WHITE)
    ink_outline(cv, GREEN[0])
    out(cv, "props/mine.png", 4)


FACES = {
    "face_normal": """
    ................
    ................
    ................
    ................
    ...KK......KK...
    ..KWKK....KWKK..
    ..KKKK....KKKK..
    ..KKKK....KKKK..
    ...KK......KK...
    ................
    .....K....K.....
    ......KKKK......
    ................
    ................
    ................
    ................
    """,
    "face_aim": """
    ................
    ................
    ................
    ..K..........K..
    ...KK......KK...
    .....K....K.....
    ..KKKK....KKKK..
    ..KWKK....KWKK..
    ................
    ................
    .....KKKKKK.....
    ................
    ................
    ................
    ................
    ................
    """,
    "face_hurt": """
    ................
    ................
    ................
    ................
    ..K..........K..
    ...KK......KK...
    .....K....K.....
    ...KK......KK...
    ..K..........K..
    ................
    ....K..KK..K....
    .....KK..KK.....
    ................
    ................
    ................
    ................
    """,
    "face_dead": """
    ................
    ................
    ................
    ................
    ..K..K....K..K..
    ...KK......KK...
    ...KK......KK...
    ..K..K....K..K..
    ................
    ................
    .......KK.......
    ......K..K......
    .......KK.......
    ................
    ................
    ................
    """,
}


def faces():
    for name, g in FACES.items():
        cv = Canvas(16, 16)
        cv.grid(g, {"K": INK, "W": WHITE})
        out(cv, f"characters/{name}.png", 16)


# ═══ UI ════════════════════════════════════════
def badge(ramp, s=64):
    cv = Canvas(s, s)
    c = s / 2
    disc = circle(c, c, c - 3)
    paint_lit(cv, disc, ramp, c, c, c - 3, 0.2, 0.92)
    rim = ring(c, c, c - 1, c - 3.6)
    for x, y in rim:
        v = 0.85 if (x + y) < s else 0.35
        cv.set(x, y, ramp_pick(GOLD, v, x, y))
    for p in outline_of(cv.mask()):
        cv.set(*p, INK)
    return cv


ITEMS = {
    "item_shield": (sym_shield, BLUE, CYAN),
    "item_spring": (sym_spring, YELLOW, GREY),
    "item_mine": (sym_puddle, GREEN, GREEN),
    "item_quake": (sym_quake, ORANGE, DIRT),
    "item_grow": (sym_grow, PINK, GREY),
}


def item_icons():
    for name, (sym, ramp, ink) in ITEMS.items():
        cv = badge(ramp)
        pts = centered(sym, 34, 32, 32)
        emboss(cv, pts, ink, INK, lo=0.55, hi=1.0)
        out(cv, f"ui/{name}.png", 4)


def heart_pts(s, scale):
    pts = set()
    for y in range(s):
        for x in range(s):
            u, v = (x + 0.5 - s / 2) / scale, -(y + 0.5 - s * 0.53) / scale
            if (u * u + v * v - 1) ** 3 - u * u * v ** 3 <= 0:
                pts.add((x, y))
    return pts


def icon_heart():
    cv = Canvas(32, 32)
    pts = heart_pts(32, 13)
    paint_lit(cv, pts, RED, 13, 12, 15, 0.2, 1.0)
    cv.paint(ellipse(10, 10, 2.4, 1.6), RED[6])
    cv.set(9, 9, WHITE)
    ink_outline(cv)
    out(cv, "ui/icon_heart.png", 4)


def icon_kill():
    cv = Canvas(32, 32)
    for (x0, y0, x1, y1) in ((5, 5, 22, 22), (26, 5, 9, 22)):
        blade = line(x0, y0, x1, y1, 3.4)
        for x, y in blade:
            side = (x - x0) * (y1 - y0) - (y - y0) * (x1 - x0)
            cv.set(x, y, ramp_pick(GREY, 0.95 if side < 0 else 0.6, x, y))
    for (x0, y0, x1, y1), (hx, hy) in (((18, 26, 26, 18), (25, 25)), ((5, 18, 13, 26), (6, 25))):
        emboss(cv, line(x0, y0, x1, y1, 2.6), GOLD, None, False)
        emboss(cv, line(hx, hy, hx + (3 if hx > 15 else -3), hy + 3, 2.4), WOOD, None, False)
    ink_outline(cv)
    out(cv, "ui/icon_kill.png", 4)


def icon_out():
    cv = Canvas(32, 32)
    pts = centered(sym_skull, 24, 16, 16)
    emboss(cv, pts, GREY, INK, lo=0.45, hi=1.0)
    out(cv, "ui/icon_out.png", 4)


def icon_crown():
    cv = Canvas(32, 32)
    c = polygon([(3, 9), (10, 16), (16, 5), (22, 16), (29, 9), (27, 26), (5, 26)])
    emboss(cv, c, GOLD, INK, shadow=False, lo=0.35, hi=1.0)
    cv.paint(rect(6, 22, 20, 1), GOLD[1])
    for cx, cy, ramp in ((16, 19, RED), (10, 20, BLUE), (22, 20, BLUE)):
        paint_lit(cv, circle(cx, cy, 1.8), ramp, cx, cy, 1.8, 0.3, 1.0)
    for cx, cy in ((3, 8), (16, 4), (29, 8)):
        paint_lit(cv, circle(cx, cy, 1.6), GOLD, cx, cy, 1.6, 0.5, 1.0)
    out(cv, "ui/icon_crown.png", 4)


def icon_zone():
    cv = Canvas(32, 32)
    paint_lit(cv, circle(16, 16, 14), PINK, 16, 16, 14, 0.15, 0.85)
    excl = rect(14, 7, 4, 12) | rect(14, 21, 4, 4)
    emboss(cv, excl, GREY, INK, lo=0.8, hi=1.0)
    ink_outline(cv)
    out(cv, "ui/icon_zone.png", 4)


AVATARS = {
    "avatar_player": (GREEN, "happy"),
    "avatar_red": (RED, "angry"),
    "avatar_blue": (BLUE, "smug"),
    "avatar_yellow": (YELLOW, "open"),
}


def slime_dome(s):
    pts = set()
    for y in range(s):
        for x in range(s):
            u = (x + 0.5 - s / 2) / (s * 0.45)
            top = s * 0.18 + s * 0.6 * (u * u) ** 1.3
            if abs(u) <= 1 and top <= y + 0.5 <= s * 0.9:
                pts.add((x, y))
    return pts


def avatars():
    for name, (ramp, mood) in AVATARS.items():
        cv = Canvas(32, 32)
        dome = slime_dome(32)
        paint_lit(cv, dome, ramp, 13, 14, 17, 0.25, 1.0)
        cv.paint(ellipse(10, 11, 2.6, 1.8), ramp[6])
        cv.set(9, 10, WHITE)
        eyes = {
            "happy": rect(10, 16, 2, 4) | rect(20, 16, 2, 4),
            "angry": rect(10, 18, 3, 2) | rect(19, 18, 3, 2) | line(8, 14, 13, 17) | line(23, 14, 18, 17),
            "smug": rect(10, 18, 3, 2) | rect(19, 18, 3, 2),
            "open": rect(10, 16, 2, 4) | rect(20, 16, 2, 4),
        }[mood]
        mouth = {
            "happy": {(13, 22), (14, 23), (15, 23), (16, 23), (17, 23), (18, 22)},
            "angry": {(13, 24), (14, 23), (15, 23), (16, 23), (17, 23), (18, 24)},
            "smug": {(14, 23), (15, 23), (16, 23), (17, 22), (18, 22)},
            "open": rect(14, 22, 4, 3),
        }[mood]
        cv.paint(eyes | mouth, INK)
        if mood == "open":
            cv.paint(rect(15, 23, 2, 2), RED[4])
        ink_outline(cv)
        out(cv, f"ui/{name}.png", 8)


def item_slot():
    cv = Canvas(64, 64)
    for x, y in ring(32, 32, 31, 25.5):
        cv.set(x, y, ramp_pick(GREY, 0.3 + 0.6 * sphere_light(x, y, 32, 32, 31), x, y))
    ink_outline(cv)
    out(cv, "ui/item_slot.png", 4)


def stick_base():
    cv = Canvas(128, 128)
    for x, y in circle(64, 64, 58):
        cv.set(x, y, ramp_pick(GREY, 0.18 + 0.08 * sphere_light(x, y, 64, 64, 58), x, y))
    for x, y in ring(64, 64, 62, 56):
        cv.set(x, y, ramp_pick(GREY, 0.35 + 0.6 * sphere_light(x, y, 64, 64, 62), x, y))
    for a in range(4):
        ang = a * math.pi / 2
        cx, cy = 64 + math.cos(ang) * 44, 64 + math.sin(ang) * 44
        tri = polygon([(cx + math.cos(ang) * 6, cy + math.sin(ang) * 6),
                       (cx + math.cos(ang + 2.3) * 6, cy + math.sin(ang + 2.3) * 6),
                       (cx + math.cos(ang - 2.3) * 6, cy + math.sin(ang - 2.3) * 6)])
        cv.paint(tri, GREY[5])
    ink_outline(cv)
    out(cv, "ui/stick_base.png", 4)


def stick_knob():
    cv = Canvas(64, 64)
    paint_lit(cv, circle(32, 32, 29), GREY, 32, 32, 29, 0.3, 1.0)
    cv.paint(ellipse(22, 20, 6, 3.5), GREY[7])
    ink_outline(cv)
    out(cv, "ui/stick_knob.png", 4)


def banner():
    """擊殺橫幅底板（192x32 → 768x128）：深色緞帶，上下金邊；兩端裝飾在 27 格內（切邊 110 px），中間每一欄都一樣可拉長。"""
    cv = Canvas(192, 32)
    for y in range(6, 26):
        for x in range(8, 184):
            v = 0.62 - 0.4 * (y - 6) / 20
            cv.set(x, y, ramp_pick(PURP, v, x, y, dither=False))
    for x in range(8, 184):
        for y, v in ((5, 0.95), (6, 0.7), (25, 0.55), (26, 0.3)):
            cv.set(x, y, ramp_pick(GOLD, v, x, y, dither=False))
    for side in (0, 1):
        tip = polygon([(0, 16), (12, 2), (22, 2), (14, 16), (22, 30), (12, 30)])
        if side:
            tip = {(191 - x, y) for x, y in tip}
        emboss(cv, tip, GOLD, INK, shadow=False)
        gx = 16 if side == 0 else 175
        paint_lit(cv, circle(gx, 16, 3.4), RED, gx, 16, 3.4, 0.3, 1.0)
    ink_outline(cv)
    out(cv, "ui/banner.png", 4)


def result_panel():
    """結算面板（128 → 512）：金框寬 10 格以內（切邊 48 px = 12 格），中間深藍紫，邊條沿長邊每格一樣可拉伸。"""
    cv = Canvas(128, 128)
    for y in range(128):
        for x in range(128):
            cv.set(x, y, ramp_pick(PURP, 0.32, x, y, dither=False))
    for t, v in ((0, 0.2), (1, 0.95), (2, 0.8), (3, 0.65), (4, 0.5), (5, 0.35), (6, 0.2), (7, 0.08)):
        for i in range(t, 128 - t):
            cv.set(i, t, ramp_pick(GOLD, v + 0.05, i, t, False))
            cv.set(t, i, ramp_pick(GOLD, v, t, i, False))
            cv.set(i, 127 - t, ramp_pick(GOLD, v - 0.15, i, 127 - t, False))
            cv.set(127 - t, i, ramp_pick(GOLD, v - 0.1, 127 - t, i, False))
    for cx, cy in ((5, 5), (122, 5), (5, 122), (122, 122)):
        paint_lit(cv, circle(cx, cy, 4.6), GOLD, cx, cy, 4.6, 0.3, 1.0)
        paint_lit(cv, circle(cx, cy, 2), RED, cx, cy, 2, 0.3, 1.0)
    for p in rect(0, 0, 128, 1) | rect(0, 127, 128, 1) | rect(0, 0, 1, 128) | rect(127, 0, 1, 128):
        cv.set(*p, INK)
    out(cv, "ui/result_panel.png", 4)


def app_icon():
    """App 圖示（128 → 1024，不能透明）：黃昏森林前，綠史萊姆跳起來揮刀。"""
    s = 128
    cv = Canvas(s, s)
    sky = ["2b1b3a", "4a2b4f", "7a3e57", "b45a52", "e08a55", "f6be70"]
    for y in range(s):
        for x in range(s):
            cv.set(x, y, ramp_pick(sky, 1 - y / 90, x, y))
    rng = random.Random(4)
    for i in range(9):  # 遠景樹影
        bx = i * 16 + rng.randrange(-4, 4)
        h = rng.randrange(26, 44)
        for y in range(s - 30 - h, s - 20):
            w = (y - (s - 30 - h)) * 0.35
            for x in range(int(bx - w), int(bx + w) + 1):
                cv.set(x, y, PINE[1])
    ground = rect(0, 104, s, 24)
    n = fbm(s, 12)
    for x, y in ground:
        cv.set(x, y, ramp_pick(MOSS, 0.35 + (n[y][x] - 0.5) * 0.4 - (y - 104) / 60, x, y))
    # 刀
    blade = line(76, 84, 112, 116, 7)
    for x, y in blade:
        side = (x - 76) * 32 - (y - 84) * 36
        cv.set(x, y, ramp_pick(GREY, 0.98 if side < 0 else 0.62, x, y))
    emboss(cv, line(66, 90, 84, 72, 5), GOLD, INK, False)
    emboss(cv, line(70, 80, 62, 72, 4.5), WOOD, INK, False)
    # 史萊姆
    dome = set()
    for y in range(s):
        for x in range(s):
            u = (x + 0.5 - 56) / 44.0
            top = 20 + 58 * (u * u) ** 1.3
            if abs(u) <= 1 and top <= y + 0.5 <= 94:
                dome.add((x, y))
    for p in outline_of(dome, True):
        cv.set(*p, INK)
    paint_lit(cv, dome, GREEN, 46, 44, 46, 0.22, 1.0)
    cv.paint(ellipse(36, 36, 8, 5), GREEN[6])
    cv.paint(ellipse(33, 34, 3, 2), WHITE)
    cv.paint(rect(36, 54, 6, 10) | rect(66, 54, 6, 10) | line(32, 48, 44, 53, 2.4) | line(76, 48, 64, 53, 2.4), INK)
    cv.paint(rect(38, 55, 2, 3) | rect(68, 55, 2, 3), WHITE)
    cv.paint(line(46, 72, 56, 76, 2) | line(56, 76, 66, 72, 2), INK)
    for x, y in [(12, 20), (20, 12), (104, 18), (114, 30), (96, 8)]:
        cv.set(x, y, "fff2c4")
    out(cv, "app_icon.png", 8, opaque=True)


def preview():
    cell = 150
    cols = 8
    rows = (len(made) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cell, rows * (cell + 16)), (34, 32, 40, 255))
    d = ImageDraw.Draw(sheet)
    for i, (rel, cv) in enumerate(made):
        k = max(1, min(136 // cv.w, 136 // cv.h))
        im = cv.to_image(k)
        if im.width > 136 or im.height > 136:
            im.thumbnail((136, 136), Image.NEAREST)
        x, y = (i % cols) * cell, (i // cols) * (cell + 16)
        sheet.alpha_composite(im, (x + (cell - im.width) // 2, y + (cell - im.height) // 2))
        d.text((x + 4, y + cell), os.path.basename(rel), fill=(230, 230, 230, 255))
    path = os.path.join(ROOT, "素材原圖", "HD2D素材總覽.png")
    sheet.convert("RGB").save(path)
    print("總覽", path)


if __name__ == "__main__":
    floor(); floor_outside(); wall_side(); wall_top(); post()
    grass_base(); grass_flat()
    tuft(1, 26, 18, 30, 9, "env/grass_tuft_1.png")
    tuft(2, 22, 32, 54, 6, "env/grass_tuft_2.png")
    tuft(3, 26, 24, 40, 8, "env/grass_tuft_3.png")
    deco_rock(); deco_crack(); deco_flower(); deco_leaves(); deco_pebbles(); deco_dry_grass()
    prop_boulder(); prop_crystal(); prop_tree()
    for n, (s, c) in BOOKS.items():
        book_cover(n, s, c)
        book_icon(n, s, c)
    itembox(); mine(); faces()
    item_icons(); icon_heart(); icon_kill(); icon_out(); icon_crown(); icon_zone()
    avatars(); item_slot(); stick_base(); stick_knob(); banner(); result_panel(); app_icon()
    preview()
    print("輸出", len(made), "張")
