# -*- coding: utf-8 -*-
"""結算與成就頁的圖：開心與難過的臉、15 個成就圖案、四種整體風格的成就底座、成就頁的底圖。
線條直接拿設計稿 .uiux/風格與結算-2026-12-24/（lib.py 的 face、results.py 的 ic 與 lamp_art、battle.py 的水面）。
用法：python tools/art/looks/result_art.py
輸出：
  assets/looks/<風格>/characters/face_happy.png、face_sad.png   水燈夜、木版畫、果凍玩具
  assets/flat/characters/face_happy.png、face_sad.png           原本（跟 draw_flat_ui.py 的臉同一套尺寸），assets/characters/ 放同一份給卡通用
  assets/achievements/icon_<圖案>.png     白色，畫的時候再染色；範圍 64 單位見方
  assets/achievements/base_<風格>_on.png、_off.png   底座，範圍 120 單位見方、圖案的中心在正中間
  assets/achievements/page_<風格>.jpg     成就頁的底（原本那個風格用水池的磚，不在這裡）
第一次產生後要跑一次 Godot --import，再跑 python tools/art/looks/result_art.py imports 改匯入設定，然後再 --import 一次。
"""
import base64, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..'))
from slime import FACE_BOX, STYLES, Shooter, face_art
from lib import E, G, P
import results

OUT = os.path.join(ROOT, 'assets', 'achievements')
FONT = os.path.join(ROOT, 'assets', 'fonts', 'SlimeRoundTC-Bold.otf')
ICONS = [row[0] for row in results.ACH]
ICON_BOX = (-32, -32, 64, 64)
BASE_BOX = (-60, -60, 120, 120)


def lantern(lit):
    """設計稿的水燈，拿掉光暈（程式畫）與圖案。"""
    art = results.lamp_art('miss', lit, False)
    return art.replace(results.ic('miss', '#5A1F12' if lit else '#8E9AD8'), '')


def seal(lit):
    """木版畫：紅框印章，框歪一點點像手刻的。"""
    outer = 'M-45,-41C-30,-46 28,-44 43,-45C47,-30 44,26 46,42C30,47 -28,44 -43,46C-47,30 -44,-26 -45,-41Z'
    inner = 'M-35,-34C-20,-36 22,-34 34,-36C37,-20 34,20 36,33C22,36 -20,34 -34,36C-37,22 -34,-20 -35,-34Z'
    if lit:
        return (P(outer, fill='#1B2238', transform='translate(4,5)') + P(outer, fill='#C6503A') + P(inner, fill='#F9EFD8')
                + P('M-45,6L-38,8M44,-14L38,-12M10,46L9,39', stroke='#F9EFD8', stroke_width=3, stroke_linecap='round'))
    return P(outer, fill='#1B2238', opacity='.34') + P(inner, fill='none', stroke='#F2E4C4', stroke_width=3.4, opacity='.5')


def candy(lit):
    """果凍玩具：圓形軟糖，白邊、上面一道反光。"""
    circle = lambda y, r, **a: E(0, y, r, r, **a)
    if lit:
        return (circle(5, 47, fill='#D98200') + circle(-1, 47, fill='#fff') + circle(-1, 41, fill='#FFC31F')
                + P('M-34,8A36,36 0 0 0 34,8A40,40 0 0 1 -34,8Z', fill='#F29A00', opacity='.8')
                + P('M-29,-15C-25,-27 -15,-34 -3,-35', fill='none', stroke='#fff', stroke_width=6, stroke_linecap='round', opacity='.95'))
    return circle(-1, 46, fill='#0E4E73', opacity='.42') + E(0, -1, 43, 43, fill='none', stroke='#fff', stroke_width=4, opacity='.42')


def coin(lit):
    """原本：琥珀圓牌，深色粗邊、底下一截厚度。"""
    circle = lambda y, r, **a: E(0, y, r, r, **a)
    if lit:
        return (circle(5, 46, fill='#141013') + circle(-1, 46, fill='#141013') + circle(3, 42, fill='#FA6A0A') + circle(-2, 41.5, fill='#FFA214')
                + P('M-33,-14A36,36 0 0 1 14,-35', fill='none', stroke='#FFD541', stroke_width=5, stroke_linecap='round'))
    return circle(5, 46, fill='#141013') + circle(-1, 46, fill='#141013') + circle(-1, 41.5, fill='#4A5462')


BASES = {'night': lantern, 'wood': seal, 'gummy': candy, 'classic': coin}


def flat_faces():
    """原本那個風格的開心、難過：畫法與大小照 draw_flat_ui.py 的 draw_face。"""
    import math
    import numpy as np
    import draw_flat_ui as ui
    from PIL import Image
    u, cx, cy = 0.3 * (256 / 0.95), 128, 104
    w_eye, w_mouth, my = 2.4 * ui.K_FACE, ui.STROKE_THIN * ui.K_FACE, cy + u
    for mood in ('happy', 'sad'):
        cv = ui.Canvas(256, 256)
        for sx in (-1, 1):
            ex = cx + sx * u
            if mood == 'happy':
                arch = [(ex + 0.42 * u * math.cos(t), cy + 0.16 * u - 0.5 * u * math.sin(t)) for t in np.linspace(0, math.pi, 21)]
                cv.paint(ui.line(arch, w_eye), ui.INK)
                continue
            cv.paint(ui.ellipse(ex, cy + 0.08 * u, 0.33 * u, 0.44 * u), ui.INK)
            cv.paint(ui.circle(ex - 0.1 * u, cy - 0.1 * u, 0.13 * u), ui.CREAM)
            cv.paint(ui.line([(ex + sx * 0.44 * u, cy - 0.48 * u), (ex - sx * 0.3 * u, cy - 0.72 * u)], w_mouth), ui.INK)
        if mood == 'happy':
            mouth = [(cx + 0.46 * u * math.cos(t), my - 0.2 * u + 0.52 * u * math.sin(t)) for t in np.linspace(0, math.pi, 25)]
            cv.paint(ui.poly(mouth).rounded(0.06 * u), ui.INK)
        else:
            cv.paint(ui.line([(cx + t * 0.42 * u, my + 0.2 * u - 0.28 * u * (1 - t * t)) for t in np.linspace(-1, 1, 15)], w_mouth), ui.INK)
        # save() 會跟卡通版比尺寸，卡通沒有自己的，先放一張同尺寸的再換成同一份。
        cartoon = os.path.join(ROOT, 'assets', 'characters', 'face_%s.png' % mood)
        Image.new('RGBA', (256, 256)).save(cartoon)
        ui.save(cv, 'characters/face_%s.png' % mood)
        Image.open(os.path.join(ROOT, 'assets', 'flat', 'characters', 'face_%s.png' % mood)).save(cartoon)


def pages(shooter):
    """成就頁的底：設計稿的水面（場地那塊沒有畫），壓暗一點。"""
    from lib import Cam
    for name, dim, alpha in (('night', '#070D28', .42), ('wood', '#1B2238', .5), ('gummy', '#0B3A66', .4)):
        s = STYLES[name]()
        s.cam = Cam(0, 0, 14)
        if name == 'night':
            s.LAMPS = []
        shade = '<rect width="1560" height="720" fill="%s" opacity="%s"></rect>' % (dim, alpha)
        shooter.shot(s.defs(), s.water() + shade, (0, 0, 1560, 720), 1560).convert('RGB').save(os.path.join(OUT, 'page_%s.jpg' % name), quality=90)


def main():
    from playwright.sync_api import sync_playwright
    os.makedirs(OUT, exist_ok=True)
    with open(FONT, 'rb') as f:
        font = '<style>@font-face{font-family:R;src:url(data:font/otf;base64,%s)}text{font-family:R}</style>' % base64.b64encode(f.read()).decode()
    with sync_playwright() as p:
        browser = p.chromium.launch()
        shooter = Shooter(browser)
        for name in ('night', 'wood', 'gummy'):
            s = STYLES[name]()
            for mood in ('happy', 'sad'):
                shooter.shot(s.defs(), face_art(name, s, mood), FACE_BOX, 384).save(os.path.join(ROOT, 'assets', 'looks', name, 'characters', 'face_%s.png' % mood))
        for icon in ICONS:
            shooter.shot(font if '<text' in results.ic(icon, '#fff') else '', results.ic(icon, '#fff'), ICON_BOX, 160).save(os.path.join(OUT, 'icon_%s.png' % icon))
        for name, art in BASES.items():
            for lit in (True, False):
                shooter.shot('', art(lit), BASE_BOX, 256).save(os.path.join(OUT, 'base_%s_%s.png' % (name, 'on' if lit else 'off')))
        pages(shooter)
        browser.close()
    flat_faces()


def fix_imports():
    """會縮小畫的都開 mipmaps；成就頁的底用有損壓縮，不然一張要好幾 MB。"""
    folders = [OUT] + [os.path.join(ROOT, 'assets', q, 'characters') for q in ('.', 'flat', 'looks/night', 'looks/wood', 'looks/gummy')]
    for folder in folders:
        for file in sorted(os.listdir(folder)):
            if not file.endswith('.import') or not (folder == OUT or file.startswith(('face_happy', 'face_sad'))):
                continue
            path = os.path.join(folder, file)
            with open(path, encoding='utf-8', newline='') as f:
                text = f.read()
            text = text.replace('detect_3d/compress_to=1', 'detect_3d/compress_to=0')
            if file.startswith('page_'):
                text = text.replace('compress/mode=0', 'compress/mode=1').replace('compress/lossy_quality=0.7', 'compress/lossy_quality=0.85')
            else:
                text = text.replace('mipmaps/generate=false', 'mipmaps/generate=true')
            with open(path, 'w', encoding='utf-8', newline='') as f:
                f.write(text)


if __name__ == '__main__':
    fix_imports() if sys.argv[1:] == ['imports'] else main()
