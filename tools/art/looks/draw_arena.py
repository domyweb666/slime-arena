# 三個整體風格（night 水燈夜、wood 木版畫、gummy 果凍玩具）的場地圖：地板、水紋、岸邊浪花、水面上的東西、氣氛層。
# 直接用設計稿的產圖程式（.uiux/風格與結算-2026-12-24/battle.py）配「正上方」的假鏡頭畫，
# 線條粗細、圓角、顏色跟稿子一致；用本機 Chrome（playwright）截成圖。
#
# 輸出（assets/looks/<風格>/）：
#   tiles/floor.png        2048，剛好蓋滿 16x16 公尺的場地（shaders/floor_tiles.gdshader 的 floor_pattern）。
#   tiles/water_lines.png  2048 灰階，一張蓋 20x20 公尺、左右上下都可接：水紋的濃淡（顏色、漸層在 look_water.gdshader）。
#   tiles/water_shore.png  2048 灰階，蓋場地中心 22x22 公尺：石基外面那圈浪花的濃淡。
#   env/decor.png          1024，2x2 格的水面小東西（水燈、荷葉、魚、浪花捲…），每格多大寫在 CELLS，
#                          scripts/art/look_arena.gd 的 cell_meters 要跟這裡一致。
#   env/overlay.png        氣氛層：night 暗角、gummy 左上陽光（拉滿整個畫面）；wood 紙紋（256，可接，平鋪）。
#
# 鏡頭俯角 55 度，地上的前後方向在畫面上只有 sin55 = 0.819 倍長。所以貼地的圖先照「畫面上的比例」畫，
# 再直向拉長回正方形；放到場上被鏡頭壓扁，剛好變回稿子的粗細。
#
# 遊戲在線性色彩混半透明，稿子（瀏覽器）在 sRGB 混，同樣的不透明度看起來不一樣：
# decor.png 的不透明度照各風格的水面底色換算過（match_blend），疊在水面上才會跟稿子一樣。
#
# 用法：python tools/art/looks/draw_arena.py [night|wood|gummy ...] [floor|lines|shore|decor|overlay ...]
import io
import math
import os
import random
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', '..'))
sys.path.insert(0, os.path.join(ROOT, '.uiux', '風格與結算-2026-12-24'))
from battle import STYLES  # noqa: E402
from lib import E, G, P, f1, path, smooth  # noqa: E402

SIN = math.sin(math.radians(55))
S = 48.0          # 一公尺幾像素：設計稿鏡頭在場中央是 45，線條粗細照這個比例
LINES_M = 20.0    # 水紋一張蓋幾公尺
SHORE_M = 22.0
CELL_PX = 512
# 每格：(名字, 這一格寬幾公尺)。順序＝格子編號（左上、右上、左下、右下）。
CELLS = {
    'night': [('glow', 4.4), ('moon', 4.0), ('lamp', 2.4), ('lily', 1.8)],
    'wood': [('lily', 1.8), ('lily_flower', 1.8), ('koi', 2.0), ('curl', 3.8)],
    'gummy': [('lily', 1.9), ('lily_flower', 1.9), ('fish', 2.0), ('fish_pale', 2.0)],
}
# 水面中段的底色（換算不透明度用）。
WATER = {'night': '#123463', 'wood': '#32659a', 'gummy': '#45C9DC'}


class TopCam:
    """正上方的假鏡頭：地上的點照畫面比例（前後壓成 0.819）攤平。"""
    fx = fz = 0.0

    def __init__(s, cx, cy, k=S):
        s.cx, s.cy, s.k = cx, cy, k

    def p(s, x, y, z):
        return s.cx + x * s.k, s.cy + (z * SIN - y * math.cos(math.radians(55))) * s.k, s.k


class Shooter:
    def __init__(s, browser):
        s.browser = browser

    def shot(s, body, w, h, scale, back=None):
        """把一段 SVG 截成圖（back 不給就是透明底）。"""
        page = s.browser.new_page(viewport={'width': math.ceil(w), 'height': math.ceil(h)}, device_scale_factor=scale)
        page.set_content('<body style="margin:0;background:%s"><svg width="%s" height="%s" viewBox="0 0 %s %s" style="display:block">%s</svg>'
                         % (back or 'transparent', w, h, w, h, body))
        raw = page.screenshot(omit_background=back is None, clip={'x': 0, 'y': 0, 'width': math.floor(w), 'height': math.floor(h)})
        page.close()
        return Image.open(io.BytesIO(raw))


def save(img, style, rel):
    out = os.path.join(ROOT, 'assets', 'looks', style, rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.save(out, optimize=True)
    print(style, rel, img.size, img.mode, os.path.getsize(out) // 1024, 'KB')


def make_style(name, cam):
    s = STYLES[name]()
    s.cam, s.rng = cam, random.Random(7)
    return s


def floor(sh, name):
    w, h = 16 * S, 16 * S * SIN
    s = make_style(name, TopCam(w / 2, h / 2))
    img = sh.shot(s.defs() + s.floor(), w, h, 3, '#000')
    save(img.convert('RGB').resize((2048, 2048), Image.LANCZOS), name, 'tiles/floor.png')


def tiled(draw, w, h):
    """同一筆在上下左右各多畫一份，圖才接得起來。"""
    return ''.join(G(draw, transform='translate(%s,%s)' % (f1(i * w), f1(j * h))) for i in (-1, 0, 1) for j in (-1, 0, 1))


def lines(sh, name):
    w, h = LINES_M * S, LINES_M * S * SIN
    rng = random.Random(2)
    if name == 'night':    # 一條條短弧，深淺不一
        o = ''
        for _ in range(100):
            x, z, half = rng.uniform(0, LINES_M) * S, rng.uniform(0, LINES_M) * S * SIN, rng.uniform(.4, 1.5) * S
            o += P('M%s,%sQ%s,%s %s,%s' % tuple(f1(v) for v in (x - half, z, x, z - .08 * S * SIN, x + half, z)),
                   stroke_width=rng.choice([1.4, 2, 2.8]), opacity='%.2f' % rng.uniform(.14, .5))
        body = G(tiled(o, w, h), fill='none', stroke='#fff', stroke_linecap='round')
    elif name == 'wood':   # 橫貫整面的長波浪，斷成一段一段
        n, o = 26, ''
        for k in range(n):
            z0, a, b = (k + .5) * LINES_M / n, rng.uniform(0, 6), rng.uniform(0, 6)
            at = lambda x: (x * S, (z0 + .42 * math.sin(math.tau * 2 * x / LINES_M + a) + .25 * math.sin(math.tau * x / LINES_M + b)) * S * SIN)
            x, stop = rng.uniform(0, 4), None
            stop = x + LINES_M
            width = rng.choice([1.6, 2.4, 3.6])
            while x < stop - .8:
                length = min(rng.uniform(3.1, 8.8), stop - x - .3)
                m = max(3, int(length / .7))
                o += P(smooth([at(x + length * i / m) for i in range(m + 1)]), stroke_width=width)
                x += length + rng.uniform(.3, 1.45)
        body = G(tiled(o, w, h), fill='none', stroke='#fff', stroke_linecap='round', opacity='.62')
    else:                  # 水底的光網：跟稿子同一個雜訊，讓它接得起來
        body = ('<filter id="caus" x="0" y="0" width="1" height="1"><feTurbulence type="turbulence" baseFrequency=".0085 .016" numOctaves="2" seed="21" stitchTiles="stitch"></feTurbulence>'
                '<feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  -11 -5 0 0 2.05"></feColorMatrix></filter>'
                '<rect width="%s" height="%s" filter="url(#caus)" opacity=".42"></rect>' % (math.floor(w), math.floor(h)))
    img = sh.shot(body, w, h, 2.4, '#000')
    save(img.convert('L').resize((2048, 2048), Image.LANCZOS), name, 'tiles/water_lines.png')


def shore(sh, name):
    w, h = SHORE_M * S, SHORE_M * S * SIN
    s = make_style(name, TopCam(w / 2, h / 2))
    body = s.plinth()
    # 只留浪花，去掉最後畫的石基（遊戲裡石基是立體的）；浪花一律換成白色當濃淡。
    body = body[:body.rindex('<path')]
    for color in ('#CFE0D2', '#8FC4FF'):
        body = body.replace(color, '#fff')
    img = sh.shot(body, w, h, 2, '#000')
    save(img.convert('L').resize((2048, 2048), Image.LANCZOS), name, 'tiles/water_shore.png')


# ---- 水面上的東西：每個畫在自己那格的中間，(0,0) 是貼在水面的那一點 ----
def lily_points(k, r, first=.5):
    n = 26
    return [(math.cos(first + i / n * 5.7) * r * k, math.sin(first + i / n * 5.7) * r * k * SIN) for i in range(n)]


def lily(name, k, flower):
    r = .6
    pts = lily_points(k, r)
    if name == 'night':
        return (P(path([(a + 4, b + 5) for a, b in pts]), fill='#050D26', opacity='.6') + P(path(pts + [(0, 0)]), fill='#1C5B5E')
                + P(smooth(pts[13:22]), fill='none', stroke='#5FC2A8', stroke_width=2.4, opacity='.8'))
    if name == 'wood':
        ink = STYLES[name].ink
        o = P(path([(a + 6, b + 6) for a, b in pts] + [(6, 6)]), fill=ink, opacity='.5')
        o += P(path(pts + [(0, 0)]), fill='#6C9440', stroke=ink, stroke_width=3, stroke_linejoin='round')
        for i in (4, 9, 14, 19):
            o += P(path([(0, 0), (pts[i][0] * .8, pts[i][1] * .8)], False), stroke='#3E6130', stroke_width=2)
        if flower:
            o += G(''.join(P('M0,0C-9,-10 -6,-24 0,-28C6,-24 9,-10 0,0Z', transform='rotate(%d)' % a) for a in (-72, -36, 0, 36, 72)),
                   fill='#F2B7A2', stroke=ink, stroke_width=2.4, transform='scale(%.3f)' % (r * k / 46))
        return o
    o = P(path([(a + 9, b + 13) for a, b in pts]), fill='#12729C', opacity='.35')
    o += P(path([(a, b + 5) for a, b in pts] + [(0, 5)]), fill='#2E9A4C') + P(path(pts + [(0, 0)]), fill='#6BD15E')
    o += P(smooth(pts[11:20]), fill='none', stroke='#C8F59A', stroke_width=5, stroke_linecap='round', opacity='.8')
    if flower:
        petals = ((-78, '#FF9CC2'), (78, '#FF9CC2'), (-40, '#FFB4D2'), (40, '#FFB4D2'), (0, '#FFD3E4'))
        o += G(''.join(P('M0,0C-11,-9 -8,-25 0,-28C8,-25 11,-9 0,0Z', transform='rotate(%d)' % a, fill=c) for a, c in petals)
               + E(0, -3, 6, 4, fill='#FFD84D'), transform='scale(%.3f)' % (r * k / 46))
    return o


def lamp_body():
    """水燈本體加水裡的倒影（光暈另外一格，不然整格大半是空的）。56 像素 = 1 公尺。"""
    g = ''
    for i in range(5):
        g += E((-1) ** i * 3, 24 + i * 12, 17 - i * 2.6, 3.4, fill='#FFB65C', opacity='%.2f' % (.62 - i * .11))
    return (g + P('M-25,6C-16,14 16,14 25,6L20,-2L-20,-2Z', fill='#7A2F3B') + P('M-17,0L-19,-34C-8,-39 8,-39 19,-34L17,0C8,4 -8,4 -17,0Z', fill='#FFA743')
            + P('M-9,1L-10,-34C-4,-36 4,-36 10,-34L9,1C4,3 -4,3 -9,1Z', fill='#FFE29A') + P('M-19,-34C-8,-29 8,-29 19,-34C8,-39 -8,-39 -19,-34Z', fill='#FFF3C9'))


def fish(color):
    shape = P('M-40,0C-30,-19 4,-19 22,-5C32,-14 44,-15 46,-10C42,-4 42,4 46,10C44,15 32,14 22,5C4,19 -30,19 -40,0Z', fill=color)
    shine = P('M-28,-8C-18,-15 -4,-14 4,-10', stroke='#fff', stroke_width=5, stroke_linecap='round', opacity='.7', fill='none')
    shadow = P('M-40,0C-30,-19 4,-19 22,-5C32,-14 44,-15 46,-10C42,-4 42,4 46,10C44,15 32,14 22,5C4,19 -30,19 -40,0Z', fill='#12729C')
    return G(shadow, opacity='.35', transform='translate(9,14)') + shape + shine


def sprite(name, what):
    """回傳 (SVG, 一公尺幾單位)。"""
    if what in ('lily', 'lily_flower'):
        return lily(name, S, what == 'lily_flower'), S
    if what == 'lamp':
        return lamp_body(), 56.0
    if what == 'glow':
        return E(0, 0, 118, 74, fill='url(#warm)', opacity='.62'), 56.0
    if what == 'moon':
        return E(0, 0, 110, 64, fill='url(#moon)'), 56.0
    if what == 'koi':
        ink = STYLES[name].ink
        return (P('M-46,0C-34,-15 0,-17 24,-7L46,-17L40,0L46,17L24,7C0,17 -34,15 -46,0Z', fill='#F6E9CC', stroke=ink, stroke_width=3)
                + P('M-30,-8C-18,-15 -8,-12 -6,-2C-14,8 -26,6 -30,-8ZM4,-11C16,-11 22,-6 22,2C12,8 4,2 4,-11Z', fill='#DB4B32')), 60.0
    if what == 'curl':     # 浪花捲：一大一小
        arcs = ''.join(P('M%d,0A%d,%d 0 0 1 %d,0' % (-r, r, r, r)) for r in (46, 34, 22, 10))
        arcs = P('M-52,4C-60,-34 -30,-58 0,-54C32,-58 62,-32 52,4Z', fill='#2C5F96', stroke='none') + arcs
        return G(arcs + G(arcs, transform='translate(64,20) scale(.72)'), fill='none', stroke=STYLES[name].paper, stroke_width=3.4,
                 stroke_linecap='round', transform='translate(-24,18) scale(1,.8)'), 48.0
    if what == 'fish':
        return fish('#FF8A3D'), 56.0
    if what == 'fish_pale':
        return fish('#FFF4E0'), 56.0
    raise ValueError(what)


def to_linear(c):
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def match_blend(img, back):
    """不透明度換算：讓「線性色彩混出來的結果」等於瀏覽器在 sRGB 混出來的結果（以 back 這個底色為準）。"""
    a = np.asarray(img).astype(np.float64) / 255
    b = np.array([int(back[i:i + 2], 16) for i in (1, 3, 5)]) / 255
    rgb, alpha = a[..., :3], a[..., 3:]
    want = to_linear(rgb * alpha + b * (1 - alpha)) - to_linear(b)
    full = to_linear(rgb) - to_linear(b)
    new = (want * full).sum(-1, keepdims=True) / np.maximum((full * full).sum(-1, keepdims=True), 1e-6)
    # 至少要不透明到顏色不會超出範圍，再照這個不透明度反推顏色，半透明的光暈才不會偏色。
    base = to_linear(b)
    need = np.maximum(want / (1 - base), -want / np.maximum(base, 1e-6)).max(-1, keepdims=True)
    new = np.clip(np.maximum(new, need), 0, 1)
    color = np.clip((want + base * new) / np.maximum(new, 1e-6), 0, 1)
    color = np.where(color <= .0031308, color * 12.92, 1.055 * color ** (1 / 2.4) - .055)
    soft = (alpha > 0) & (alpha < 1)
    out = np.concatenate([np.where(soft, color, rgb), np.where(soft, new, alpha)], -1)
    return Image.fromarray((out * 255 + .5).astype(np.uint8), 'RGBA')


def decor(sh, name):
    atlas = Image.new('RGBA', (CELL_PX * 2, CELL_PX * 2))
    defs = make_style(name, TopCam(0, 0)).defs()
    for i, (what, meters) in enumerate(CELLS[name]):
        body, unit = sprite(name, what)
        box = 256
        body = defs + G(body, transform='translate(%d,%d) scale(%.4f)' % (box / 2, box / 2, box / meters / unit))
        cell = sh.shot(body, box, box, CELL_PX / box)
        edge = np.asarray(cell)[..., 3]
        worst = max(edge[0].max(), edge[-1].max(), edge[:, 0].max(), edge[:, -1].max())
        assert worst == 0, '%s 的 %s 超出格子' % (name, what)
        atlas.paste(match_blend(cell, WATER[name]), (i % 2 * CELL_PX, i // 2 * CELL_PX))
    save(atlas, name, 'env/decor.png')


def overlay(sh, name):
    if name == 'wood':     # 紙紋：跟稿子同一個顆粒，讓它接得起來
        body = ('<filter id="grain" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".9 .35" numOctaves="2" seed="4" stitchTiles="stitch"></feTurbulence>'
                '<feColorMatrix values="0 0 0 0 .22  0 0 0 0 .16  0 0 0 0 .1  0 0 0 -1.5 .92"></feColorMatrix></filter>'
                '<rect width="256" height="256" filter="url(#grain)" opacity=".34"></rect>')
        save(sh.shot(body, 256, 256, 1), name, 'env/overlay.png')
        return
    s = make_style(name, TopCam(0, 0))
    fill = 'vig' if name == 'night' else 'sun'
    save(sh.shot(s.defs() + '<rect width="520" height="240" fill="url(#%s)"></rect>' % fill, 520, 240, 1), name, 'env/overlay.png')


def main():
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        browser = p.chromium.launch(channel='chrome')
        sh = Shooter(browser)
        names = [a for a in sys.argv[1:] if a in CELLS] or CELLS
        only = [a for a in sys.argv[1:] if a not in CELLS]
        for name in names:
            for job in (floor, lines, shore, decor, overlay):
                if not only or job.__name__ in only:
                    job(sh, name)
        browser.close()


if __name__ == '__main__':
    main()
