# 紅白機像素版素材（多米 2026-12-17：「變為像素化風看看」「顏色限定只能用圖1」「舊的要留著」）。
# 全部用程式一格一格畫，只用 pixel_lib.NES_PALETTE 的 54 色；放大用最近鄰，尺寸跟卡通版一樣，
# 程式裡用圖片寬高算大小的地方不用改。輸出到 assets/pixel/<跟卡通版同一個相對路徑>。
# 用法：python tools/art/draw_pixel.py   （另外輸出總覽 素材原圖/像素版素材總覽.png，那裡有 .gdignore，Godot 不匯入）
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from pixel_lib import (K, W, Canvas, bevel, circle, ellipse, line, outline, outline_of, polygon,
                       rect, ring, save, shadowed_symbol)
from PIL import Image, ImageDraw

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "pixel")
made = []  # (相對路徑, 原圖 Canvas, 放大倍數)


def out(cv, rel, scale, opaque=False):
    save(cv, os.path.join(OUT, rel), scale, opaque)
    made.append((rel, cv, scale))


# ── 色名（全部是色票裡的色）────────────────────────
GRY, LGR, LLG = "747474", "BCBCBC", "C4C4C4"
DRD, RED, DRED2 = "7C0800", "D82800", "A80010"
BRN, ORG, SKIN, DBRN = "C84C0C", "FC9838", "FCD8A8", "402C00"
OLV, YEL, LYEL = "887000", "F0BC3C", "FCE4A0"
DGRN, GRN, LGRN, MINT, PGRN = "005000", "00A800", "4CDC48", "58F898", "A8F0BC"
TEAL_D, TEAL, TEAL_M = "003C14", "009038", "008088"
NAVY, INDIGO, DBLU, BLU, LBLU, SKY, PBLU = "183C5C", "24188C", "0000A8", "0070EC", "5C94FC", "3CBCFC", "A8E4FC"
DPUR, PUR, LPUR, PPUR = "44009C", "8000F0", "CC88FC", "D4C8FC"
DMAG, MAG, PINK, PPINK = "8C0074", "BC00BC", "F478FC", "FCC4FC"
ROSE, PROSE, CRIM = "FC74B4", "FCC4D8", "E40058"
SALMON, PSALMON = "FC7460", "FCBCB0"
LIME, PLIME = "80D010", "E0FCA0"
CYAN, PCYAN = "00E8D8", "9CFCF0"


def wrap_voronoi(size, n, seed):
    rng = random.Random(seed)
    pts = [(rng.uniform(0, size), rng.uniform(0, size)) for _ in range(n)]
    owner, edge = {}, set()
    for y in range(size):
        for x in range(size):
            ds = []
            for i, (px, py) in enumerate(pts):
                dx = min(abs(x + 0.5 - px), size - abs(x + 0.5 - px))
                dy = min(abs(y + 0.5 - py), size - abs(y + 0.5 - py))
                ds.append((dx * dx + dy * dy, i))
            ds.sort()
            owner[(x, y)] = ds[0][1]
    for y in range(size):
        for x in range(size):
            for dx, dy in ((1, 0), (0, 1)):
                if owner[((x + dx) % size, (y + dy) % size)] != owner[(x, y)]:
                    edge.add((x, y))
    return owner, edge


# ═══ 場地 ═══════════════════════════════════════
def floor():
    """場內地板：64x64 一張鋪 4x4 公尺，可無縫。暗紅褐石板、深褐縫，左上緣零星亮一點；
    偏暗、對比低，史萊姆和攻擊圈才跳得出來（第一版用 C84C0C 太亮太橘）。"""
    s = 64
    cv = Canvas(s, s, DRD)
    owner, edge = wrap_voronoi(s, 7, 7)
    for p in edge:
        cv.set(*p, DBRN)
    rng = random.Random(3)
    for y in range(s):
        for x in range(s):
            if (x, y) in edge:
                continue
            up, left = ((x, (y - 1) % s) in edge), (((x - 1) % s, y) in edge)
            if (up or left) and rng.random() < 0.3:
                cv.set(x, y, BRN)
    for _ in range(40):  # 碎石點
        x, y = rng.randrange(s), rng.randrange(s)
        if (x, y) not in edge:
            cv.set(x, y, DBRN)
    out(cv, "tiles/floor.png", 8, opaque=True)


def floor_outside():
    """牆外的深水：比場內暗很多，幾道浪。"""
    s = 64
    cv = Canvas(s, s, NAVY)
    rng = random.Random(11)
    for _ in range(18):
        x, y = rng.randrange(s), rng.randrange(s)
        for i, dy in enumerate((1, 0, 0, 1)):
            cv.set((x + i) % s, (y + dy) % s, INDIGO)
    for _ in range(7):
        x, y = rng.randrange(s), rng.randrange(s)
        cv.set(x % s, y, BLU)
        cv.set((x + 1) % s, y, BLU)
    out(cv, "tiles/floor_outside.png", 8, opaque=True)


def bricks(cv, y0, rows, brick_h, brick_w, face, light, mortar, x_offset_odd):
    for r in range(rows):
        top = y0 + r * (brick_h + 1)
        for x in range(cv.w):
            cv.set(x, top + brick_h, mortar)
        off = x_offset_odd if r % 2 else 0
        for x in range(cv.w):
            for y in range(top, top + brick_h):
                cv.set(x, y, face)
            if (x + off) % brick_w == 0:
                for y in range(top, top + brick_h):
                    cv.set(x, y, mortar)
            elif (x + off) % brick_w == 1:
                for y in range(top, top + brick_h):
                    cv.set(x, y, light)
        for x in range(cv.w):
            if (x + off) % brick_w != 0:
                cv.set(x, top, light)


def wall_side():
    """圍牆側面：上面兩列金邊，三排灰石磚，最下兩列暗。128x25 → 1024x200，左右無縫。"""
    cv = Canvas(128, 25, LGR)
    for x in range(128):
        cv.set(x, 0, YEL)
        cv.set(x, 1, OLV)
    bricks(cv, 2, 3, 6, 16, LGR, W, GRY, 8)
    for x in range(128):
        cv.set(x, 23, GRY)
        cv.set(x, 24, K)
    out(cv, "tiles/wall_side.png", 8)


def wall_top():
    """圍牆頂面（從上往下看）：兩邊金邊，中間一塊塊石板。128x21 → 1024x168。"""
    cv = Canvas(128, 21, LGR)
    for x in range(128):
        cv.set(x, 0, OLV)
        cv.set(x, 1, YEL)
        cv.set(x, 19, YEL)
        cv.set(x, 20, OLV)
    for x in range(128):
        for y in range(2, 19):
            if x % 16 == 0:
                cv.set(x, y, GRY)
            elif x % 16 == 1 or y == 2:
                cv.set(x, y, W)
            elif y == 18:
                cv.set(x, y, GRY)
    out(cv, "tiles/wall_top.png", 8)


def post():
    """角落柱子表面：灰石磚、金框，中間一面紅旗與皇冠。"""
    cv = Canvas(64, 64, LGR)
    bricks(cv, 0, 9, 6, 16, LGR, W, GRY, 8)
    for i in range(64):
        for t, c in ((0, OLV), (1, YEL), (2, YEL)):
            cv.set(i, t, c)
            cv.set(i, 63 - t, c)
            cv.set(t, i, c)
            cv.set(63 - t, i, c)
    cv.paint(rect(0, 0, 64, 1) | rect(0, 63, 64, 1) | rect(0, 0, 1, 64) | rect(63, 0, 1, 64), OLV)
    # 旗子
    flag = rect(22, 12, 20, 34) | polygon([(22, 46), (42, 46), (32, 54)])
    for x, y in outline_of(flag, True):
        cv.set(x, y, K)
    bevel(cv, flag, RED, SALMON, DRED2)
    cv.paint(rect(20, 10, 24, 3), YEL)
    cv.paint(rect(20, 12, 24, 1), OLV)
    crown = """
    #...#...#
    ##.###.##
    #########
    #########
    .#######.
    """
    shadowed_symbol(cv, crown, 28, 22, YEL, OLV)
    cv.set(32, 25, RED)
    out(cv, "tiles/post.png", 8, opaque=True)


# ═══ 草叢 ═══════════════════════════════════════
def jagged_disc(cx, cy, r, amp, seed, lobes=13):
    rng = random.Random(seed)
    ph = [rng.uniform(0, 6.28) for _ in range(3)]
    pts = set()
    for y in range(64):
        for x in range(64):
            a = math.atan2(y + 0.5 - cy, x + 0.5 - cx)
            rr = r + amp * (math.sin(a * lobes + ph[0]) * 0.6 + math.sin(a * 7 + ph[1]) * 0.4)
            if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= rr:
                pts.add((x, y))
    return pts


def grass_base():
    """俯視的圓形草皮（直徑約等於圖寬）：深青綠底，一撮撮葉尖。避開玩家的亮綠。"""
    cv = Canvas(64, 64)
    disc = jagged_disc(32, 32, 29.5, 1.6, 1)
    cv.paint(disc, TEAL)
    for p in outline_of(disc):
        pass
    rng = random.Random(5)
    for _ in range(95):  # 一撮撮葉子：V 形，暗色底、亮色尖
        x, y = rng.randrange(6, 58), rng.randrange(6, 58)
        if (x, y) not in disc or (x, y + 2) not in disc:
            continue
        cv.set(x, y + 1, TEAL_D)
        cv.set(x - 1, y, TEAL_D)
        cv.set(x + 1, y, TEAL_D)
        cv.set(x, y, MINT if rng.random() < 0.25 else TEAL_M)
    edge = {p for p in disc if any(q not in disc for q in ((p[0] + 1, p[1]), (p[0] - 1, p[1]), (p[0], p[1] + 1), (p[0], p[1] - 1)))}
    cv.paint(edge, TEAL_D)
    out(cv, "env/grass_base.png", 8)


def grass_flat():
    """被壓平的草皮：同一個圓，暗一階，橫躺的草紋與幾段斷草。"""
    cv = Canvas(64, 64)
    disc = jagged_disc(32, 32, 29.5, 1.6, 1)
    cv.paint(disc, TEAL_D)
    rng = random.Random(9)
    for _ in range(80):
        x, y = rng.randrange(4, 60), rng.randrange(4, 60)
        n = rng.randrange(3, 6)
        dx = rng.choice((1, -1))
        if all((x + dx * i, y) in disc for i in range(n)):
            for i in range(n):
                cv.set(x + dx * i, y, TEAL if i < n - 1 else TEAL_M)
    for _ in range(9):
        x, y = rng.randrange(8, 56), rng.randrange(8, 56)
        if (x, y) in disc:
            cv.set(x, y, OLV)
            cv.set(x + 1, y, OLV)
    out(cv, "env/grass_flat.png", 8)


def tuft(seed, n_blades, h_min, h_max, spread, rel):
    """一撮草的側面（32x32，底貼下緣、左右置中）：葉片由下往上變細，後排暗、前排亮。"""
    cv = Canvas(32, 32)
    rng = random.Random(seed)
    blades = []
    for i in range(n_blades):
        bx = 16 + rng.uniform(-spread, spread)
        h = rng.uniform(h_min, h_max)
        lean = rng.uniform(-6, 6) + (bx - 16) * 0.6
        blades.append((rng.random(), bx, h, lean))
    blades.sort()
    for depth, bx, h, lean in blades:
        body, tip = (TEAL_D, TEAL) if depth < 0.45 else (TEAL, MINT)
        steps = int(h * 2)
        for s in range(steps + 1):
            t = s / steps
            x = bx + lean * t * t
            y = 31.5 - h * t
            wdt = 2.6 * (1 - t) + 0.6
            for dx in range(-2, 3):
                if abs(dx + 0.5 - (x - math.floor(x))) <= wdt / 2 + 0.01:
                    c = tip if t > 0.72 else body
                    cv.set(int(math.floor(x)) + dx, int(y), c)
    # 底部一條深色，讓草撮站在地上
    for x in range(32):
        if cv.get(x, 31):
            cv.set(x, 31, TEAL_D)
    out(cv, rel, 16)


# ═══ 地面點綴（16x16 → 256）══════════════════════
def deco_rock():
    cv = Canvas(16, 16)
    a = ellipse(7, 9, 5.5, 4) | ellipse(5.5, 7.5, 3.5, 3)
    bevel(cv, a, GRY, LGR, "000000")
    b = ellipse(13, 12, 2, 1.6)
    bevel(cv, b, GRY, LGR, GRY)
    out(cv, "env/floor_deco_1.png", 16)


def deco_crack():
    cv = Canvas(16, 16)
    pts = line(2, 3, 6, 7) | line(6, 7, 5, 11) | line(6, 7, 11, 8) | line(11, 8, 14, 12) | line(5, 11, 3, 14)
    cv.paint(pts, DRD)
    out(cv, "env/floor_deco_2.png", 16)


def deco_flower():
    cv = Canvas(16, 16)
    cv.paint(ellipse(4, 12, 2.6, 1.4) | ellipse(12, 12, 2.6, 1.4), TEAL)
    for ang in range(5):
        a = ang / 5 * 6.283 - 1.57
        cv.paint(circle(8 + math.cos(a) * 3.2, 8 + math.sin(a) * 3.2, 2.1), ROSE)
    cv.paint(circle(8, 8, 1.6), YEL)
    cv.set(7, 7, W)
    outline(cv, MAG)
    out(cv, "env/floor_deco_3.png", 16)


def deco_leaves():
    cv = Canvas(16, 16)
    for (x0, y0, x1, y1) in ((2, 10, 9, 4), (7, 14, 14, 9)):
        leaf = set()
        for t in range(11):
            tt = t / 10
            cx, cy = x0 + (x1 - x0) * tt, y0 + (y1 - y0) * tt
            leaf |= circle(cx, cy, 0.6 + 2.2 * math.sin(math.pi * tt))
        cv.paint(leaf, YEL)
        cv.paint(line(x0, y0, x1, y1), OLV)
    out(cv, "env/floor_deco_4.png", 16)


def deco_pebbles():
    cv = Canvas(16, 16)
    for cx, cy, rx, ry in ((5, 6, 2.6, 2), (11, 9, 2, 1.6), (6, 12, 1.6, 1.3)):
        bevel(cv, ellipse(cx, cy, rx, ry), SKIN, W, ORG)
    out(cv, "env/floor_deco_5.png", 16)


def deco_dry_grass():
    cv = Canvas(16, 16)
    for bx, tx, ty in ((7, 2, 3), (8, 6, 1), (8, 10, 2), (9, 14, 4), (8, 4, 6), (8, 12, 6)):
        cv.paint(line(bx, 14, tx, ty), YEL)
    cv.paint(rect(5, 14, 7, 1), OLV)
    cv.paint({(6, 13), (10, 13)}, OLV)
    out(cv, "env/floor_deco_6.png", 16)


# ═══ 場外裝飾（32x32 → 512，底貼下緣）══════════════
def prop_boulder():
    cv = Canvas(32, 32)
    rock = ellipse(15, 21, 12, 9) | ellipse(10, 19, 8, 8) | ellipse(23, 25, 7, 6)
    rock = {p for p in rock if p[1] <= 30}
    bevel(cv, rock, GRY, LGR, "000000")
    for x, y in rock:
        if y < 17 and (x, y - 1) not in rock or (y < 16 and x < 21):
            cv.set(x, y, TEAL)
    for x, y in rock:
        if (x, y - 1) not in rock and y < 18:
            cv.set(x, y, CYAN)
    cv.paint({(8, 22), (9, 23), (17, 26), (18, 26), (24, 23)}, "000000")
    outline(cv)
    out(cv, "env/prop_boulder.png", 16)


def crystal(cv, cx, base_y, w, h, lean, cols):
    base, light, dark = cols
    top = (cx + lean, base_y - h)
    pts = polygon([(cx - w, base_y), (cx - w + lean * 0.8, base_y - h + w), top,
                   (cx + w + lean * 0.8, base_y - h + w), (cx + w, base_y)])
    for x, y in pts:
        cv.set(x, y, light if x < cx + lean * (base_y - y) / h else base)
    for x, y in pts:
        if (x + 1, y) not in pts:
            cv.set(x, y, dark)
    return pts


def prop_crystal():
    cv = Canvas(32, 32)
    blue = (SKY, PBLU, BLU)
    pink = (PINK, PPINK, MAG)
    shapes = set()
    shapes |= crystal(cv, 9, 29, 3, 14, -3, pink)
    shapes |= crystal(cv, 22, 29, 3, 15, 3, blue)
    shapes |= crystal(cv, 15, 29, 4, 24, 0, blue)
    rocks = ellipse(9, 30, 6, 2.4) | ellipse(22, 30, 7, 2.4)
    bevel(cv, {p for p in rocks if p[1] <= 30}, GRY, LGR, GRY)
    outline(cv)
    out(cv, "env/prop_crystal.png", 16)


def prop_tree():
    cv = Canvas(32, 32)
    trunk = polygon([(13, 31), (19, 31), (18, 18), (17, 12), (15, 12), (14, 18)])
    branches = (line(16, 14, 9, 6, 2.2) | line(10, 7, 6, 6, 1.4) | line(16, 13, 23, 5, 2.2) |
                line(22, 6, 26, 3, 1.4) | line(17, 18, 25, 14, 1.8) | line(15, 20, 8, 16, 1.6) |
                line(16, 12, 16, 3, 1.8))
    wood = trunk | branches
    bevel(cv, wood, BRN, ORG, DRD)
    cv.paint(ellipse(16, 31, 6, 1.2), DRD)
    outline(cv)
    out(cv, "env/prop_tree.png", 16)


# ═══ 撿的東西 ═══════════════════════════════════
# ── 圖案（程式畫，任意大小 s 都畫得出來）──────────────
def sym_bolt(s):
    k = s / 10
    return polygon([(6.5 * k, 0), (1.5 * k, 5.6 * k), (4.6 * k, 5.6 * k), (3 * k, 10 * k),
                    (8.6 * k, 3.9 * k), (5.4 * k, 3.9 * k), (7.6 * k, 0)])


def sym_double(s):
    k = s / 10
    w = max(1.6, 1.9 * k)
    return line(0.8 * k, 6.2 * k, 6.4 * k, 0.6 * k, w) | line(3.6 * k, 9.4 * k, 9.2 * k, 3.8 * k, w)


def sym_shock(s):
    k = s / 10
    pts = ring(5 * k, 6.6 * k, 4.9 * k, 4.9 * k - max(1.2, 1.3 * k))
    pts = {(x, y) for x, y in pts if abs(y + 0.5 - 6.6 * k) <= 2.6 * k}  # 壓扁成地上的一圈
    pts |= ellipse(5 * k, 6.6 * k, 1.4 * k, 0.9 * k)
    for cx in (2.2 * k, 7.8 * k):  # 兩顆暈眩星星
        r = max(1, round(1.2 * k))
        cy = 1.8 * k
        pts |= line(cx - r, cy, cx + r, cy) | line(cx, cy - r, cx, cy + r)
    return pts


def sym_skull(s):
    k = s / 10
    head = ellipse(5 * k, 4.2 * k, 4.6 * k, 4.2 * k) | rect(round(2.4 * k), round(6 * k), round(5.2 * k), round(2.6 * k))
    holes = ellipse(3.1 * k, 4.6 * k, 1.25 * k, 1.35 * k) | ellipse(6.9 * k, 4.6 * k, 1.25 * k, 1.35 * k)
    holes |= {(round(5 * k - 0.5), round(6.6 * k))}
    teeth = {(x, round(8.6 * k) - 1) for x in range(round(2.4 * k), round(7.6 * k)) if (x - round(2.4 * k)) % 2 == 1}
    return head - holes - teeth


def sym_chain(s):
    k = s / 10
    t = max(1.1, 1.3 * k)
    a = ring(3.3 * k, 3.6 * k, 3.2 * k, 3.2 * k - t)
    b = ring(6.7 * k, 6.4 * k, 3.2 * k, 3.2 * k - t)
    return a | b


def sym_question():
    return {(x, y) for y, r in enumerate(""".####.
##..##
....##
...##.
..##..
..##..
......
..##..""".split()) for x, ch in enumerate(r) if ch == "#"}


BOOKS = {
    "book_instant": (sym_bolt, (SKY, PBLU, BLU)),
    "book_double": (sym_double, (ORG, SKIN, BRN)),
    "book_shock": (sym_shock, (LPUR, PPUR, PUR)),
    "book_lethal": (sym_skull, (RED, SALMON, DRED2)),
    "book_chain": (sym_chain, (PINK, PPINK, MAG)),
}


def place(pts, ox, oy):
    return {(x + ox, y + oy) for x, y in pts}


def stamp(cv, pts, color=W, shadow=K, outline_color=None):
    """圖案上色：可選整圈描邊，右下各偏一格的影子，再填本色。"""
    if outline_color:
        for p in outline_of(pts, diagonal=True):
            cv.set(*p, outline_color)
    if shadow:
        for x, y in pts:
            if (x + 1, y + 1) not in pts:
                cv.set(x + 1, y + 1, shadow)
    cv.paint(pts, color)


def centered(sym, s, cx, cy):
    pts = sym(s)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    ox = round(cx - (min(xs) + max(xs) + 1) / 2)
    oy = round(cy - (min(ys) + max(ys) + 1) / 2)
    return place(pts, ox, oy)


def book_cover(name, sym, cols):
    """書的正面封面（32x48 → 512x768）：主色、亮暗邊、金角、中間白色大圖案。"""
    base, light, dark = cols
    cv = Canvas(32, 48, base)
    bevel(cv, rect(0, 0, 32, 48), base, light, dark, 2, 2)
    cv.paint(rect(0, 0, 32, 1) | rect(0, 47, 32, 1) | rect(0, 0, 1, 48) | rect(31, 0, 1, 48), K)
    for cx, cy in ((1, 1), (27, 1), (1, 43), (27, 43)):
        cv.paint(rect(cx, cy, 4, 4), YEL)
        cv.set(cx + 3 if cx > 10 else cx, cy + 3 if cy > 10 else cy, OLV)
    stamp(cv, centered(sym, 24, 16, 24), W, K, outline_color=dark)
    out(cv, f"props/{name}.png", 16, opaque=True)


def book_icon(name, sym, cols):
    """左上已撿書欄的小書（16x16 → 128）：封面＋右邊書頁＋小圖案。"""
    base, light, dark = cols
    cv = Canvas(16, 16)
    bevel(cv, rect(2, 1, 11, 14), base, light, dark)
    cv.paint(rect(13, 2, 1, 13), W)
    cv.paint(rect(3, 15, 11, 1), W)
    outline(cv)
    stamp(cv, centered(sym, 7, 7.5, 8), W, None)
    out(cv, f"ui/icon_{name}.png", 8)


def itembox():
    """問號箱的一面（16x16 → 512）：金黃方塊、四角鉚釘、白問號黑影。"""
    cv = Canvas(16, 16, YEL)
    bevel(cv, rect(0, 0, 16, 16), YEL, LYEL, OLV, 1, 1)
    cv.paint(rect(0, 15, 16, 1) | rect(15, 0, 1, 16), BRN)
    cv.paint(rect(0, 0, 16, 1) | rect(0, 0, 1, 16), BRN)
    for p in ((2, 2), (13, 2), (2, 13), (13, 13)):
        cv.set(*p, BRN)
    q = """
    .####.
    ##..##
    ....##
    ...##.
    ..##..
    ..##..
    ......
    ..##..
    """
    shadowed_symbol(cv, q, 5, 4, W, K)
    out(cv, "props/itembox.png", 32, opaque=True)


def mine():
    """黏液地雷（俯視 32x32 → 256）：亮綠一灘、幾顆泡泡。"""
    cv = Canvas(32, 32)
    blob = ellipse(16, 18, 12, 8) | ellipse(9, 15, 5, 4) | ellipse(23, 21, 6, 4) | ellipse(15, 26, 4, 2.5)
    bevel(cv, blob, LGRN, PLIME, GRN)
    for cx, cy, r in ((12, 15, 2.2), (20, 18, 1.6), (17, 12, 1.2)):
        b = circle(cx, cy, r)
        bevel(cv, b, LIME, W, GRN)
    outline(cv, DGRN)
    out(cv, "props/mine.png", 8)


# ═══ 史萊姆表情（16x16 → 256，只有黑與白）════════════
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
        cv.grid(g, {"K": K, "W": W})
        out(cv, f"characters/{name}.png", 16)


# ═══ UI ════════════════════════════════════════
def badge(cols, r=15):
    base, light, dark = cols
    cv = Canvas(32, 32)
    disc = circle(16, 16, r)
    bevel(cv, disc, base, light, dark, 2, 2)
    outline(cv)
    return cv


def sym_shield(s):
    k = s / 12
    return polygon([(1 * k, 1.5 * k), (6 * k, 0), (11 * k, 1.5 * k), (10.5 * k, 7 * k), (6 * k, 12 * k), (1.5 * k, 7 * k)])


def sym_spring(s):
    """側面看的彈簧：上下兩塊板，中間來回四折的鋼線。"""
    k = s / 12
    pts = rect(round(1 * k), 0, round(10 * k), 2) | rect(round(1 * k), round(12 * k) - 2, round(10 * k), 2)
    ys = [2 + i * (12 * k - 4.5) / 4 for i in range(5)]
    for i in range(4):
        x0, x1 = (1.8 * k, 9.6 * k) if i % 2 == 0 else (9.6 * k, 1.8 * k)
        pts |= line(x0, ys[i], x1, ys[i + 1], 1.4)
    return pts


def sym_puddle(s):
    k = s / 12
    pts = ellipse(6 * k, 8.5 * k, 6 * k, 3.2 * k) | ellipse(3.5 * k, 7 * k, 2.6 * k, 2 * k)
    bubbles = circle(8.5 * k, 3.6 * k, 1.8 * k) | circle(5 * k, 2 * k, 1.2 * k)
    return pts | bubbles


def sym_quake(s):
    """震地：從中間往外裂開的裂縫，加三顆噴起來的碎石。"""
    k = s / 12
    c = (6 * k, 7.5 * k)
    pts = set()
    for ang, ln in ((-160, 5.6), (-20, 5.6), (90, 4.2), (200, 3.6), (-90, 3.2), (30, 4.0)):
        a = math.radians(ang)
        mid = (c[0] + math.cos(a + 0.35) * ln * 0.5 * k, c[1] + math.sin(a + 0.35) * ln * 0.5 * k)
        end = (c[0] + math.cos(a) * ln * k, c[1] + math.sin(a) * ln * k)
        pts |= line(c[0], c[1], mid[0], mid[1], 1.6) | line(mid[0], mid[1], end[0], end[1], 1.2)
    pts |= rect(round(1.5 * k), round(1 * k), 2, 2) | rect(round(9 * k), round(0.5 * k), 2, 2)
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
    eyes = {(round(4.8 * k), round(6.6 * k)), (round(7.2 * k) - 1, round(6.6 * k))}
    arrows = set()
    for sx, sy in ((0, 0), (1, 0), (0, 1), (1, 1)):
        cx = 0 if sx == 0 else round(12 * k) - 1
        cy = 0 if sy == 0 else round(12 * k) - 1
        dx = 1 if sx == 0 else -1
        dy = 1 if sy == 0 else -1
        arrows |= {(cx, cy), (cx + dx, cy), (cx + 2 * dx, cy), (cx, cy + dy), (cx, cy + 2 * dy), (cx + dx, cy + dy)}
    return (dome - eyes) | arrows


ITEMS = {
    "item_shield": (sym_shield, (SKY, PBLU, BLU), PBLU),
    "item_spring": (sym_spring, (YEL, LYEL, OLV), LGR),
    "item_mine": (sym_puddle, (LGRN, PLIME, GRN), LIME),
    "item_quake": (sym_quake, (ORG, SKIN, BRN), W),
    "item_grow": (sym_grow, (PINK, PPINK, MAG), W),
}


def item_icons():
    for name, (sym, cols, ink) in ITEMS.items():
        cv = badge(cols)
        pts = centered(sym, 17, 16, 16)
        stamp(cv, pts, ink, K, outline_color=K)
        if name == "item_shield":  # 盾面左半亮一點
            xs = sorted({x for x, _ in pts})
            mid = xs[len(xs) // 2]
            cv.paint({(x, y) for x, y in pts if x < mid}, W)
        out(cv, f"ui/{name}.png", 8)


def icon_heart():
    cv = Canvas(16, 16)
    pts = set()
    for y in range(16):
        for x in range(16):
            u, v = (x + 0.5 - 8) / 6.6, -(y + 0.5 - 8.4) / 6.6
            if (u * u + v * v - 1) ** 3 - u * u * v ** 3 <= 0:
                pts.add((x, y))
    bevel(cv, pts, RED, SALMON, DRED2)
    cv.paint({(4, 4), (5, 4), (4, 5)}, W)
    outline(cv)
    out(cv, "ui/icon_heart.png", 8)


def icon_kill():
    cv = Canvas(16, 16)
    blade1 = line(3, 3, 11, 11, 2)
    blade2 = line(12, 3, 4, 11, 2)
    cv.paint(blade1 | blade2, LLG)
    cv.paint(line(3, 3, 10, 10) | line(12, 3, 5, 10), W)
    for g in (line(9, 12, 13, 8), line(2, 8, 6, 12)):
        cv.paint(g, YEL)
    cv.paint({(13, 13), (12, 12), (2, 13), (3, 12)}, BRN)
    outline(cv)
    out(cv, "ui/icon_kill.png", 8)


def icon_out():
    cv = Canvas(16, 16)
    skull = ellipse(8, 7, 6, 5.6) | rect(4, 10, 8, 4)
    bevel(cv, skull, LGR, W, GRY)
    cv.paint(rect(5, 7, 2, 3) | rect(9, 7, 2, 3), K)
    cv.paint({(8, 10), (7, 11), (8, 11)} - {(7, 10)}, GRY)
    cv.paint({(6, 13), (8, 13), (10, 13)}, GRY)
    outline(cv)
    out(cv, "ui/icon_out.png", 8)


def icon_crown():
    cv = Canvas(16, 16)
    c = polygon([(1.5, 5), (5, 8.5), (8, 3), (11, 8.5), (14.5, 5), (13.5, 13), (2.5, 13)])
    bevel(cv, c, YEL, LYEL, OLV)
    cv.paint(rect(3, 11, 10, 1), OLV)
    cv.paint({(7, 8), (8, 8), (7, 9), (8, 9)}, RED)
    for p in ((1, 4), (8, 2), (14, 4)):
        cv.set(*p, LYEL)
    outline(cv)
    out(cv, "ui/icon_crown.png", 8)


def icon_zone():
    cv = Canvas(16, 16)
    bevel(cv, circle(8, 8, 7), MAG, PINK, DMAG)
    excl = """
    ##
    ##
    ##
    ##
    ..
    ##
    """
    shadowed_symbol(cv, excl, 7, 4, W, K)
    outline(cv)
    out(cv, "ui/icon_zone.png", 8)


AVATARS = {
    "avatar_player": ((LGRN, PGRN, GRN), "happy"),
    "avatar_red": ((SALMON, PSALMON, RED), "angry"),
    "avatar_blue": ((LBLU, PBLU, BLU), "smug"),
    "avatar_yellow": ((YEL, LYEL, BRN), "open"),
}


def slime_dome():
    pts = set()
    for y in range(16):
        for x in range(16):
            u = (x + 0.5 - 8) / 7.0
            top = 3.0 + 9.0 * (u * u) ** 1.3
            if abs(u) <= 1 and top <= y + 0.5 <= 14.2:
                pts.add((x, y))
    return pts


def avatars():
    for name, (cols, mood) in AVATARS.items():
        cv = Canvas(16, 16)
        dome = slime_dome()
        bevel(cv, dome, *cols)
        cv.paint({(4, 5), (5, 4)}, W)
        eyes = {
            "happy": [(5, 8), (5, 9), (10, 8), (10, 9)],
            "angry": [(5, 9), (6, 9), (9, 9), (10, 9), (4, 7), (5, 8), (11, 7), (10, 8)],
            "smug": [(5, 9), (6, 9), (9, 9), (10, 9)],
            "open": [(5, 8), (5, 9), (10, 8), (10, 9)],
        }[mood]
        mouth = {
            "happy": [(6, 11), (7, 12), (8, 12), (9, 11)],
            "angry": [(6, 12), (7, 11), (8, 11), (9, 12)],
            "smug": [(7, 12), (8, 12), (9, 11)],
            "open": [(7, 11), (8, 11), (7, 12), (8, 12)],
        }[mood]
        cv.paint(eyes + mouth, K)
        if mood == "open":
            cv.set(7, 12, RED)
            cv.set(8, 12, RED)
        outline(cv)
        out(cv, f"ui/{name}.png", 16)


def item_slot():
    cv = Canvas(32, 32)
    bevel(cv, ring(16, 16, 15.5, 12), LGR, W, GRY)
    outline(cv)
    out(cv, "ui/item_slot.png", 8)


def stick_base():
    cv = Canvas(64, 64)
    cv.paint(circle(32, 32, 29), GRY)
    bevel(cv, ring(32, 32, 31, 27), LGR, W, GRY)
    cv.paint(ring(32, 32, 27, 26), LLG)
    for a in range(4):  # 四個方向的小三角
        ang = a * math.pi / 2
        cx, cy = 32 + math.cos(ang) * 21, 32 + math.sin(ang) * 21
        tri = polygon([(cx + math.cos(ang) * 3, cy + math.sin(ang) * 3),
                       (cx + math.cos(ang + 2.2) * 3, cy + math.sin(ang + 2.2) * 3),
                       (cx + math.cos(ang - 2.2) * 3, cy + math.sin(ang - 2.2) * 3)])
        cv.paint(tri, LGR)
    outline(cv)
    out(cv, "ui/stick_base.png", 8)


def stick_knob():
    cv = Canvas(32, 32)
    bevel(cv, circle(16, 16, 14), LGR, W, GRY, 2, 2)
    cv.paint(ellipse(11, 10, 3, 2), W)
    outline(cv)
    out(cv, "ui/stick_knob.png", 8)


def banner():
    """擊殺橫幅底板（96x16 → 768x128）：兩端 12 格以內有造型，中間純色可拉長（切邊 110 px）。"""
    cv = Canvas(96, 16)
    bar = rect(4, 3, 88, 10)
    bevel(cv, bar, DPUR, PUR, INDIGO)
    cv.paint(rect(4, 3, 88, 1), YEL)
    cv.paint(rect(4, 12, 88, 1), YEL)
    for x0, dirn in ((0, 1), (95, -1)):
        tip = polygon([(x0 + dirn * 0.5 + (0 if dirn > 0 else 1), 8), (x0 + dirn * 6 + (0 if dirn > 0 else 1), 1.5),
                       (x0 + dirn * 6 + (0 if dirn > 0 else 1), 14.5)])
        cv.paint(tip, YEL)
        star_x = x0 + dirn * 8 - (1 if dirn < 0 else 0)
        cv.paint({(star_x, 6), (star_x - 1, 8), (star_x, 8), (star_x + 1, 8), (star_x, 7), (star_x, 9), (star_x, 10)}, LYEL)
    outline(cv)
    out(cv, "ui/banner.png", 8)


def result_panel():
    """結算面板（64x64 → 512）：邊框寬 5 格以內，中間純色可拉伸（切邊 48 px = 6 格）。"""
    cv = Canvas(64, 64, INDIGO)
    frame = rect(0, 0, 64, 64) - rect(4, 4, 56, 56)
    bevel(cv, frame, PUR, LPUR, DPUR)
    cv.paint(rect(4, 4, 56, 1) | rect(4, 4, 1, 56), DPUR)
    for cx, cy in ((0, 0), (59, 0), (0, 59), (59, 59)):
        cv.paint(rect(cx, cy, 5, 5), YEL)
        cv.paint(rect(cx + 1, cy + 1, 3, 3), LYEL)
        cv.set(cx + 2, cy + 2, OLV)
    out(cv, "ui/result_panel.png", 8)


def app_icon():
    """App 圖示（32x32 → 1024，不能透明）：放射底、綠史萊姆跳起來揮刀。"""
    cv = Canvas(32, 32, ORG)
    for y in range(32):
        for x in range(32):
            a = math.atan2(y - 16, x - 16)
            if int((a + math.pi) / (2 * math.pi) * 12) % 2 == 0:
                cv.set(x, y, YEL)
    # 刀
    blade = line(19, 23, 28, 30, 2.4)
    cv.paint(blade, LLG)
    cv.paint(line(20, 23, 28, 29), W)
    cv.paint(line(16, 23, 21, 19, 1.6), BRN)
    # 史萊姆
    dome = set()
    for y in range(32):
        for x in range(32):
            u = (x + 0.5 - 14) / 11.0
            top = 5.0 + 15.0 * (u * u) ** 1.3
            if abs(u) <= 1 and top <= y + 0.5 <= 24:
                dome.add((x, y))
    for p in outline_of(dome, True):
        cv.set(*p, K)
    bevel(cv, dome, LGRN, PGRN, GRN, 1, 2)
    cv.paint({(7, 9), (8, 8), (9, 8), (7, 10)}, W)
    cv.paint(rect(8, 13, 2, 3) | rect(17, 13, 2, 3) | {(7, 12), (8, 12), (19, 12), (18, 12)}, K)
    cv.paint({(11, 18), (12, 19), (13, 19), (14, 19), (15, 18)}, K)
    for x, y in [(3, 26), (5, 28), (24, 6), (26, 4), (28, 8)]:
        cv.set(x, y, W)
    out(cv, "app_icon.png", 32, opaque=True)


def preview():
    cell = 140
    cols = 8
    rows = (len(made) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cell, rows * (cell + 16)), (40, 40, 48, 255))
    d = ImageDraw.Draw(sheet)
    for i, (rel, cv, _) in enumerate(made):
        k = max(1, min(128 // cv.w, 128 // cv.h))
        im = cv.to_image(k)
        x, y = (i % cols) * cell, (i // cols) * (cell + 16)
        sheet.alpha_composite(im, (x + (cell - im.width) // 2, y + (cell - im.height) // 2))
        d.text((x + 4, y + cell), os.path.basename(rel), fill=(230, 230, 230, 255))
    path = os.path.join(ROOT, "素材原圖", "像素版素材總覽.png")
    sheet.convert("RGB").save(path)
    print("總覽", path)


if __name__ == "__main__":
    floor(); floor_outside(); wall_side(); wall_top(); post()
    grass_base(); grass_flat()
    tuft(1, 9, 10, 16, 8, "env/grass_tuft_1.png")
    tuft(2, 8, 18, 28, 4, "env/grass_tuft_2.png")
    tuft(3, 10, 13, 21, 6, "env/grass_tuft_3.png")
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
