# -*- coding: utf-8 -*-
"""史萊姆的圖：直接拿設計稿 .uiux/風格與結算-2026-12-24/battle.py 各風格的 body() 拆層截圖，線條、漸層跟稿子一模一樣。
用法：python tools/art/looks/slime.py [night wood gummy]
輸出（座標單位＝設計稿的單位，身體寬 100、腳底在 y = 0；每張圖的範圍寫在 scripts/art/look_slime.gd，要一起改）：
  assets/looks/<風格>/characters/body_*.png   身體（沒有臉、腮紅、果凍、配件）；alpha 不是透明，是「描邊以內」的遮罩
  assets/looks/<風格>/characters/belly.png    肚子裡的果凍：R 果凍、G 反光、B 第幾塊（木版畫沒有）
  assets/looks/<風格>/characters/face_*.png   臉
  assets/looks/<風格>/characters/acc_*.png    小芽、王冠
  assets/looks/<風格>/ui/avatar_*.png         頭像
body_*.png、belly.png 的 .import 要關掉 process/fix_alpha_border（會動到描邊的顏色），全部要開 mipmaps。
"""
import io, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, os.path.join(ROOT, '.uiux', '風格與結算-2026-12-24'))
from PIL import Image
from lib import BODY, JELLY, E, G, P, face, mix
from battle import STYLES

KEYS = {'g': 'player', 'r': 'red', 'b': 'blue', 'y': 'yellow'}
BODY_BOX = (-60, -100, 120, 120)
FACE_BOX = (-40, -70, 80, 80)
SPROUT_BOX = (-40, -122, 80, 50)
CROWN_BOX = {'night': (-76, -144, 152, 96), 'wood': (-40, -128, 80, 60), 'gummy': (-40, -128, 80, 60)}
AVATAR_BOX = (-67, -124, 134, 134)
FACES = {'normal': 'smile', 'aim': 'smash', 'hurt': 'hurt', 'smug': 'smug'}
FACE_WIDTH = {'night': 1.05, 'wood': 1.1, 'gummy': 1.05}
SPOTS = {'night': [(-25, -10, -14, .5), (26, -9, 18, .48), (4, -66, 8, .42), (31, -56, 24, .36), (-22, -62, -20, .3), (2, -3, 5, .3)],
         'gummy': [(-25, -9, -14, .5), (26, -8, 18, .5), (4, -66, 8, .44), (32, -56, 24, .38), (-20, -60, -20, .32), (2, -2, 5, .32)]}


class Shooter:
    def __init__(s, browser):
        s.browser = browser

    def shot(s, defs, body, box, width):
        """把一段 SVG 截成透明底的圖，box 是範圍（x、y、寬、高），width 是輸出幾像素寬。"""
        height = round(width * box[3] / box[2])
        page = s.browser.new_page(viewport={'width': width, 'height': height})
        page.set_content('<body style="margin:0;background:transparent"><svg width="%d" height="%d" viewBox="%s" style="display:block">%s%s</svg>'
                         % (width, height, '%s %s %s %s' % box, defs, body))
        png = page.screenshot(omit_background=True)
        page.close()
        return Image.open(io.BytesIO(png)).convert('RGBA')


def ink_of(name, s):
    return s.ink if name == 'wood' else '#111A3A' if name == 'night' else s.ink


def face_art(name, s, mood):
    white = s.paper if name == 'wood' else '#fff'
    return face(mood, ink_of(name, s), FACE_WIDTH[name], white)


def dead_face(name, s):
    """叉叉眼：設計稿沒畫，照 face() 的筆畫粗細與位置補。"""
    ink = ink_of(name, s)
    st = dict(fill='none', stroke=ink, stroke_width=5.2 * FACE_WIDTH[name], stroke_linecap='round', stroke_linejoin='round')
    return P('M-26,-44L-12,-30M-12,-44L-26,-30M26,-44L12,-30M12,-44L26,-30', **st) + P('M-10,-16C-5,-22 5,-22 10,-16', **st)


def plain_body(name, s, key):
    """body() 拿掉臉與腮紅（腮紅跟著臉動，畫在 shader 裡）。"""
    art = s.body(key, 'smile', '', 0)
    art_face = face_art(name, s, 'smile')
    assert art_face in art, '設計稿的臉換了畫法，拆不出來'
    cut = art.index(art_face)
    rest = art[cut + len(art_face):]
    # 臉後面只剩腮紅。
    assert rest.count('<ellipse') == (0 if name == 'night' else 2) and '<path' not in rest
    return art[:cut]


def outline_color(name, s, key):
    c, d, l = s.hues[key]
    return {'wood': s.ink, 'night': mix(d, s.ink, .45), 'gummy': d}[name]


def make(name, shooter):
    s = STYLES[name]()
    defs = s.defs()
    out = os.path.join(ROOT, 'assets', 'looks', name)
    for sub in ('characters', 'ui'):
        os.makedirs(os.path.join(out, sub), exist_ok=True)
    chars = os.path.join(out, 'characters')
    inside = shooter.shot(defs, P(BODY, fill='#fff'), BODY_BOX, 512).getchannel('A')
    for key, label in KEYS.items():
        # 描邊外面也填滿描邊色：網格的邊跟圖的邊差一點點時不會露出別的顏色。
        back = '<rect x="-60" y="-100" width="120" height="120" fill="%s"></rect>' % outline_color(name, s, key)
        body = shooter.shot(defs, back + plain_body(name, s, key), BODY_BOX, 512)
        body.putalpha(inside)
        body.save(os.path.join(chars, 'body_%s.png' % label))
        shooter.shot(defs, s.body(key, 'smile', 'sprout', 2), AVATAR_BOX, 384).save(os.path.join(out, 'ui', 'avatar_%s.png' % label))
    if name in SPOTS:
        belly(name, defs, shooter).save(os.path.join(chars, 'belly.png'))
    for file, mood in FACES.items():
        shooter.shot(defs, face_art(name, s, mood), FACE_BOX, 384).save(os.path.join(chars, 'face_%s.png' % file))
    shooter.shot(defs, dead_face(name, s), FACE_BOX, 384).save(os.path.join(chars, 'face_dead.png'))
    bare = s.body('g', 'smile', '', 0)
    for acc, box, width in (('sprout', SPROUT_BOX, 384), ('crown', CROWN_BOX[name], 512 if name == 'night' else 384)):
        full = s.body('g', 'smile', acc, 0)
        assert full.startswith(bare)
        shooter.shot(defs, full[len(bare):], box, width).save(os.path.join(chars, 'acc_%s.png' % acc))


def belly(name, defs, shooter):
    """肚子裡的果凍，三個遮罩塞進一張圖。反光要蓋在果凍上面，所以先把反光的地方從果凍挖掉。"""
    spots = SPOTS[name]
    fill = shooter.shot('', ''.join(G(P(JELLY, fill='#fff'), transform='translate(%d,%d) rotate(%d) scale(%.2f)' % t) for t in spots), BODY_BOX, 512).getchannel('A')
    shine = shooter.shot('', ''.join(G(P('M-9,-11C-9,-16 -7,-17 -1,-17', stroke='#fff', stroke_width=4, fill='none', stroke_linecap='round'),
                                       transform='translate(%d,%d) rotate(%d) scale(%.2f)' % t) for t in spots), BODY_BOX, 512).getchannel('A')
    index = Image.new('L', (512, 512))
    k = 120 / 512
    index.putdata([min(range(6), key=lambda i: (x * k - 60 - spots[i][0]) ** 2 + (y * k - 100 - spots[i][1]) ** 2) * 42 + 21 for y in range(512) for x in range(512)])
    return Image.merge('RGB', (fill, shine, index))


def fix_imports(name):
    """改 Godot 產生的 .import：開 mipmaps，身體與遮罩不准動邊緣的顏色。先跑一次 --import 才有這些檔，改完要再跑一次。"""
    for sub in ('characters', 'ui'):
        folder = os.path.join(ROOT, 'assets', 'looks', name, sub)
        for file in sorted(os.listdir(folder)):
            if not file.endswith('.png.import') or not file.startswith(('body_', 'belly', 'face_', 'acc_', 'avatar_')):
                continue
            path = os.path.join(folder, file)
            with open(path, encoding='utf-8', newline='') as f:
                text = f.read()
            text = text.replace('mipmaps/generate=false', 'mipmaps/generate=true').replace('detect_3d/compress_to=1', 'detect_3d/compress_to=0')
            if file.startswith(('body_', 'belly')):
                text = text.replace('process/fix_alpha_border=true', 'process/fix_alpha_border=false')
            with open(path, 'w', encoding='utf-8', newline='') as f:
                f.write(text)


if __name__ == '__main__':
    args = sys.argv[1:]
    names = [a for a in args if a in STYLES] or ['night', 'wood', 'gummy']
    if '--fix-imports' in args:
        for n in names:
            fix_imports(n)
        sys.exit()
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        b = p.chromium.launch(channel='chrome')
        for n in names:
            make(n, Shooter(b))
            print(n)
        b.close()
