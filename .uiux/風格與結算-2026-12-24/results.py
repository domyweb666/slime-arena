# -*- coding: utf-8 -*-
"""結算三個版本、輸的時候、成就頁。全部用「水燈夜」的外觀畫。"""
import math, random
from lib import *
from battle import Lantern

TXT, SUB, GOLD, INK = '#F3F5FF', '#C3CDF6', '#FFDE95', '#3A1A08'
RANK = [('米粉湯', 33, 'g'), ('暴走蛋餅', 21, 'b'), ('一刀999', 12, 'r'), ('夜市之王', 4, 'y')]

st = dict(fill='none', stroke_linecap='round', stroke_linejoin='round')


def ic(kind, c):
    """成就圖案，約 48 見方，單色。"""
    L = lambda d, w=5: P(d, stroke=c, stroke_width=w, **st)
    blob = lambda x, y, k: P(BODY, fill=c, transform='translate(%s,%s) scale(%s)' % (x, y, k))
    crown = lambda x, y, k: P(CROWN, fill=c, transform='translate(%s,%s) scale(%s)' % (x, y, k))
    num = lambda t, x, y, z: '<text x="%s" y="%s" text-anchor="middle" font-size="%s" font-weight="900" fill="%s">%s</text>' % (x, y, z, c, t)
    return {
        'crown': lambda: crown(0, 74, .75),
        'hold': lambda: crown(0, 36, .46) + num('8', 0, 27, 30),
        'three': lambda: crown(-14, 60, .38) + crown(14, 60, .38) + crown(0, 30, .42),
        'clock': lambda: '<circle cx="0" cy="3" r="20" fill="none" stroke="%s" stroke-width="5"></circle>' % c + L('M0,-8L0,3L8,8M-6,-24L6,-24'),
        'alive': lambda: P('M0,-24L20,-16C20,6 12,17 0,24C-12,17 -20,6 -20,-16Z', fill=c),
        'eat': lambda: ''.join(P(JELLY, fill=c, transform='translate(%d,%d) scale(.62)' % q) for q in ((-12, 21), (12, 21), (0, -1))),
        'fridge': lambda: '<rect x="-17" y="-25" width="34" height="50" rx="6" fill="none" stroke="%s" stroke-width="5"></rect>' % c + L('M-17,-6L17,-6M-8,-17L-8,-14') + P(JELLY, fill=c, transform='translate(2,15) scale(.5)'),
        'two': lambda: L('M0,-26L0,-4M-9,-12L0,-3L9,-12') + blob(-15, 24, .27) + blob(15, 24, .27),
        'crash': lambda: blob(-15, 18, .3) + blob(17, 24, .24) + blob(17, 0, .24) + L('M-2,-16L2,-24M-6,-20L-14,-24', 4),
        'thief': lambda: crown(2, 58, .56) + L('M-22,22C-10,28 10,28 22,20M22,20L13,18M22,20L19,28', 4.6),
        'five': lambda: num('5', -7, 18, 48) + L('M16,-16L16,2M7,-7L25,-7', 5),
        'fly': lambda: blob(12, 2, .3) + L('M-24,20C-16,16 -8,12 -2,5M-26,8C-20,6 -14,4 -9,0M-14,25C-8,22 0,16 5,10', 4.4),
        'spill': lambda: blob(0, 26, .3) + ''.join(P(JELLY, fill=c, transform='translate(%d,%d) rotate(%d) scale(.34)' % q) for q in ((-20, -2, -20), (0, -15, 8), (20, -2, 24))),
        'miss': lambda: L('M-16,-16L16,16M16,-16L-16,16', 8),
        'again': lambda: L('M17,-9A20,20 0 1 0 20,6M19,-22L18,-8L4,-10', 5.6),
    }[kind]()


ACH = [('crown', '第一次戴王冠', 1), ('hold', '撐住了', 1), ('three', '連贏三場', 0), ('clock', '壓線', 1), ('alive', '一次都沒死', 0),
       ('eat', '吃到飽', 1), ('two', '一石二鳥', 2), ('crash', '撞成一團', 1), ('thief', '王冠小偷', 2), ('five', '五連殺', 0),
       ('spill', '整袋灑光', 1), ('fly', '飛最遠', 1), ('miss', '全部打空', 0), ('again', '再一場就好', 0), ('fridge', '冰箱滿了', 0)]


def lamp_art(kind, lit=True, glow=True):
    """成就水燈：原點在燈的中心。"""
    o = ''
    if lit:
        if glow:
            o += E(0, 0, 118, 104, fill='url(#warm)', opacity='.8')
        o += P('M-50,38C-34,58 34,58 50,38L42,24L-42,24Z', fill='#8A3444') + P('M-36,34L-41,-42C-18,-50 18,-50 41,-42L36,34C18,42 -18,42 -36,34Z', fill='#FFA743')
        o += P('M-26,36L-29,-45C-12,-49 12,-49 29,-45L26,36C10,40 -10,40 -26,36Z', fill='#FFD88A') + P('M-41,-42C-18,-34 18,-34 41,-42C18,-50 -18,-50 -41,-42Z', fill='#FFF3C9')
        return o + G(ic(kind, '#5A1F12'), transform='translate(0,0)')
    o += P('M-50,38C-34,58 34,58 50,38L42,24L-42,24Z', fill='#1B2350') + P('M-36,34L-41,-42C-18,-50 18,-50 41,-42L36,34C18,42 -18,42 -36,34Z', fill='#333D78') + P('M-41,-42C-18,-34 18,-34 41,-42C18,-50 -18,-50 -41,-42Z', fill='#4A5595')
    return o + ic(kind, '#8E9AD8')


def B():
    import boards
    return boards


def water(seed=1, dim=.0, lamps=True):
    s = Lantern()
    s.cam, s.rng = Cam(0, 0, 14), random.Random(seed)
    if not lamps:
        s.LAMPS = []
    return s, s.defs() + s.water() + ('<rect width="1560" height="720" fill="#070D28" opacity="%s"></rect>' % dim if dim else '')


def primary(x, y, w=300, label='再來一局'):
    b = B()
    return b.btn(b.at(x, y, w, 80) + ' border: 4px solid #FFE8AE; border-radius: 40px; background: #FFB43D; box-shadow: 0 0 40px rgba(255,160,60,.55), inset 0 -9px 0 #E98422; color: %s; font-size: 34px; font-weight: 900; line-height: 1; padding: 0 0 6px' % INK, label)


def ghost(x, y, w, label, h=60):
    b = B()
    return b.btn(b.at(x, y, w, h) + ' border: 2px solid rgba(190,205,255,.6); border-radius: 30px; background: rgba(13,20,52,.7); color: %s; font-size: 24px; font-weight: 700; line-height: 1; padding: 0' % TXT, label)


def t(x, y, w, size, txt, col=TXT, wt=900, align='left', extra=''):
    b = B()
    return b.div(b.at(x, y, w) + ' font-size: %dpx; font-weight: %d; line-height: 1.25; color: %s; text-align: %s; white-space: nowrap; %s' % (size, wt, col, align, extra), txt)


def got_row(kind, name, desc, size=104):
    b = B()
    return b.div('display: flex; align-items: center; gap: 14px', b.svg(lamp_art(kind, True, False), size, size, '-54 -54 108 112', 'flex: none; filter: drop-shadow(0 0 16px rgba(255,160,60,.75))')
                 + b.div('display: flex; flex-direction: column; gap: 2px; white-space: nowrap', b.div('font-size: 30px; font-weight: 900; line-height: 1.25; color: %s' % GOLD, name) + b.div('font-size: 22px; font-weight: 600; line-height: 1.3; color: %s' % TXT, desc)))


def nxt(kind, name, now, goal, width=360, desc=None):
    b = B()
    bar = b.div('position: relative; height: 14px; border-radius: 7px; background: rgba(150,170,255,.26); overflow: hidden', b.div('position: absolute; left: 0; top: 0; height: 14px; border-radius: 7px; background: #FFB43D; width: %.0f%%' % (100 * now / goal)))
    return b.div('display: flex; align-items: center; gap: 14px; width: %dpx' % width, b.svg(lamp_art(kind, False), 74, 74, '-54 -54 108 112', 'flex: none')
                 + b.div('flex: 1; display: flex; flex-direction: column; gap: 6px; white-space: nowrap', b.div('display: flex; justify-content: space-between; font-size: 22px; font-weight: 700; line-height: 1.25; color: %s' % TXT, '<span>%s</span><span>%d / %d</span>' % (name, now, goal)) + bar))


def head(txt):
    return B().div('font-size: 22px; font-weight: 700; line-height: 1.3; color: %s; white-space: nowrap' % SUB, txt)


def tag(x, y, name, n, s, own=False, w=200):
    b = B()
    return b.div(b.at(x - w / 2, y, w) + ' display: flex; justify-content: center',
                 b.div('display: flex; align-items: center; gap: 8px; padding: 5px 16px; border-radius: 20px; white-space: nowrap; font-size: 22px; font-weight: 700; line-height: 1.3; background: rgba(13,20,52,.86); color: %s' % ('#E9FFB0' if own else TXT), '<span>%s</span>' % name + b.gem(s, 24) + '<span>%d</span>' % n))


def stage(win):
    """場上特寫：鏡頭推近，字與按鈕疊在場上。"""
    s = Lantern()
    cam = Cam(-.2, -.4, 8.4, cx=600, cy=400)
    it = []
    rng = random.Random(3)
    big, small = (('g', 'happy', 'crown', 2.0), [('b', 'hurt', -3.75, -.1, -8), ('r', 'sad', 2.8, -2.5, 0), ('y', 'sad', 3.45, .9, 6)]) if win else \
                 (('g', 'sad', 'sprout', 1.75), [('r', 'happy', 2.75, -1.9, 0), ('b', 'smile', -3.75, -.1, 0), ('y', 'sad', 3.45, 1.3, 8)])
    it.append((1.3, lambda q: q.slime(-.3, 0, 1.25, big[0], big[3], big[1], big[2], 0, jelly=6 if win else 2)))
    for key, mood, x, z, rot in small:
        it.append((z, lambda q, key=key, mood=mood, x=x, z=z, rot=rot: q.slime(x, 0, z, key, 1.3 if key == 'r' and not win else 1.0, mood, 'crown' if key == 'r' and not win else 'sprout', rot, jelly=6 if key == 'r' and not win else 1)))
    spots = [(-4.6, 2.3), (-2.7, 2.7), (1.7, 2.6), (4.6, 2.6), (4.5, -1.2), (-2.4, -1.7)] if win else [(-4.4, 2.2), (2.0, 2.7)]
    for x, z in spots:
        it.append((z, lambda q, x=x, z=z, r=rng.uniform(-30, 30): q.gem(x, 0, z, r, 1.0)))
    top = []
    if win:
        for x, y, z in [(-1.75, 3.9, 0), (.75, 5.2, 0), (4.3, 4.9, 0)]:
            top.append(lambda q, x=x, y=y, z=z, r=rng.uniform(-50, 50): q.gem(x, y, z, r, 1.0))
    a, b_, k = cam.p(-.3, 0, 1.2)
    ground = [lambda q: P(path(circle3(cam, -.3, 1.2, 2.6)), fill='#FFD27A' if win else '#7BE05A', opacity='.2'), lambda q: P(path(circle3(cam, -.3, 1.2, 2.2)), fill='none', stroke='#FFDE95' if win else '#C9FF9A', stroke_width=5, opacity='.85')]
    o = s.scene(cam, {'items': it, 'ground': ground, 'top': top})
    o += '<defs><linearGradient id="rt" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#0A1030" stop-opacity="0"></stop><stop offset=".3" stop-color="#0A1030" stop-opacity=".88"></stop><stop offset="1" stop-color="#0A1030" stop-opacity=".95"></stop></linearGradient><linearGradient id="lt" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#0A1030" stop-opacity=".88"></stop><stop offset="1" stop-color="#0A1030" stop-opacity="0"></stop></linearGradient></defs>'
    o += '<rect x="880" width="680" height="720" fill="url(#rt)"></rect><rect width="470" height="720" fill="url(#lt)"></rect>'
    return s, cam, o


def res_stage():
    b = B()
    s, cam, o = stage(True)
    h = b.bg(o)
    h += t(112, 34, 420, 92, '你贏了!', '#FFE9A8', extra='line-height: 1.15') + t(116, 146, 420, 26, '王冠撐滿 8 秒', TXT, 700)
    for (name, n, key), (x, z) in zip(RANK, [(-.3, 1.2), (-3.75, -.1), (2.8, -2.5), (3.45, .9)]):
        a, q, _ = cam.p(x, 0, z)
        h += tag(a, q + (26 if key == 'g' else 16), name, n, s, key == 'g')
    side = head('拿到 2 個成就') + got_row('thief', '王冠小偷', '打倒戴王冠的人') + got_row('two', '一石二鳥', '一下砸中兩隻')
    h += b.div(b.at(1062, 40, 386) + ' display: flex; flex-direction: column; gap: 14px', side)
    h += b.div(b.at(1062, 356, 386) + ' display: flex; flex-direction: column; gap: 10px', head('快拿到了') + nxt('three', '連贏三場', 2, 3, 386))
    h += primary(1062, 494, 386) + ghost(1062, 594, 185, '成就') + ghost(1263, 594, 185, '回主畫面')
    return s, h


def res_lose():
    b = B()
    s, cam, o = stage(False)
    h = b.bg(o)
    h += t(112, 34, 420, 92, '第 3 名', TXT, extra='line-height: 1.15') + t(116, 146, 420, 26, '再 9 顆就有王冠了', GOLD, 700)
    for name, n, key, x, z in [('米粉湯', 21, 'g', -.3, 1.2), ('一刀999', 34, 'r', 2.75, -1.9), ('暴走蛋餅', 24, 'b', -3.75, -.1), ('夜市之王', 6, 'y', 3.45, 1.3)]:
        a, q, _ = cam.p(x, 0, z)
        h += tag(a, q + (24 if key == 'g' else 14), name, n, s, key == 'g')
    h += b.div(b.at(1062, 40, 386) + ' display: flex; flex-direction: column; gap: 14px', head('拿到 1 個成就') + got_row('spill', '整袋灑光', '被打倒時噴出 15 顆'))
    h += b.div(b.at(1062, 238, 386) + ' display: flex; flex-direction: column; gap: 12px', head('快拿到了') + nxt('fridge', '冰箱滿了', 940, 1000, 386) + nxt('again', '再一場就好', 46, 50, 386))
    h += primary(1062, 494, 386) + ghost(1062, 594, 185, '成就') + ghost(1263, 594, 185, '回主畫面')
    return s, h


def jar(s, x, y, n, key, rank):
    """果凍罐：罐底中心在 (x, y)，裡面真的裝 n 顆。"""
    w, hh, rng = 96, 292, random.Random(n)
    o = E(x, y + 4, 106, 22, fill='#070C26', opacity='.6') + E(x, y - 20, 170, 90, fill='url(#teal)', opacity='%.2f' % (.25 + n / 45))
    glass = 'M%d,%dL%d,%dC%d,%d %d,%d %d,%dL%d,%dC%d,%d %d,%d %d,%dZ' % (x - w, y - hh, x - w, y - 26, x - w, y, x - w + 10, y + 4, x - w + 30, y + 4, x + w - 30, y + 4, x + w - 10, y + 4, x + w, y, x + w, y - 26)
    glass = 'M%d,%dL%d,%dQ%d,%d %d,%dL%d,%dQ%d,%d %d,%dL%d,%dZ' % (x - w, y - hh, x - w, y - 26, x - w, y + 4, x - w + 30, y + 4, x + w - 30, y + 4, x + w, y + 4, x + w, y - 26, x + w, y - hh)
    o += P(glass, fill='#0C1540', opacity='.78')
    for i in range(n):
        r, c = divmod(i, 5)
        off = 7 if r % 2 else -4
        o += G(s.gem_art(), transform='translate(%s,%s) rotate(%d) scale(1.06)' % (f1(x - 70 + c * 35 + off * .6 + rng.uniform(-2, 2)), f1(y - 9 - r * 33 + rng.uniform(-2, 2)), rng.randint(-13, 13)))
    o += P(glass, fill='#BFD6FF', opacity='.1') + P(glass, fill='none', stroke='#BFD0FF', stroke_width=5, opacity='.85')
    o += P('M%d,%dL%d,%d' % (x - w + 15, y - hh + 34, x - w + 15, y - 60), stroke='#fff', stroke_width=8, stroke_linecap='round', opacity='.5')
    # 30 顆的線
    ly = y - 9 - 6 * 33 + 13
    o += P('M%d,%dL%d,%d' % (x - w + 4, ly, x + w - 4, ly), stroke='#FFDE95', stroke_width=3, stroke_dasharray='9 8', opacity='.95')
    o += E(x, y - hh, w + 8, 20, fill='#8A3444') + E(x, y - hh - 7, w + 8, 20, fill='#C4576A')
    z = 1.3 if rank == 1 else .98
    o += E(x, y - hh - 30, 130 * z, 84 * z, fill='url(#h%s)' % key, opacity='.8')
    return o + G(s.body(key, 'happy' if rank == 1 else ['', '', 'smile', 'sad', 'hurt'][rank], 'crown' if rank == 1 else 'sprout', 2), transform='translate(%d,%d) scale(%s)' % (x, y - hh - 12, z))


def res_jars():
    b = B()
    keep, Lantern.LAMPS = Lantern.LAMPS, [q for q in Lantern.LAMPS if q[0] < 0 or q[1] > 6]
    s, o = water(4, .35)
    Lantern.LAMPS = keep
    xs = [230, 456, 682, 908]
    base = 610
    o += P('M96,%d C300,%d 840,%d 1040,%d L1040,720 L96,720Z' % (base + 6, base - 18, base - 18, base + 6), fill='#0A1236', opacity='.0')
    for (name, n, key), x, i in zip(RANK, xs, range(1, 5)):
        o += jar(s, x, base, n, key, i)
    h = b.bg(o)
    a = 230
    for (name, n, key), x in zip(RANK, xs):
        h += b.div(b.at(x - 105, base + 26, 210) + ' text-align: center; white-space: nowrap; line-height: 1.25; font-size: 26px; font-weight: 900; color: %s' % ('#E9FFB0' if key == 'g' else TXT), '%s　%d' % (name, n))
    h += t(470, 30, 540, 76, '你贏了!', '#FFE9A8', extra='line-height: 1.15') + t(474, 122, 540, 26, '第一個把罐子裝過線，還撐了 8 秒', TXT, 700)
    two = ''.join(b.div('display: flex; flex-direction: column; align-items: center; gap: 4px; white-space: nowrap', b.svg(lamp_art(k, True, False), 150, 156, '-54 -54 108 112', 'filter: drop-shadow(0 0 22px rgba(255,160,60,.8))')
                        + b.div('font-size: 28px; font-weight: 900; line-height: 1.25; color: %s' % GOLD, nm) + b.div('font-size: 21px; font-weight: 600; line-height: 1.3; color: %s' % TXT, d)) for k, nm, d in (('thief', '王冠小偷', '打倒戴王冠的人'), ('two', '一石二鳥', '一下砸中兩隻')))
    h += b.div(b.at(1076, 36, 372) + ' display: flex; flex-direction: column; gap: 12px', head('拿到 2 個成就') + b.div('display: flex; justify-content: space-between', two))
    h += b.div(b.at(1076, 368, 372), nxt('three', '連贏三場', 2, 3, 372))
    h += primary(1076, 484, 372) + ghost(1076, 586, 178, '成就') + ghost(1270, 586, 178, '回主畫面')
    return s, h


def res_story():
    b = B()
    s, o = water(9, .62, False)
    X, Y = lambda sec: 150 + sec / 72 * 1010, lambda n: 516 - n / 36 * 318
    data = {'y': [(0, 0), (6, 3), (13, 7), (20, 5), (28, 9), (36, 11), (43, 6), (52, 8), (60, 5), (66, 4), (72, 4)],
            'r': [(0, 0), (6, 5), (12, 10), (19, 16), (26, 22), (33, 28), (38, 31), (43, 31), (44.5, 20), (52, 21), (57, 14), (64, 12), (72, 12)],
            'b': [(0, 0), (7, 4), (15, 9), (23, 13), (30, 9), (38, 12), (46, 15), (54, 18), (63, 20), (72, 21)],
            'g': [(0, 0), (6, 2), (12, 6), (18, 9), (24, 6), (31, 11), (38, 16), (43, 18), (47, 24), (52, 26), (57, 29), (64, 31), (72, 33)]}
    o += '<rect x="%s" y="176" width="%s" height="340" fill="#FFB43D" opacity=".16"></rect>' % (f1(X(64)), f1(X(72) - X(64)))
    o += P('M150,516L1160,516', stroke='#8E9AD8', stroke_width=3, stroke_linecap='round') + P('M150,%s L1160,%s' % (f1(Y(30)), f1(Y(30))), stroke='#FFDE95', stroke_width=3, stroke_dasharray='4 12', stroke_linecap='round')
    for key in 'yrbg':
        d = 'M' + 'L'.join('%s,%s' % (f1(X(a)), f1(Y(n))) for a, n in data[key])
        c = s.hues[key][0]
        if key == 'g':
            o += P(d, stroke=c, stroke_width=26, opacity='.24', **st)
        o += P(d, stroke=c, stroke_width=11 if key == 'g' else 5, opacity='1' if key == 'g' else '.85', **st)
    for key in 'yrbg':
        a, n = data[key][-1]
        z = .82 if key == 'g' else .5
        o += E(X(a) + 10, Y(n), 80 * z, 66 * z, fill='url(#h%s)' % key) + G(s.body(key, 'happy' if key == 'g' else 'sad', 'crown' if key == 'g' else 'sprout', 2), transform='translate(%s,%s) scale(%s)' % (f1(X(a) + 10), f1(Y(n) + 38 * z), z))
    px, py = X(43.4), Y(31)
    o += '<circle cx="%s" cy="%s" r="13" fill="#FF6B70" stroke="#fff" stroke-width="5"></circle>' % (f1(px), f1(py))
    o += G(P(CROWN, fill='#FFC23D', stroke='#8A3E12', stroke_width=4), transform='translate(%s,%s) rotate(24) scale(.55)' % (f1(px + 44), f1(py + 40)))
    h = b.bg(o)
    h += t(112, 26, 420, 76, '你贏了!', '#FFE9A8', extra='line-height: 1.15') + t(436, 58, 700, 26, '一刀999 的王冠被你打掉，換你戴到最後', TXT, 700)
    h += t(px - 330, py - 62, 330, 24, '你砸中一刀999', '#FFD0B8', 900, 'right') + t(150, Y(30) - 34, 200, 20, '30 顆戴王冠', GOLD, 700)
    h += t(150, 524, 200, 20, '開場', SUB, 600) + t(X(64), 524, X(72) - X(64), 20, '撐 8 秒', GOLD, 700, 'center')
    for name, n, key in RANK:
        h += t(1232, Y(n) - 17, 220, 26 if key == 'g' else 22, '%s　%d' % (name, n), '#E9FFB0' if key == 'g' else TXT, 900 if key == 'g' else 700)
    h += b.div(b.at(112, 566, 700) + ' display: flex; gap: 40px; align-items: center', got_row('thief', '王冠小偷', '打倒戴王冠的人', 108) + got_row('two', '一石二鳥', '一下砸中兩隻', 108))
    h += ghost(872, 594, 118, '成就') + ghost(1006, 594, 146, '回主畫面') + primary(1168, 584, 280)
    return s, h


def ach_wall():
    b = B()
    s, o = water(12, .42, False)
    pos = []
    for i, (k, name, lit) in enumerate(ACH):
        r, c = divmod(i, 5)
        x, y = 262 + c * 259, 176 + r * 172
        pos.append((x, y))
        if lit:
            for j in range(3):
                o += E(x + (-1) ** j * 3, y + 58 + j * 7, 26 - j * 6, 2.6, fill='#FFB65C', opacity='%.2f' % (.5 - j * .13))
        if name == '王冠小偷':
            o += '<rect x="%s" y="%s" width="196" height="166" rx="24" fill="#FFB43D" opacity=".17"></rect><rect x="%s" y="%s" width="196" height="166" rx="24" fill="none" stroke="#FFDE95" stroke-width="3"></rect>' % (f1(x - 98), f1(y - 62), f1(x - 98), f1(y - 62))
        o += G(lamp_art(k, bool(lit)), transform='translate(%s,%s)' % (f1(x), f1(y)))
        if lit == 2:
            o += '<circle cx="%s" cy="%s" r="10" fill="#FF6B70" stroke="#fff" stroke-width="3"></circle>' % (f1(x + 42), f1(y - 40))
    h = b.bg(o) + ghost(112, 24, 132, '返回', 56)
    h += t(480, 24, 600, 40, '成就　9 / 15', '#FFE9A8', 900, 'center')
    for (k, name, lit), (x, y) in zip(ACH, pos):
        h += t(x - 120, y + 62, 240, 23, name, TXT if lit else '#A9B4E6', 700, 'center')
    h += t(280, 652, 1000, 26, '王冠小偷：打倒戴王冠的人', GOLD, 700, 'center')
    return s, h


RESULTS = [('ResultStage', 'A 場上慶祝', res_stage), ('ResultJars', 'B 果凍罐', res_jars), ('ResultStory', 'C 這場怎麼贏的', res_story),
           ('ResultLose', 'A 輸的時候', res_lose), ('Achievements', '成就頁', ach_wall)]
