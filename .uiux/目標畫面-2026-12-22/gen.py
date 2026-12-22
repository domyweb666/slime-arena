# -*- coding: utf-8 -*-
import math, random, json, os, sys

OUT = sys.argv[1]
CJK = "'PingFang TC','Microsoft JhengHei','Noto Sans TC',sans-serif"
NUM = "'Lilita One'," + CJK
IN = [(310, 96), (970, 96), (1100, 640), (180, 640)]
OUTR = [(286, 66), (994, 66), (1134, 678), (146, 678)]
SL = {'g': ('#5CDB75', '#2E9E5B', '#B4F2B0'), 'r': ('#F56166', '#B8384F', '#FFB3AE'),
      'b': ('#5C9EFA', '#3461C4', '#B5D6FF'), 'y': ('#FACC47', '#D68A22', '#FFECA3')}


def n(v):
    return ('%.1f' % v).rstrip('0').rstrip('.')


def el(tag, body='', **a):
    s = ''.join(' %s="%s"' % (k.rstrip('_').replace('_', '-'), v) for k, v in a.items())
    return '<%s%s>%s</%s>' % (tag, s, body, tag)


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def P(u, v):
    y = 96 + 544 * v
    xl, xr = 310 - 130 * v, 970 + 130 * v
    return xl + u * (xr - xl), y, 0.8 + 0.3 * v


def pts(lst):
    return ' '.join('%s,%s' % (n(x), n(y)) for x, y in lst)


def PP(lst):
    return pts([P(u, v)[:2] for u, v in lst])


def ring(colors, ol, deco=None, counts=(11, 9, 13, 9), op=1):
    o = ''
    for e in range(4):
        a0, a1, b0, b1 = OUTR[e], OUTR[(e + 1) % 4], IN[e], IN[(e + 1) % 4]
        c = counts[e]
        for i in range(c):
            q = [lerp(a0, a1, i / c), lerp(a0, a1, (i + 1) / c), lerp(b0, b1, (i + 1) / c), lerp(b0, b1, i / c)]
            o += el('polygon', points=pts(q), fill=colors[(i + e) % len(colors)], stroke=ol, stroke_width=3,
                    stroke_linejoin='round', opacity=op)
            if deco:
                cx = sum(p[0] for p in q) / 4
                cy = sum(p[1] for p in q) / 4
                o += deco(q, cx, cy)
    return o


def grid(us, vs, col, w, op=1):
    o = ''
    for v in vs:
        a, b = P(0, v), P(1, v)
        o += el('line', x1=n(a[0]), y1=n(a[1]), x2=n(b[0]), y2=n(b[1]), stroke=col, stroke_width=w, opacity=op)
    for u in us:
        a, b = P(u, 0), P(u, 1)
        o += el('line', x1=n(a[0]), y1=n(a[1]), x2=n(b[0]), y2=n(b[1]), stroke=col, stroke_width=w, opacity=op)
    return o


BODY = 'M-32,0 C-36,-30 -20,-48 0,-48 C20,-48 36,-30 32,0 C32,9 -32,9 -32,0Z'


def slime(u, v, key, name, hp, ol, shadow, acc='', face='smile', me=False, rot=0, sq=(1, 1), sh=(12, 3, .3)):
    x, y, s = P(u, v)
    c, d, l = SL[key]
    o = el('ellipse', cx=sh[0], cy=sh[1], rx=37, ry=12, fill=shadow, opacity=sh[2])
    if me:
        o += el('ellipse', cx=0, cy=2, rx=46, ry=17, fill='none', stroke='#FFF2DC', stroke_width=4, opacity=.9)
    b = el('path', d=BODY, fill=d, stroke=ol, stroke_width=4.5, stroke_linejoin='round')
    b += el('path', d=BODY, fill=c, transform='translate(-2.5,-4) scale(.9)')
    b += el('ellipse', cx=-14, cy=-33, rx=8, ry=4.5, fill=l, transform='rotate(-32 -14 -33)')
    b += el('circle', cx=-23, cy=-22, r=2.6, fill=l)
    if face == 'hurt':
        b += el('path', d='M-15,-25 L-7,-20 L-15,-15 M15,-25 L7,-20 L15,-15', fill='none', stroke=ol, stroke_width=3.2,
                stroke_linecap='round', stroke_linejoin='round')
        b += el('ellipse', cx=0, cy=-9, rx=5, ry=6, fill=ol)
    else:
        b += el('ellipse', cx=-10, cy=-20, rx=3.6, ry=5, fill=ol) + el('ellipse', cx=10, cy=-20, rx=3.6, ry=5, fill=ol)
        b += el('circle', cx=-11, cy=-22, r=1.3, fill='#fff') + el('circle', cx=9, cy=-22, r=1.3, fill='#fff')
        if face == 'angry':
            b += el('path', d='M-17,-30 L-5,-26 M17,-30 L5,-26', stroke=ol, stroke_width=3.2, stroke_linecap='round')
            b += el('path', d='M-6,-9 Q0,-14 6,-9 Q0,-5 -6,-9Z', fill=ol)
        else:
            b += el('path', d='M-5,-11 Q0,-6 5,-11', fill='none', stroke=ol, stroke_width=2.8, stroke_linecap='round')
        b += el('ellipse', cx=-19, cy=-12, rx=4.5, ry=2.6, fill=l, opacity=.8) + el('ellipse', cx=19, cy=-12, rx=4.5,
                                                                                   ry=2.6, fill=l, opacity=.8)
    b += acc
    o += el('g', b, transform='rotate(%s) scale(%s,%s)' % (rot, sq[0], sq[1]))
    o += el('rect', x=-30, y=-80, width=60, height=10, rx=5, fill=ol)
    o += el('rect', x=-27.5, y=-77.5, width=n(55 * hp), height=5, rx=2.5, fill='#5CDB75' if me else '#F56166')
    o += el('text', name, x=0, y=-87, text_anchor='middle', font_family=CJK, font_weight=900, font_size=19,
            fill='#FFF2DC', stroke=ol, stroke_width=5, paint_order='stroke', stroke_linejoin='round')
    return el('g', o, transform='translate(%s,%s) scale(%s)' % (n(x), n(y), n(s)))


def fx(u, v, ol, c1, c2='#FFF2DC'):
    x, y, s = P(u, v)
    y -= 26

    def star(r1, r2, k=11, a0=0.2):
        return pts([(x + (r1 if i % 2 == 0 else r2) * math.cos(a0 + i * math.pi / k),
                     y + (r1 if i % 2 == 0 else r2) * .8 * math.sin(a0 + i * math.pi / k)) for i in range(2 * k)])

    o = el('polygon', points=star(62, 30), fill=c1, stroke=ol, stroke_width=4, stroke_linejoin='round')
    o += el('polygon', points=star(38, 17), fill=c2)
    for dx, dy, r in ((-70, 30, 9), (-52, 44, 6), (64, 36, 8), (80, 18, 5)):
        o += el('circle', cx=n(x + dx), cy=n(y + dy), r=r, fill=c2, stroke=ol, stroke_width=2.5)
    o += el('text', '-50', x=n(x + 6), y=n(y - 62), text_anchor='middle', font_family=NUM, font_size=50, fill=c1,
            stroke=ol, stroke_width=7, paint_order='stroke', stroke_linejoin='round', transform='rotate(-8 %s %s)' % (n(x), n(y - 62)))
    return o


def speed(u, v, ol, col):
    x, y, s = P(u, v)
    o = ''
    for i, (dy, ln) in enumerate(((-58, 70), (-40, 96), (-22, 80), (-6, 58))):
        o += el('path', d='M%s,%s l-%s,%s' % (n(x - 44), n(y + dy), ln, n(ln * .32)), stroke=col, stroke_width=6 - i % 2 * 2,
                stroke_linecap='round', opacity=.85)
    return o


HEART = 'M12 21s-7-4.6-9.5-9C.6 8.4 2.6 4 6.5 4c2 0 3.6 1 5.5 3 1.9-2 3.5-3 5.5-3 3.9 0 5.9 4.4 4 8-2.5 4.4-9.5 9-9.5 9z'


def heart(sz, ol):
    return ('<svg width="%d" height="%d" viewBox="0 0 24 24" aria-hidden="true"><path d="%s" fill="#F56166" stroke="%s" '
            'stroke-width="2.4" stroke-linejoin="round"></path></svg>') % (sz, sz, HEART, ol)


def hud(t):
    ol = t['ol']
    panel = ('background:%s;border:3px solid %s;border-radius:%dpx;box-shadow:0 5px 0 %s;color:%s;font-family:%s;'
             'font-weight:900;') % (t['pbg'], t['pbd'], t['rad'], t['psh'], t['ptx'], CJK)
    rows = [('1', 'y', '夜市之王', 4, 3, False), ('2', 'g', '米粉湯', 3, 2, True), ('3', 'r', '滷蛋OuO', 2, 2, False),
            ('4', 'b', 'KO你喔', 1, 1, False)]
    o = '<div style="position:absolute;left:24px;top:20px;width:232px;padding:8px;display:flex;flex-direction:column;gap:3px;font-size:17px;%s">' % panel
    for rk, key, nm, k, lv, me in rows:
        bg = ('background:%s;color:%s;' % (t['selfbg'], t['selftx'])) if me else ''
        o += ('<div style="display:flex;align-items:center;gap:8px;padding:4px 8px;border-radius:%dpx;%s">'
              '<span style="width:12px;font-family:%s;font-size:19px">%s</span>'
              '<span style="width:22px;height:17px;border-radius:11px 11px 7px 7px;background:%s;border:2.5px solid %s;box-sizing:border-box"></span>'
              '<span style="flex:1">%s</span><span style="font-family:%s;font-size:19px">%d</span>%s'
              '<span style="font-family:%s;font-size:19px">%d</span></div>') % (
                 max(t['rad'] - 6, 6), bg, NUM, rk, SL[key][0], ol, nm, NUM, k, heart(18, ol), NUM, lv)
    o += '</div>'
    o += ('<div style="position:absolute;left:50%%;top:14px;transform:translateX(-50%%);display:flex;flex-direction:column;align-items:center;gap:8px">'
          '<div style="padding:2px 26px 4px;background:%s;border:3px solid %s;border-radius:%dpx;box-shadow:0 5px 0 %s%s;color:%s;font-family:%s;font-size:42px;line-height:1.1;letter-spacing:1px">1:58</div>'
          '<div style="padding:3px 14px;border-radius:999px;background:%s;color:%s;font-family:%s;font-weight:900;font-size:15px">先拿 11 殺，或活到最後</div></div>') % (
             t['tbg'], t['tbd'], t['rad'], t['tsh'], t.get('tglow', ''), t['ttx'], NUM, t['cap'], t['captx'], CJK)
    pill = 'display:flex;align-items:center;gap:8px;height:46px;padding:0 16px;font-size:26px;' + panel + 'font-family:%s;font-weight:400;' % NUM
    sword = ('<svg width="26" height="26" viewBox="0 0 24 24" aria-hidden="true"><path d="M22 2l-12 10 3 3L23 8z" fill="%s" stroke="%s" stroke-width="2" stroke-linejoin="round"></path>'
             '<path d="M7 12l5 5M4 20l4.500-4.500" stroke="%s" stroke-width="3" stroke-linecap="round" fill="none"></path></svg>') % (t['blade'], ol, t['ptx'])
    o += ('<div style="position:absolute;right:24px;top:20px;display:flex;align-items:center;gap:12px">'
          '<div style="%s">%s<span>3</span><span style="opacity:.6;font-size:20px">/ 11</span></div>'
          '<div style="%s">%s<span>2</span></div>'
          '<button aria-label="暫停" style="width:52px;height:52px;border-radius:50%%;background:%s;border:3px solid %s;box-shadow:0 5px 0 %s;display:flex;align-items:center;justify-content:center;gap:7px;padding:0">'
          '<span style="width:7px;height:20px;border-radius:3px;background:%s"></span><span style="width:7px;height:20px;border-radius:3px;background:%s"></span></button></div>') % (
             pill, sword, pill, heart(26, ol), t['pbg'], t['pbd'], t['psh'], t['ptx'], t['ptx'])
    o += ('<div aria-hidden="true" style="position:absolute;left:64px;bottom:44px;width:172px;height:172px;border-radius:50%%;background:%s;border:4px solid %s;box-sizing:border-box">'
          '<div style="position:absolute;left:64px;top:26px;width:78px;height:78px;border-radius:50%%;background:%s;border:3.500px solid %s;box-shadow:0 6px 0 %s;box-sizing:border-box"></div></div>') % (
             t['sbg'], t['sbd'], t['knob'], ol, t['knobsh'])
    o += ('<div aria-hidden="true" style="position:absolute;right:104px;bottom:206px;display:flex;gap:10px">'
          '<span style="width:18px;height:18px;border-radius:50%%;background:%s;border:3px solid %s;box-sizing:border-box"></span>'
          '<span style="width:18px;height:18px;border-radius:50%%;background:%s;border:3px solid %s;box-sizing:border-box"></span></div>') % (
             t['main'], ol, t['pipoff'], ol)
    slash = ('<svg width="54" height="40" viewBox="0 0 54 40" aria-hidden="true"><path d="M4 34C14 10 34 2 50 4 38 10 24 22 18 38z" fill="#FFF2DC" stroke="%s" stroke-width="3" stroke-linejoin="round"></path></svg>') % ol
    o += ('<button style="position:absolute;right:60px;bottom:56px;width:140px;height:140px;border-radius:50%%;background:%s;border:4px solid %s;box-shadow:0 8px 0 %s, inset 0 6px 0 rgba(255,255,255,.35);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:0;padding:0;color:%s;font-family:%s;font-weight:900;font-size:24px">%s<span>跳斬</span></button>') % (
        t['main'], ol, t['mainsh'], ol, CJK, slash)
    o += ('<button style="position:absolute;right:226px;bottom:40px;width:84px;height:84px;border-radius:50%%;background:%s;border:3.500px solid %s;box-shadow:0 6px 0 %s, inset 0 5px 0 rgba(255,255,255,.3);padding:0;color:#FFF2DC;font-family:%s;font-weight:900;font-size:20px;text-shadow:0 2px 0 %s">道具</button>') % (
        t['item'], ol, t['itemsh'], CJK, ol)
    return o.replace('.500px', '.5px').replace('2.500L', '2.5L').replace('4.500-4.500', '4.5-4.5')


def actors(ol, shadow, accs, cover, c1, sh=(12, 3, .3)):
    o = slime(.8, .17, 'y', '夜市之王', .8, ol, shadow, accs['y'], sh=sh)
    o += cover(.22, .3)
    o += speed(.665, .36, ol, '#FFF2DC')
    o += fx(.575, .47, ol, c1)
    o += slime(.665, .36, 'r', '滷蛋OuO', .35, ol, shadow, accs['r'], face='hurt', rot=16, sq=(.92, 1.1), sh=(sh[0] + 6, 22, sh[2]))
    x, y, s = P(.47, .53)
    o += el('ellipse', cx=n(x), cy=n(y + 2), rx=74, ry=27, fill='none', stroke='#FFF2DC', stroke_width=5, opacity=.75)
    o += slime(.47, .53, 'g', '米粉湯', .7, ol, shadow, accs['g'], face='angry', me=True, sq=(1.14, .86), sh=sh)
    o += cover(.77, .74)
    o += slime(.2, .8, 'b', 'KO你喔', 1, ol, shadow, accs['b'], sh=sh)
    return o


# ---------- A 夜市 ----------
def scene_a():
    ol = '#1A1026'
    R = random.Random(7)
    d = el('defs', el('radialGradient', el('stop', offset='0', stop_color='#FFC46B', stop_opacity='.9') +
                      el('stop', offset='1', stop_color='#FFC46B', stop_opacity='0'), id='ga') +
           el('radialGradient', el('stop', offset='0', stop_color='#FFE2A0', stop_opacity='.95') +
              el('stop', offset='.35', stop_color='#FFB347', stop_opacity='.45') +
              el('stop', offset='1', stop_color='#FFB347', stop_opacity='0'), id='gl'))
    o = d + el('rect', width=1280, height=720, fill='#1A1230')
    for i in range(70):
        o += el('circle', cx=R.randint(0, 1280), cy=R.randint(0, 720), r=R.randint(5, 22),
                fill=R.choice(['#FFB347', '#FF6B6B', '#7AD7F0', '#FFE08A']), opacity=n(R.uniform(.1, .28)))
    # 上排攤位遮雨棚
    cols = ['#E23B2E', '#2F8FB3', '#F2B632', '#E23B2E', '#3F9E62']
    for k in range(5):
        x0 = 150 + k * 196
        for j in range(10):
            o += el('rect', x=n(x0 + j * 19), y=0, width=19, height=40, fill=cols[k] if j % 2 == 0 else '#FFF2DC')
            o += el('circle', cx=n(x0 + j * 19 + 9.5), cy=40, r=9.5, fill=cols[k] if j % 2 == 0 else '#FFF2DC',
                    stroke=ol, stroke_width=2.5)
        o += el('rect', x=x0, y=-4, width=190, height=44, fill='none', stroke=ol, stroke_width=3)
    # 兩側直式招牌
    for x0, y0, txt, bg, fg in ((44, 196, '鹹酥雞', '#FFD45E', '#C2281E'), (1178, 150, '珍奶', '#FF7A9A', '#FFF2DC')):
        h = 58 * len(txt) + 20
        o += el('circle', cx=x0 + 32, cy=n(y0 + h / 2), r=n(h * .75), fill='url(#gl)', opacity=.45)
        o += el('rect', x=x0, y=y0, width=64, height=h, rx=10, fill=bg, stroke=ol, stroke_width=4)
        o += el('rect', x=x0 + 6, y=y0 + 6, width=52, height=h - 12, rx=6, fill='none', stroke='#FFF2DC', stroke_width=2.5,
                stroke_dasharray='2 8', stroke_linecap='round')
        for i, ch in enumerate(txt):
            o += el('text', ch, x=x0 + 32, y=y0 + 56 + i * 58, text_anchor='middle', font_family=CJK, font_weight=900,
                    font_size=40, fill=fg, stroke=ol, stroke_width=4, paint_order='stroke')
    for cx, cy in ((70, 470), (112, 500), (1206, 380), (1160, 410)):
        o += el('ellipse', cx=cx + 4, cy=cy + 8, rx=22, ry=13, fill='#0E0819', opacity=.5)
        o += el('ellipse', cx=cx, cy=cy, rx=22, ry=14, fill='#E23B2E', stroke=ol, stroke_width=3)
        o += el('ellipse', cx=cx, cy=cy - 1, rx=11, ry=6, fill='#B8281E')
    # 地板
    o += el('polygon', points=pts(IN), fill='#6C5484')
    o += grid([i / 8 for i in range(1, 8)], [.12, .25, .39, .54, .7, .86], '#4A3B62', 2.5)
    o += el('ellipse', cx=640, cy=370, rx=520, ry=330, fill='url(#ga)')
    o += el('polygon', points=PP([(.045, .06), (.955, .06), (.955, .94), (.045, .94)]), fill='none', stroke='#FFD45E',
            stroke_width=5, stroke_dasharray='30 16', opacity=.8, stroke_linejoin='round')
    cx, cy, _ = P(.5, .5)
    o += el('ellipse', cx=n(cx), cy=n(cy), rx=128, ry=74, fill='#FFD45E', fill_opacity=.12, stroke='#FFD45E', stroke_width=7)
    o += el('ellipse', cx=n(cx), cy=n(cy), rx=106, ry=60, fill='none', stroke='#FFD45E', stroke_width=3, stroke_dasharray='4 12',
            stroke_linecap='round')
    o += el('text', '斬', x=0, y=40, text_anchor='middle', font_family=CJK, font_weight=900, font_size=116, fill='#FFD45E',
            opacity=.85, transform='translate(%s,%s) scale(1,.6)' % (n(cx), n(cy)))
    o += el('polygon', points='310,96 970,96 974,114 306,114', fill='#1A1026', opacity=.45)

    def deco(q, cx, cy):
        return el('polygon', points=pts([lerp((cx, cy), p, .6) for p in q]), fill='none', stroke=ol, stroke_width=2, opacity=.4)

    o += ring(['#C9482B', '#D9A93A', '#3A7CA0', '#4E9160'], ol, deco)
    o += el('polygon', points='146,678 1134,678 1138,700 142,700', fill='#120B22', stroke=ol, stroke_width=3)
    # 燈串
    o += el('path', d='M150,8 Q400,96 640,60 Q880,96 1130,8', fill='none', stroke=ol, stroke_width=3)
    for i in range(1, 12):
        t = i / 12
        if t < .5:
            a, b, c = (150, 8), (400, 96), (640, 60)
            tt = t * 2
        else:
            a, b, c = (640, 60), (880, 96), (1130, 8)
            tt = (t - .5) * 2
        x = (1 - tt) ** 2 * a[0] + 2 * (1 - tt) * tt * b[0] + tt * tt * c[0]
        y = (1 - tt) ** 2 * a[1] + 2 * (1 - tt) * tt * b[1] + tt * tt * c[1]
        o += el('circle', cx=n(x), cy=n(y + 14), r=44, fill='url(#gl)', opacity=.7)
        o += el('ellipse', cx=n(x), cy=n(y + 14), rx=11, ry=13, fill='#E23B2E', stroke=ol, stroke_width=2.5)
        o += el('rect', x=n(x - 6), y=n(y), width=12, height=4, rx=2, fill='#FFD45E', stroke=ol, stroke_width=1.5)
    for (x, y) in OUTR:
        o += el('circle', cx=x, cy=y, r=120, fill='url(#gl)', opacity=.75)
        o += el('ellipse', cx=x, cy=y - 8, rx=22, ry=26, fill='#E23B2E', stroke=ol, stroke_width=3.5)
        o += el('rect', x=x - 13, y=y - 38, width=26, height=8, rx=3, fill='#FFD45E', stroke=ol, stroke_width=2.5)
        o += el('rect', x=x - 13, y=y + 14, width=26, height=8, rx=3, fill='#FFD45E', stroke=ol, stroke_width=2.5)
        o += el('ellipse', cx=x - 8, cy=y - 14, rx=5, ry=9, fill='#FF8A70')

    def parasol(u, v):
        x, y, s = P(u, v)
        r = 78 * s
        cy = y - 40 * s
        p = el('ellipse', cx=n(x + 6), cy=n(y + 4), rx=n(r * .95), ry=n(r * .42), fill='#0E0819', opacity=.45)
        p += el('line', x1=n(x), y1=n(y), x2=n(x), y2=n(cy), stroke=ol, stroke_width=6, stroke_linecap='round')
        for k in range(8):
            a0, a1 = math.radians(k * 45 + 22.5), math.radians(k * 45 + 67.5)
            p += el('polygon', points=pts([(x, cy), (x + r * math.cos(a0), cy + r * .6 * math.sin(a0)),
                                           (x + r * math.cos(a1), cy + r * .6 * math.sin(a1))]),
                    fill='#E23B2E' if k % 2 == 0 else '#FFF2DC', stroke=ol, stroke_width=2, stroke_linejoin='round')
        p += el('ellipse', cx=n(x), cy=n(cy), rx=n(r), ry=n(r * .6), fill='none', stroke=ol, stroke_width=4)
        p += el('circle', cx=n(x), cy=n(cy), r=6, fill='#FFD45E', stroke=ol, stroke_width=2.5)
        return p

    accs = {
        'g': el('path', d='M-28,-34 Q0,-47 28,-34 L29,-27 Q0,-40 -29,-27Z', fill='#FFF2DC', stroke=ol, stroke_width=2.5,
                stroke_linejoin='round') + el('path', d='M27,-33 l13,-8 l-2,11z M27,-31 l12,6 l-9,4z', fill='#FFF2DC',
                                              stroke=ol, stroke_width=2.5, stroke_linejoin='round'),
        'r': el('path', d='M-2,-47 C-2,-58 6,-62 12,-60', fill='none', stroke=ol, stroke_width=7, stroke_linecap='round') +
             el('path', d='M-2,-47 C-2,-58 6,-62 12,-60', fill='none', stroke='#4E9160', stroke_width=3.5, stroke_linecap='round') +
             el('path', d='M-9,-45 Q0,-52 9,-45 Q0,-42 -9,-45Z', fill='#4E9160', stroke=ol, stroke_width=2.5),
        'b': el('rect', x=6, y=-70, width=9, height=30, rx=2, fill='#FFF2DC', stroke=ol, stroke_width=2.5,
                transform='rotate(14 10 -45)') +
             ''.join(el('circle', cx=cx, cy=-4, r=3.6, fill='#2A1A3A', opacity=.75) for cx in (-14, -4, 6, 16)),
        'y': el('path', d='M-19,-42 L-22,-62 L-10,-52 L0,-66 L10,-52 L22,-62 L19,-42Z', fill='#FFD45E', stroke=ol,
                stroke_width=3, stroke_linejoin='round') + el('circle', cx=0, cy=-49, r=3, fill='#E23B2E'),
    }
    o += actors(ol, '#0E0819', accs, parasol, '#FFD45E', sh=(0, 4, .5))
    return o, dict(ol=ol, pbg='#24173A', pbd='#FFD45E', psh='#0E0819', ptx='#FFF2DC', rad=16, selfbg='#FFD45E',
                   selftx='#24173A', tbg='#E23B2E', tbd='#FFF2DC', tsh='#7A1712', tglow=', 0 0 28px rgba(255,170,80,.75)',
                   ttx='#FFF2DC', cap='#24173A', captx='#FFE9B8', blade='#FFF2DC', sbg='rgba(255,242,220,.12)',
                   sbd='rgba(255,242,220,.55)', knob='#FFF2DC', knobsh='#B79E7C', main='#FFB21E', mainsh='#B86A00',
                   pipoff='#4A3B62', item='#E23B2E', itemsh='#7A1712'), '#1A1230'


# ---------- B 陶土庭院補完 ----------
def scene_b():
    ol = '#2D1F25'
    R = random.Random(11)
    o = el('rect', width=1280, height=720, fill='#215462')
    for i in range(26):
        x, y, w = R.randint(0, 1280), R.randint(0, 720), R.randint(30, 80)
        o += el('path', d='M%d,%d q%d,-10 %d,0' % (x, y, w // 2, w), fill='none', stroke='#4E97A1', stroke_width=3,
                stroke_linecap='round', opacity=.55)
    for x, y, r, fl in ((70, 300, 26, 1), (112, 352, 17, 0), (1205, 300, 24, 0), (1168, 248, 15, 1), (60, 470, 18, 0),
                        (1232, 420, 19, 1), (640, 28, 16, 0), (720, 40, 11, 0)):
        o += el('circle', cx=x + 5, cy=y + 7, r=r, fill='#143842', opacity=.5)
        o += el('circle', cx=x, cy=y, r=r, fill='#3BA28B', stroke=ol, stroke_width=3)
        o += el('circle', cx=x - r * .3, cy=y - r * .3, r=n(r * .35), fill='#6CCDB2', opacity=.7)
        o += el('polygon', points=pts([(x, y), (x + r * 1.15, y - r * .2), (x + r * 1.1, y + r * .45)]), fill='#215462')
        if fl:
            o += el('circle', cx=x - 6, cy=y - 4, r=7, fill='#FFB8C8', stroke=ol, stroke_width=2.5) + el('circle', cx=x - 6, cy=y - 4, r=2.5, fill='#FACC47')
    for x, y, a in ((96, 410, 30), (1196, 200, -140)):
        o += el('g', el('path', d='M-22,0 C-12,-12 12,-12 20,0 C12,12 -12,12 -22,0Z M20,0 L34,-10 L34,10Z', fill='#F5A13B',
                        stroke=ol, stroke_width=3, stroke_linejoin='round') + el('circle', cx=-6, cy=-2, r=5, fill='#FFF2DC'),
                transform='translate(%d,%d) rotate(%d)' % (x, y, a))

    def tree(x, y, k=1.0):
        blobs = [(0, 0, 58), (-44, 22, 40), (42, 26, 42), (4, 44, 44)]
        t = ''.join(el('circle', cx=n(x + (bx + 26) * k), cy=n(y + (by + 30) * k), r=n(br * k), fill='#143842', opacity=.45) for bx, by, br in blobs)
        t += ''.join(el('circle', cx=n(x + bx * k), cy=n(y + by * k), r=n(br * k), fill='#175C52', stroke=ol, stroke_width=7) for bx, by, br in blobs)
        t += ''.join(el('circle', cx=n(x + bx * k), cy=n(y + by * k), r=n(br * k), fill='#175C52') for bx, by, br in blobs)
        t += ''.join(el('circle', cx=n(x + (bx - 7) * k), cy=n(y + (by - 8) * k), r=n(br * .78 * k), fill='#23806F') for bx, by, br in blobs)
        t += ''.join(el('circle', cx=n(x + (bx - 16) * k), cy=n(y + (by - 18) * k), r=n(br * .34 * k), fill='#3BA28B') for bx, by, br in blobs[:3])
        return t

    # 地板
    o += el('polygon', points=pts(IN), fill='#B5785A')
    vs = [0, .11, .23, .36, .5, .65, .82, 1]
    for r in range(7):
        off = 0 if r % 2 == 0 else 1 / 12
        us = [0] + [i / 6 + off for i in range(0 if off else 1, 6)] + [1]
        for i in range(len(us) - 1):
            k = R.random()
            if k < .42:
                o += el('polygon', points=PP([(us[i], vs[r]), (us[i + 1], vs[r]), (us[i + 1], vs[r + 1]), (us[i], vs[r + 1])]),
                        fill='#A86E53' if k < .3 else '#C28467')
        for u in us[1:-1]:
            a, b = P(u, vs[r]), P(u, vs[r + 1])
            o += el('line', x1=n(a[0]), y1=n(a[1]), x2=n(b[0]), y2=n(b[1]), stroke='#8F5A44', stroke_width=3)
    o += grid([], vs[1:-1], '#8F5A44', 3)
    cx, cy, _ = P(.5, .5)
    o += el('ellipse', cx=n(cx), cy=n(cy), rx=132, ry=77, fill='#D8C19B', stroke=ol, stroke_width=3.5)
    o += el('ellipse', cx=n(cx), cy=n(cy), rx=112, ry=64, fill='#C2A781', stroke='#9E845F', stroke_width=3)
    for k in range(12):
        a = math.radians(k * 30)
        o += el('circle', cx=n(cx + 122 * math.cos(a)), cy=n(cy + 70.5 * math.sin(a)), r=4, fill='#9E845F')
    o += el('polygon', points=pts([(cx, cy - 44), (cx + 62, cy), (cx, cy + 44), (cx - 62, cy)]), fill='#F5A13B', stroke=ol,
            stroke_width=3.5, stroke_linejoin='round')
    o += el('polygon', points=pts([(cx, cy - 44), (cx + 62, cy), (cx, cy + 44)]), fill='#C2672A', opacity=.55)
    o += el('polygon', points=pts([(cx, cy - 26), (cx + 36, cy), (cx, cy + 26), (cx - 36, cy)]), fill='#FFCC80')
    for u, v in ((.2, .8), (.8, .17), (.2, .17), (.8, .8)):
        x, y, s = P(u, v)
        o += el('ellipse', cx=n(x), cy=n(y), rx=n(54 * s), ry=n(22 * s), fill='none', stroke='#D8C19B', stroke_width=4,
                stroke_dasharray='14 10', opacity=.8)
    # 牆的影子、陽光、樹影
    o += el('polygon', points=PP([(0, 0), (1, 0), (1, .075), (.07, .075), (.085, 1), (0, 1)]), fill=ol, opacity=.2)
    o += el('polygon', points=PP([(.3, 0), (.44, 0), (.2, 1), (.04, 1)]), fill='#FFF2DC', opacity=.09)
    o += el('polygon', points=PP([(.62, 0), (.7, 0), (.5, 1), (.4, 1)]), fill='#FFF2DC', opacity=.07)
    for u, v, rx in ((.13, .13, 60), (.2, .2, 44), (.1, .26, 36), (.9, .9, 50), (.84, .96, 36)):
        x, y, s = P(u, v)
        o += el('ellipse', cx=n(x), cy=n(y), rx=rx, ry=n(rx * .5), fill=ol, opacity=.14)
    o += el('polygon', points='310,96 970,96 974,116 306,116', fill='#9E845F', stroke=ol, stroke_width=3, stroke_linejoin='round')

    def deco(q, cx, cy):
        return el('line', x1=n(lerp(q[0], q[3], .25)[0]), y1=n(lerp(q[0], q[3], .25)[1]), x2=n(lerp(q[1], q[2], .25)[0]),
                  y2=n(lerp(q[1], q[2], .25)[1]), stroke='#F0E0BE', stroke_width=3, opacity=.7, stroke_linecap='round')

    o += ring(['#C2A781', '#CDB48E'], ol, deco)
    o += el('polygon', points='146,678 1134,678 1138,704 142,704', fill='#9E845F', stroke=ol, stroke_width=3, stroke_linejoin='round')
    for (x, y) in OUTR:
        o += el('rect', x=x - 22, y=y - 14, width=56, height=56, rx=10, fill=ol, opacity=.3)
        o += el('rect', x=x - 30, y=y - 34, width=60, height=60, rx=10, fill='#9E845F', stroke=ol, stroke_width=3.5)
        o += el('rect', x=x - 30, y=y - 38, width=60, height=50, rx=10, fill='#D8C19B', stroke=ol, stroke_width=3.5)
        o += el('polygon', points=pts([(x, y - 30), (x + 16, y - 13), (x, y + 4), (x - 16, y - 13)]), fill='#F5A13B', stroke=ol, stroke_width=3,
                stroke_linejoin='round')
    o += tree(96, 96) + tree(1206, 78, .9) + tree(1228, 560, .7)
    LEAF = 'M0,0 C-15,-10 -13,-36 0,-46 C13,-36 15,-10 0,0Z'

    def bush(u, v):
        x, y, s = P(u, v)
        b = el('ellipse', cx=n(x + 12), cy=n(y + 6), rx=n(92 * s), ry=n(26 * s), fill=ol, opacity=.26)
        for dx, dy in ((-44, -6), (44, -2), (0, 12)):
            for ang, k, fill, hi in ((-62, 1.5, '#175C52', '#23806F'), (-24, 1.8, '#175C52', '#23806F'), (22, 1.8, '#23806F', '#3BA28B'),
                                     (60, 1.5, '#175C52', '#23806F'), (-42, 1.25, '#23806F', '#3BA28B'),
                                     (2, 1.4, '#45C29E' if dx == 0 else '#23806F', '#9AE8CF' if dx == 0 else '#3BA28B'),
                                     (40, 1.25, '#23806F', '#3BA28B')):
                b += el('g', el('path', d=LEAF, fill=fill, stroke=ol, stroke_width=n(3 / k), stroke_linejoin='round') +
                        el('path', d='M-5,-10 C-9,-20 -6,-32 0,-40', fill='none', stroke=hi, stroke_width=3, stroke_linecap='round'),
                        transform='translate(%s,%s) rotate(%d) scale(%s)' % (n(x + dx * s), n(y + dy * s), ang, n(k * s)))
        return b

    sprout = (el('path', d='M0,-47 L0,-56', stroke=ol, stroke_width=4, stroke_linecap='round') +
              el('path', d='M0,-56 C-4,-68 -18,-70 -22,-62 C-16,-54 -6,-54 0,-56Z', fill='#45C29E', stroke=ol, stroke_width=2.5, stroke_linejoin='round') +
              el('path', d='M0,-56 C4,-66 15,-68 19,-61 C13,-54 5,-54 0,-56Z', fill='#23806F', stroke=ol, stroke_width=2.5, stroke_linejoin='round'))
    crown = el('path', d='M-17,-43 L-20,-60 L-9,-51 L0,-63 L9,-51 L20,-60 L17,-43Z', fill='#F5A13B', stroke=ol, stroke_width=3, stroke_linejoin='round')
    o += actors(ol, ol, {'g': sprout, 'r': sprout, 'b': sprout, 'y': crown}, bush, '#F5A13B', sh=(16, 4, .3))
    return o, dict(ol=ol, pbg='#EAD9B8', pbd=ol, psh='#9E845F', ptx=ol, rad=14, selfbg='#5CDB75', selftx=ol,
                   tbg='#EAD9B8', tbd=ol, tsh='#9E845F', ttx=ol, cap='#2D1F25', captx='#FFF2DC', blade='#D8C19B',
                   sbg='rgba(45,31,37,.28)', sbd='rgba(255,242,220,.7)', knob='#D8C19B', knobsh='#9E845F', main='#F5A13B',
                   mainsh='#C2672A', pipoff='#9E845F', item='#9C6BE0', itemsh='#6D45AE'), '#215462'


# ---------- C 果凍甜點盤 ----------
def scene_c():
    ol = '#4A1F45'
    R = random.Random(5)
    o = el('rect', width=1280, height=720, fill='#5A2552')
    for i in range(13):
        for j in range(8):
            o += el('circle', cx=i * 104 + (52 if j % 2 else 0), cy=j * 96 + 20, r=11, fill='#6B2F62')
    for i in range(60):
        x, y = R.randint(0, 1280), R.randint(0, 720)
        o += el('rect', x=x, y=y, width=22, height=8, rx=4, fill=R.choice(['#FF7FA8', '#7FE0C2', '#FFD166', '#B58CF0', '#FFF6FA']),
                stroke=ol, stroke_width=2, transform='rotate(%d %d %d)' % (R.randint(0, 180), x, y))

    def donut(x, y, r, ice):
        t = el('circle', cx=x + 8, cy=y + 12, r=r, fill='#2E0F2B', opacity=.5)
        t += el('circle', cx=x, cy=y, r=r, fill='#EDB476', stroke=ol, stroke_width=4)
        t += el('circle', cx=x - 2, cy=y - 3, r=n(r * .82), fill=ice)
        t += el('circle', cx=x, cy=y, r=n(r * .3), fill='#5A2552', stroke=ol, stroke_width=4)
        for k in range(9):
            a = k * .7
            t += el('rect', x=n(x + r * .56 * math.cos(a) - 7), y=n(y + r * .56 * math.sin(a) - 3), width=14, height=6, rx=3,
                    fill=['#FFF6FA', '#FFD166', '#7FE0C2'][k % 3], transform='rotate(%d %s %s)' % (k * 47, n(x + r * .56 * math.cos(a)), n(y + r * .56 * math.sin(a))))
        return t

    def mint(x, y, r):
        t = el('circle', cx=x + 5, cy=y + 8, r=r, fill='#2E0F2B', opacity=.5) + el('circle', cx=x, cy=y, r=r, fill='#FFF6FA', stroke=ol, stroke_width=3.5)
        for k in range(6):
            a0, a1 = math.radians(k * 60), math.radians(k * 60 + 30)
            t += el('path', d='M%d,%d L%s,%s A%d,%d 0 0 1 %s,%s Z' % (x, y, n(x + (r - 3) * math.cos(a0)), n(y + (r - 3) * math.sin(a0)), r - 3, r - 3,
                                                                    n(x + (r - 3) * math.cos(a1)), n(y + (r - 3) * math.sin(a1))), fill='#FF5C7A')
        return t

    o += donut(72, 300, 74, '#FF8FB1') + donut(1212, 250, 66, '#9B7BE8') + mint(96, 460, 30) + mint(1190, 400, 26) + mint(700, 30, 20)
    # 地板：鬆餅格
    o += el('polygon', points=pts(IN), fill='#F5DDAA')
    us, vs = [i / 9 for i in range(1, 9)], [.11, .23, .36, .5, .65, .82]
    o += grid(us, vs, '#E3BF82', 9)
    for v in vs:
        a, b = P(0, v), P(1, v)
        o += el('line', x1=n(a[0]), y1=n(a[1] + 5), x2=n(b[0]), y2=n(b[1] + 5), stroke='#CFA35F', stroke_width=2.5)
    o += el('ellipse', cx=520, cy=250, rx=280, ry=70, fill='#fff', opacity=.28, transform='rotate(-10 520 250)')
    o += el('ellipse', cx=820, cy=520, rx=160, ry=34, fill='#fff', opacity=.16, transform='rotate(-10 820 520)')
    cx, cy, _ = P(.5, .5)
    o += el('path', d='M%s,%s c40,-80 220,-70 250,-6 c26,56 -40,92 -120,88 c-30,24 -70,10 -76,-8 c-60,-8 -80,-40 -54,-74z' % (n(cx - 124), n(cy)),
            fill='#C8742A', stroke=ol, stroke_width=4, stroke_linejoin='round')
    o += el('path', d='M%s,%s c30,-40 130,-44 170,-14' % (n(cx - 96), n(cy - 12)), fill='none', stroke='#F0B060', stroke_width=8, stroke_linecap='round')
    o += el('path', d='M%s,%s m-46,0 a46,26 0 1 1 46,26 a30,17 0 1 1 30,-17 a16,9 0 1 1 -16,-9' % (n(cx + 4), n(cy + 14)), fill='none', stroke='#8E4A14',
            stroke_width=6, stroke_linecap='round')
    o += el('polygon', points=PP([(0, 0), (1, 0), (1, .06), (.06, .06), (.07, 1), (0, 1)]), fill='#8A5A2B', opacity=.18)
    o += el('polygon', points='310,96 970,96 974,116 306,116', fill='#C94A7C', stroke=ol, stroke_width=3, opacity=.9, stroke_linejoin='round')

    def deco(q, cx, cy):
        a = lerp(lerp(q[0], q[2], .3), q[0], .1)
        return el('ellipse', cx=n(a[0]), cy=n(a[1]), rx=9, ry=4.5, fill='#fff', opacity=.75) + el('circle', cx=n(a[0] + 16), cy=n(a[1] + 1), r=2.5, fill='#fff', opacity=.75)

    o += ring(['#FF7FA8', '#B58CF0', '#7FE0C2', '#FFD166'], ol, deco, op=.94)
    o += el('polygon', points='146,678 1134,678 1138,704 142,704', fill='#8A3572', stroke=ol, stroke_width=3, stroke_linejoin='round')
    for (x, y) in OUTR:
        o += el('circle', cx=x + 6, cy=y + 2, r=32, fill='#2E0F2B', opacity=.4)
        o += el('circle', cx=x, cy=y - 8, r=32, fill='#FFF6FA', stroke=ol, stroke_width=4)
        o += el('path', d='M%d,%d m-22,0 a22,22 0 1 1 22,22 a14,14 0 1 1 14,-14 a7,7 0 1 1 -7,-7' % (x, y - 8), fill='none', stroke='#FF5C7A', stroke_width=7,
                stroke_linecap='round')

    def cotton(u, v):
        x, y, s = P(u, v)
        bl = [(-52, -24, 38), (0, -48, 46), (52, -24, 38), (-28, 0, 36), (30, 2, 38), (-80, 2, 26), (82, 4, 26)]
        c = el('ellipse', cx=n(x + 10), cy=n(y + 10), rx=n(104 * s), ry=n(26 * s), fill='#8A5A2B', opacity=.3)
        c += ''.join(el('circle', cx=n(x + bx * s), cy=n(y + by * s), r=n(br * s), fill='#FFB8D9', stroke=ol, stroke_width=7) for bx, by, br in bl)
        c += ''.join(el('circle', cx=n(x + bx * s), cy=n(y + by * s), r=n(br * s), fill='#F58FC0') for bx, by, br in bl)
        c += ''.join(el('circle', cx=n(x + (bx - 5) * s), cy=n(y + (by - 6) * s), r=n(br * .82 * s), fill='#FFB8D9') for bx, by, br in bl)
        c += ''.join(el('circle', cx=n(x + (bx - 12) * s), cy=n(y + (by - 14) * s), r=n(br * .3 * s), fill='#FFE6F2') for bx, by, br in bl[:5])
        c += el('rect', x=n(x - 5), y=n(y + 14 * s), width=10, height=n(22 * s), rx=4, fill='#FFF6FA', stroke=ol, stroke_width=3)
        return c

    accs = {
        'g': el('path', d='M-16,-44 C-22,-56 -8,-62 -4,-56 C-2,-68 14,-66 12,-55 C22,-58 24,-46 16,-44Z', fill='#FFF6FA', stroke=ol, stroke_width=3,
                stroke_linejoin='round') + el('circle', cx=2, cy=-66, r=7, fill='#FF5C7A', stroke=ol, stroke_width=2.5) +
             el('path', d='M3,-72 q4,-9 11,-9', fill='none', stroke=ol, stroke_width=2.5, stroke_linecap='round'),
        'r': el('path', d='M0,-47 q2,-14 14,-18', fill='none', stroke=ol, stroke_width=3.5, stroke_linecap='round') +
             el('path', d='M14,-65 C22,-72 32,-66 28,-58 C22,-56 16,-58 14,-65Z', fill='#7FE0C2', stroke=ol, stroke_width=2.5, stroke_linejoin='round'),
        'b': ''.join(el('rect', x=x, y=y, width=11, height=5, rx=2.5, fill=f, stroke=ol, stroke_width=1.6, transform='rotate(%d %d %d)' % (a, x, y))
                     for x, y, f, a in ((-16, -41, '#FFD166', 20), (-2, -46, '#FF7FA8', -30), (10, -41, '#FFF6FA', 40), (-8, -36, '#7FE0C2', -10), (18, -32, '#FFD166', 70))),
        'y': el('path', d='M-27,-33 C-22,-50 22,-50 27,-33 C24,-24 20,-34 14,-30 C10,-22 4,-34 -2,-29 C-8,-22 -14,-34 -19,-30 C-22,-25 -26,-28 -27,-33Z',
                fill='#8E4A14', stroke=ol, stroke_width=3, stroke_linejoin='round') + el('path', d='M-14,-42 Q0,-47 12,-43', fill='none', stroke='#C8742A',
                                                                                         stroke_width=3.5, stroke_linecap='round'),
    }
    o += actors(ol, '#8A5A2B', accs, cotton, '#FFD166', sh=(12, 4, .34))
    return o, dict(ol=ol, pbg='#FFF6FA', pbd=ol, psh='#FF7FA8', ptx=ol, rad=20, selfbg='#FFD1E3', selftx=ol,
                   tbg='#FF8FB1', tbd=ol, tsh='#C94A7C', ttx=ol, cap='#4A1F45', captx='#FFF6FA', blade='#FFF6FA',
                   sbg='rgba(255,246,250,.22)', sbd='rgba(255,246,250,.8)', knob='#FFF6FA', knobsh='#F58FC0', main='#FFD166',
                   mainsh='#D9992B', pipoff='#E7C9DA', item='#B58CF0', itemsh='#7C55C2'), '#5A2552'


def page(title, scene):
    svg, t, bg = scene()
    body = ('<svg width="1280" height="720" viewBox="0 0 1280 720" role="img" aria-label="%s" style="position:absolute;left:0;top:0;display:block">%s</svg>' % (title, svg)) + hud(t)
    return ('<!doctype html>\n<html lang="zh-Hant">\n<head>\n<meta charset="utf-8">\n<title>%s</title>\n<script src="./support.js"></script>\n</head>\n<body>\n<x-dc>\n<helmet>\n'
            '<link href="https://fonts.googleapis.com/css2?family=Lilita+One&amp;display=swap" rel="stylesheet">\n<style>\nbody{margin:0}\na{color:#666}a:hover{color:#333}\nbutton{cursor:pointer}\n</style>\n</helmet>\n'
            '<div style="width: 1280px; height: 720px; position: relative; overflow: hidden; background: %s">\n%s\n</div>\n</x-dc>\n'
            '<script type="text/x-dc" data-dc-script data-props=\'{"$preview":{"width":1280,"height":720}}\'>\nclass Component extends DCLogic {\nrenderVals() {\nreturn {};\n}\n}\n</script>\n</body>\n</html>\n') % (title, bg, body)


files = [('Main.dc.html', 'A 夜市', scene_a), ('B-courtyard.dc.html', 'B 陶土庭院補完', scene_b), ('C-dessert.dc.html', 'C 果凍甜點盤', scene_c)]
os.makedirs(os.path.join(OUT, 'project'), exist_ok=True)
for fn, title, sc in files:
    with open(os.path.join(OUT, 'project', fn), 'w', encoding='utf-8', newline='\n') as f:
        f.write(page(title, sc))
    print(fn, os.path.getsize(os.path.join(OUT, 'project', fn)))
notes = {
    'head': {'x': 0, 'y': -300, 'text': '跳斬大戰 對戰目標畫面：三個方向', 'kind': 'title1', 'maxW': 4000},
    'na': {'x': 0, 'y': 800, 'w': 620, 'fill': 'orange', 'text': 'A 夜市（推薦）\n場地是晚上的夜市空地：畫線的柏油地、塑膠籃圍牆、四角紅燈籠、頭上一串燈。掩體是攤販大陽傘。\n角色戴頭巾、插吸管、戴紙王冠。介面像招牌和燈箱。\n要重畫：場外、圍牆、地板、掩體、介面全套；要加光暈。'},
    'nb': {'x': 1360, 'y': 800, 'w': 620, 'fill': 'green', 'text': 'B 陶土庭院補完\n色票和素材都留著。補的是：場外換成池塘和樹、地板中間加石盤徽記和出生點、牆和樹的影子、兩道斜陽光、角色的長影子和頭上的小芽。\n介面改成石板色的厚按鈕。\n要重畫：場外、地板徽記、介面；其他沿用。'},
    'nc': {'x': 2720, 'y': 800, 'w': 620, 'fill': 'pink', 'text': 'C 果凍甜點盤\n場地是一片鬆餅：格子地板、果凍塊圍牆（撞到會彈）、四角棒棒糖、中間一灘焦糖。掩體是棉花糖。\n角色頂著鮮奶油、彩糖、焦糖。介面是白底粉邊的糖果按鈕。\n要重畫：全部。'},
}
idx = {'v': 3, 'createdOnFiles': {'v': 1, 'at': '2026-12-22T15:00:00Z'}, 'title': '跳斬大戰 對戰目標畫面三方向', 'launch': {'view': 'canvas'},
       'pages': [], 'boards': {}, 'order': [], 'notes': notes, 'designSystems': []}
for i, (fn, title, sc) in enumerate(files):
    idx['boards'][fn] = {'x': i * 1360, 'y': 0, 'w': 1280, 'h': 720, 'title': title}
    idx['order'].append(fn)
with open(os.path.join(OUT, 'project', 'canvas.json'), 'w', encoding='utf-8', newline='\n') as f:
    json.dump(idx, f, ensure_ascii=False)
