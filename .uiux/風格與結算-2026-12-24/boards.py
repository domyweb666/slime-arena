# -*- coding: utf-8 -*-
"""把場景、介面、結算組成畫布用的 .dc.html。python boards.py 產檔並截圖到 shots/。"""
import json, os, math, random, sys
from lib import *
import battle
from battle import STYLES, CAM, NAMES, fight

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'canvas', 'project')
FONT_R = "'Chiron GoRound TC', 'Noto Sans TC', 'Microsoft JhengHei', sans-serif"
FONT_W = "'Noto Serif TC', 'Noto Sans TC', 'Microsoft JhengHei', sans-serif"
LINKS = {FONT_R: 'https://fonts.googleapis.com/css2?family=Chiron+GoRound+TC:wght@600;700;900&amp;display=swap',
         FONT_W: 'https://fonts.googleapis.com/css2?family=Noto+Serif+TC:wght@700;900&amp;display=swap'}

SKIN = {
    'wood': dict(font=FONT_W, panel='background: #F2E4C4; border: 4px solid #1B2238; border-radius: 4px; box-shadow: 5px 6px 0 #1B2238', text='#1B2238', sub='#1B2238',
                 me='background: #C6503A; color: #F9EFD8', chip='background: #1B2238; color: #F2E4C4; border-radius: 3px', jump='background: #C6503A; border: 5px solid #1B2238; box-shadow: 5px 7px 0 #1B2238', jumpc='#F9EFD8',
                 item='background: #24508B; border: 5px solid #1B2238; box-shadow: 4px 6px 0 #1B2238', itemc='#F2E4C4', stick='border: 5px solid #F2E4C4; background: rgba(27,34,56,.35)', knob='background: #F2E4C4; border: 5px solid #1B2238', big=1, name='#F9EFD8', halo='#1B2238'),
    'night': dict(font=FONT_R, panel='background: rgba(13,20,52,.86); border: 2px solid rgba(150,175,255,.34); border-radius: 18px', text='#F3F5FF', sub='#B9C4F2',
                  me='background: rgba(123,224,90,.26); color: #E9FFB0', chip='background: rgba(13,20,52,.86); color: #FFDE95; border-radius: 20px', jump='background: #FFB43D; border: 4px solid #FFE8AE; box-shadow: 0 0 34px rgba(255,160,60,.75), inset 0 -10px 0 #E98422', jumpc='#3A1A08',
                  item='background: #6C55D9; border: 4px solid #B9A8FF; box-shadow: inset 0 -8px 0 #4A36AC', itemc='#FFFFFF', stick='border: 4px solid rgba(190,205,255,.55); background: rgba(20,30,74,.5)', knob='background: #C9D4FF; border: 4px solid #F3F5FF', big=1, name='#FFFFFF', halo='#0B1330'),
    'gummy': dict(font=FONT_R, panel='background: #FFFFFF; border-radius: 24px; box-shadow: 0 6px 0 #C9A7CF', text='#3A2A5C', sub='#6A5889',
                  me='background: #5AB01A; color: #FFFFFF', chip='background: #3A2A5C; color: #FFFFFF; border-radius: 22px', jump='background: #FF5470; border: 6px solid #FFFFFF; box-shadow: 0 8px 0 #B9274A, inset 0 10px 0 rgba(255,255,255,.35)', jumpc='#FFFFFF',
                  item='background: #7D45E0; border: 6px solid #FFFFFF; box-shadow: 0 7px 0 #4F229F, inset 0 8px 0 rgba(255,255,255,.3)', itemc='#FFFFFF', stick='border: 6px solid rgba(255,255,255,.85); background: rgba(58,42,92,.22)', knob='background: #FFFFFF; box-shadow: 0 6px 0 #C9A7CF', big=1, name='#FFFFFF', halo='#3A2A5C'),
}


def svg(body, w, h, box=None, style='', label=None):
    return '<svg width="%s" height="%s" viewBox="%s" %s style="display: block; %s">%s</svg>' % (
        f1(w), f1(h), box or '0 0 %s %s' % (f1(w), f1(h)), 'role="img" aria-label="%s"' % label if label else 'aria-hidden="true"', style, body)


def bg(body):
    return svg(body, 1560, 720, style='position: absolute; left: 0; top: 0')


def avatar(s, key, size=34, mood='smile', acc='sprout'):
    return svg(s.body(key, mood, acc, 2), size, size * 1.12, '-58 -124 116 134', 'flex: none')


def gem(s, size=30):
    return svg(s.gem_art(), size, size, '-20 -28 40 38', 'flex: none')


def div(style, body='', tag='div', **a):
    return '<%s%s style="%s">%s</%s>' % (tag, attrs(a), style, body, tag)


def at(x, y, w=None, h=None):
    return 'position: absolute; left: %spx; top: %spx;' % (f1(x), f1(y)) + (' width: %spx;' % f1(w) if w else '') + (' height: %spx;' % f1(h) if h else '') + ' box-sizing: border-box;'


def btn(style, body, label=None):
    a = {'type': 'button'}
    if label:
        a['aria_label'] = label
    return div('font-family: inherit; cursor: pointer; margin: 0; ' + style, body, 'button', **a)


JUMP = ('M-24,20C-22,-6 -6,-22 18,-18', 'M6,-30L22,-17L8,-3')


def hud(k, s):
    t = SKIN[k]
    f = t['big']
    o = ''
    # 頭上的名字與果凍數
    for name, n, key, x, y, z, sz in NAMES:
        a, b, q = CAM.p(x, y, z)
        top = b - (132 if key != 'r' else 122) * q / 56 * (sz if key != 'g' else .98)
        o += div(at(a - 90, top - 22, 180) + ' display: flex; justify-content: center; align-items: center; gap: 5px; white-space: nowrap; font-size: %dpx; font-weight: 900; line-height: 1.2; color: %s; paint-order: stroke; -webkit-text-stroke: 5px %s' % (20 * f, t['name'], t['halo']),
                 gem(s, 22) + '<span>%d</span><span>%s</span>' % (n, name))
    # 左上排名
    rows = ''
    for name, n, key in sorted([(a[0], a[1], a[2]) for a in NAMES], key=lambda r: -r[1]):
        rows += div('display: flex; align-items: center; gap: 10px; padding: 1px 12px 1px 8px; border-radius: 12px; font-size: %dpx; font-weight: 700; line-height: 1.3; color: %s; %s' % (21 * f, t['text'], t['me'] if key == 'g' else ''),
                    avatar(s, key, 28, acc='crown' if key == 'r' else 'sprout') + div('flex: 1; white-space: nowrap', name, 'span') + div('font-weight: 900', str(n), 'span'))
    o += div(at(112, 16, 236) + ' padding: 8px; display: flex; flex-direction: column; gap: 2px; ' + t['panel'], rows)
    # 時間與現在要做的事
    o += div(at(600, 14, 360) + ' display: flex; flex-direction: column; align-items: center; gap: 9px', div('padding: 2px 24px; font-size: %dpx; font-weight: 900; line-height: 1.25; color: %s; %s' % (36 * f, t['text'], t['panel']), '0:41')
             + div('padding: 5px 18px; font-size: %dpx; font-weight: 700; line-height: 1.3; white-space: nowrap; %s' % (20 * f, t['chip']), '快打倒一刀999，王冠剩 5 秒'))
    o += div(at(1182, 16, 180, 62) + ' display: flex; align-items: center; justify-content: center; gap: 8px; font-size: %dpx; font-weight: 900; color: %s; %s' % (32 * f, t['text'], t['panel']), gem(s, 38) + div('white-space: nowrap', '18 / 30', 'span'))
    o += btn(at(1378, 16, 62, 62) + ' display: flex; align-items: center; justify-content: center; padding: 0; ' + (t['panel'] if 'border:' in t['panel'] else 'border: 0; ' + t['panel']),
             svg(P('M-7,-11L-7,11M7,-11L7,11', stroke=t['text'], stroke_width=7, stroke_linecap='round'), 30, 30, '-15 -15 30 30'), '暫停')
    # 搖桿、跳斬、道具
    o += div(at(132, 462, 186, 186) + ' border-radius: 50%; ' + t['stick']) + div(at(196, 498, 84, 84) + ' border-radius: 50%; ' + t['knob'])
    o += btn(at(1254, 432, 142, 142) + ' border-radius: 50%; padding: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 0; ' + t['jump'] + '; color: %s; font-size: %dpx; font-weight: 900; line-height: 1.1' % (t['jumpc'], 26 * f),
             svg(P(JUMP[0] + JUMP[1], fill='none', stroke=t['jumpc'], stroke_width=9, stroke_linecap='round', stroke_linejoin='round'), 62, 56, '-31 -34 62 60') + '跳斬')
    o += btn(at(1108, 520, 98, 98) + ' border-radius: 50%; padding: 0; display: flex; align-items: center; justify-content: center; ' + t['item'],
             svg(P('M0,-24L22,-15C22,8 14,20 0,27C-14,20 -22,8 -22,-15Z', fill=t['itemc']), 54, 56, '-27 -28 54 60'), '護盾')
    return o


def doc(title, w, h, body, font, back):
    return '''<!doctype html>
<html lang="zh-Hant">
<head>
<meta charset="utf-8">
<title>%s</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="stylesheet" href="%s">
<style>
body{margin:0}
</style>
</helmet>
<div style="position: relative; width: %dpx; height: %dpx; overflow: hidden; background: %s; font-family: %s">
%s
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":%d,"height":%d}}'>
class Component extends DCLogic {
renderVals() { return {}; }
}
</script>
</body>
</html>
''' % (title, LINKS[font], w, h, back, font.replace('"', "'"), body, w, h)


BACK = {'wood': '#24508B', 'night': '#101B45', 'gummy': '#45C9DC'}


def battle_board(k):
    s = STYLES[k]()
    return s, bg(s.scene(CAM, fight())) + hud(k, s)


def closeup(k):
    """角色近看：四隻、吃越多越大、場上的東西。900x720。"""
    s = STYLES[k]()
    s.cam = CAM
    t = SKIN[k]
    floor = {'wood': '#EBD9B1', 'night': '#3C4484', 'gummy': '#FBDFB4'}[k]
    line = {'wood': '#1B2238', 'night': '#8F97D6', 'gummy': '#CF9C6D'}[k]
    lab = {'wood': '#1B2238', 'night': '#F3F5FF', 'gummy': '#3A2A5C'}[k]
    o = s.defs() + '<rect width="900" height="720" fill="%s"></rect>' % floor
    if k == 'night':
        o += '<rect y="396" width="900" height="324" fill="#1A2050"></rect>'
    else:
        o += '<rect y="396" width="900" height="324" fill="%s"></rect>' % mix(floor, '#7A4A2C', .13)
    sh = {'wood': ('#1B2238', .28), 'night': ('#070C26', .5), 'gummy': ('#7A3E5C', .3)}[k]

    def put(x, y, z, key, mood, acc, jelly, rot=0):
        g = E(x, y - 6, 128 * z, 80 * z, fill='url(#h%s)' % key) if k == 'night' else ''
        g += E(x + 8 * z, y + 3, 54 * z, 17 * z, fill=sh[0], opacity=sh[1])
        return g + G(s.body(key, mood, acc, jelly), transform='translate(%s,%s) rotate(%d) scale(%.2f)' % (f1(x), f1(y), rot, z))
    for i, (key, mood) in enumerate([('g', 'smash'), ('b', 'hurt'), ('r', 'smug'), ('y', 'smile')]):
        o += put(126 + i * 216, 316, 1.86, key, mood, 'sprout', 3)
    for x, z, j, acc, mood in [(92, .8, 0, 'sprout', 'smile'), (226, 1.1, 3, 'sprout', 'smile'), (398, 1.5, 6, 'crown', 'happy')]:
        o += put(x, 622, z, 'g', mood, acc, j)
    o += G(s.gem_art(), transform='translate(566,618) scale(2.1)')
    c = Cam(0, 0, 14)
    s.cam = c
    ax, ay, _ = c.p(0, .5, 0)
    o += G(s.book(0, 0), transform='translate(692,592) scale(1.55) translate(%s,%s)' % (f1(-ax), f1(-ay)))
    top = s.box(-1.0, 1.0, -.5, .5, 0, .9)
    o += G(s.stone(top, random.Random(6), 'front'), transform='translate(822,590) scale(1.05) translate(-780,-350)')
    h = svg(o, 900, 720, style='position: absolute; left: 0; top: 0')
    for x, w, txt in [(40, 104, '0 顆'), (166, 120, '15 顆'), (318, 160, '30 顆戴王冠'), (516, 100, '果凍'), (640, 104, '技能書'), (768, 108, '圍牆')]:
        h += div(at(x, 660, w) + ' text-align: center; white-space: nowrap; font-size: %dpx; font-weight: 700; line-height: 1.3; color: %s' % (21 * t['big'], lab), txt)
    h += div(at(40, 414, 500) + ' font-size: %dpx; font-weight: 900; line-height: 1.3; color: %s' % (24 * t['big'], lab), '吃越多越大隻，肚子裡看得到果凍')
    return s, h


def shoot(names):
    from playwright.sync_api import sync_playwright
    os.makedirs(os.path.join(HERE, 'shots'), exist_ok=True)
    with sync_playwright() as p:
        b = p.chromium.launch(channel='chrome')
        for n, w, h in names:
            pg = b.new_page(viewport={'width': w, 'height': h})
            pg.goto('file:///' + os.path.join(OUT, n + '.dc.html').replace('\\', '/'))
            pg.wait_for_timeout(1200)
            pg.screenshot(path=os.path.join(HERE, 'shots', n + '.png'))
            pg.close()
        b.close()


if __name__ == '__main__':
    from results import RESULTS
    os.makedirs(OUT, exist_ok=True)
    todo = []
    for k, n in (('night', 'Main'), ('wood', 'StyleWood'), ('gummy', 'StyleGummy')):
        for kind, suf, w, title in ((battle_board, '', 1560, '對戰'), (closeup, 'Close', 900, '角色近看')):
            todo.append((('StyleNight' if n == 'Main' and suf else n) + suf, w, 720, title, kind, k))
    for n, title, fn in RESULTS:
        todo.append((n, 1560, 720, title, lambda k, fn=fn: fn(), 'night'))
    pick = sys.argv[1:]
    done = []
    for n, w, h, title, fn, k in todo:
        if pick and n not in pick:
            continue
        s, body = fn(k)
        with open(os.path.join(OUT, n + '.dc.html'), 'w', encoding='utf-8', newline='\n') as f:
            f.write(doc(title, w, h, body, SKIN[k]['font'], BACK[k]))
        done.append((n, w, h))
    shoot(done)
    print([(d[0], os.path.getsize(os.path.join(OUT, d[0] + '.dc.html')) // 1024) for d in done])
