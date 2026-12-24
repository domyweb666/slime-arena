# -*- coding: utf-8 -*-
import math, random
from lib import *

ORDER = ['g', 'b', 'r', 'y']


class Style:
    hues = {}          # 角色 key -> (本色, 暗, 亮, 描邊)

    def scene(s, cam, cast, props=True):
        s.cam, s.rng = cam, random.Random(7)
        o = s.defs() + s.water() + s.plinth() + s.floor()
        o += s.wall_run('back') + s.wall_run('left') + s.wall_run('right')
        for d in cast.get('ground', []):
            o += d(s)
        items = sorted(cast['items'], key=lambda t: t[0])
        o += ''.join(d(s) for _, d in items)
        o += s.wall_run('front') + s.posts() + ''.join(d(s) for d in cast.get('top', [])) + s.finish()
        return o

    # ---- 場地 ----
    def box(s, x0, x1, z0, z1, y0, y1, r=5):
        c = s.cam.p
        top = [c(x0, y1, z0), c(x1, y1, z0), c(x1, y1, z1), c(x0, y1, z1)]
        fr = [c(x0, y1, z1), c(x1, y1, z1), c(x1, y0, z1), c(x0, y0, z1)]
        sd = None
        if x1 < s.cam.fx:
            sd = [c(x1, y1, z0), c(x1, y1, z1), c(x1, y0, z1), c(x1, y0, z0)]
        elif x0 > s.cam.fx:
            sd = [c(x0, y1, z0), c(x0, y1, z1), c(x0, y0, z1), c(x0, y0, z0)]
        return [q and [p[:2] for p in q] for q in (top, fr, sd)]

    def wall_run(s, side):
        rng = random.Random({'back': 3, 'front': 11, 'left': 5, 'right': 23}[side])
        st = wall_stones(rng, -7.2, 7.2)
        o = ''
        for a, b, h in st:
            j = rng.uniform(-.06, .06)
            if side in ('back', 'front'):
                z0, z1 = (-9 + j, -8.02) if side == 'back' else (8.02, 9 + j)
                o += s.stone(s.box(a + .03, b - .03, z0, z1, 0, h), rng, side)
            else:
                x0, x1 = (-9 + j, -8.02) if side == 'left' else (8.02, 9 + j)
                o += s.stone(s.box(x0, x1, a + .03, b - .03, 0, h), rng, side)
        return o

    def posts(s):
        return ''.join(s.post(x, z) for z in (-8.5, 8.5) for x in (-8.5, 8.5))


def wedge(cam, x, z, r0, r1, a, w, y=0.02):
    q = [(r0, a - w), (r1, a - w * .35), (r1, a + w * .35), (r0, a + w)]
    return [cam.p(x + math.cos(t) * r, y, z + math.sin(t) * r)[:2] for r, t in q]


# ================= 木版畫 =================
class Woodblock(Style):
    ink = '#1B2238'
    hues = {'g': ('#8DB33A', '#54752A', '#D3DE8C'), 'r': ('#DB4B32', '#93261F', '#F4A583'),
            'b': ('#3F78B0', '#1F4478', '#A9CBDD'), 'y': ('#EFB935', '#B9781C', '#FBE59B')}
    paper = '#F2E4C4'

    def defs(s):
        return ('<defs><linearGradient id="bokashi" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#142A57"></stop>'
                '<stop offset=".34" stop-color="#24508B"></stop><stop offset=".75" stop-color="#3C79A8"></stop><stop offset="1" stop-color="#2A5C93"></stop></linearGradient>'
                '<filter id="grain" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".9 .35" numOctaves="2" seed="4"></feTurbulence>'
                '<feColorMatrix values="0 0 0 0 .22  0 0 0 0 .16  0 0 0 0 .1  0 0 0 -1.5 .92"></feColorMatrix></filter>'
                '<filter id="wob" x="-.05" y="-.05" width="1.1" height="1.1"><feTurbulence type="fractalNoise" baseFrequency=".035" numOctaves="2" seed="9"></feTurbulence>'
                '<feDisplacementMap in="SourceGraphic" scale="3.4"></feDisplacementMap></filter></defs>')

    def water(s):
        o = '<rect width="1560" height="720" fill="url(#bokashi)"></rect>'
        rng, c = random.Random(2), s.cam.p
        lines = ''
        for k in range(30):
            z = -11.5 + k * .78
            ph = rng.uniform(0, 6)
            pts = [c(-21 + i * 1.4, 0, z + .42 * math.sin(i * .8 + ph) + .25 * math.sin(i * .37 + k))[:2] for i in range(31)]
            lines += P(smooth(pts), stroke_width=rng.choice([1.6, 2.4, 3.6]), stroke_dasharray='%d %d' % (rng.randint(150, 420), rng.randint(14, 70)))
        o += G(lines, fill='none', stroke='#CFE0D2', stroke_linecap='round', opacity='.62')
        # 浪花捲
        for x, z, k in [(-12.2, -5.6, 1), (12.5, -3.4, .9), (-13.6, 3.0, 1.15), (13.3, 5.0, 1.1), (-11.3, 7.2, .8), (11.6, -8.4, .8)]:
            a, b, sc = c(x, 0, z)
            sc = sc / 48 * k
            cur = ''.join(P('M%d,0A%d,%d 0 0 1 %d,0' % (-r, r, r, r)) for r in (46, 34, 22, 10))
            cur = P('M-52,4C-60,-34 -30,-58 0,-54C32,-58 62,-32 52,4Z', fill='#2C5F96', stroke='none') + cur
            o += G(cur + G(cur, transform='translate(64,20) scale(.72)'), fill='none', stroke=s.paper, stroke_width=3.4, stroke_linecap='round',
                   transform='translate(%s,%s) scale(%s,%s)' % (f1(a), f1(b), f1(sc), '%.2f' % (sc * .8)))
        o += s.lilies() + s.koi(-11.9, .2, -18) + s.koi(12.7, .9, 160)
        return o

    def lilies(s):
        o = ''
        for x, z, r, fl in [(-10.9, -7.7, .62, 1), (-12.2, -8.3, .42, 0), (-10.7, 2.6, .5, 0), (-11.8, 5.2, .66, 1), (11.1, -6.2, .6, 0),
                            (12.2, -5.7, .42, 1), (10.9, 3.0, .5, 1), (12.1, 7.4, .6, 0), (-14.6, -2.9, .5, 0), (14.9, 2.6, .5, 0)]:
            n = 26
            pts = [s.cam.p(x + math.cos(.5 + i / n * 5.7) * r, 0, z + math.sin(.5 + i / n * 5.7) * r)[:2] for i in range(n)]
            ctr = s.cam.p(x, 0, z)
            sh = [(a + 6, b + 6) for a, b in pts]
            o += P(path(sh + [(ctr[0] + 6, ctr[1] + 6)]), fill=s.ink, opacity='.5') + P(path(pts + [ctr[:2]]), fill='#6C9440', stroke=s.ink, stroke_width=3, stroke_linejoin='round')
            for i in (4, 9, 14, 19):
                o += P(path([ctr[:2], ((pts[i][0] * .8 + ctr[0] * .2), (pts[i][1] * .8 + ctr[1] * .2))], False), stroke='#3E6130', stroke_width=2)
            if fl:
                k = r * ctr[2] / 46
                o += G(''.join(P('M0,0C-9,-10 -6,-24 0,-28C6,-24 9,-10 0,0Z', transform='rotate(%d)' % a) for a in (-72, -36, 0, 36, 72)), fill='#F2B7A2', stroke=s.ink, stroke_width=2.4,
                       transform='translate(%s,%s) scale(%s)' % (f1(ctr[0]), f1(ctr[1]), f1(k)))
        return o

    def koi(s, x, z, rot):
        a, b, k = s.cam.p(x, 0, z)
        body = P('M-46,0C-34,-15 0,-17 24,-7L46,-17L40,0L46,17L24,7C0,17 -34,15 -46,0Z', fill='#F6E9CC', stroke=s.ink, stroke_width=3)
        body += P('M-30,-8C-18,-15 -8,-12 -6,-2C-14,8 -26,6 -30,-8ZM4,-11C16,-11 22,-6 22,2C12,8 4,2 4,-11Z', fill='#DB4B32')
        return G(body, transform='translate(%s,%s) rotate(%d) scale(%.2f)' % (f1(a), f1(b), rot, k / 60))

    def plinth(s):
        c = s.cam.p
        foam = [c(x, 0, z)[:2] for x, z in [(-9.9, -9.9), (-4, -10.1), (3, -9.9), (9.9, -10.1), (10.1, -3), (9.9, 4), (10.1, 10), (0, 10.1), (-10, 10), (-9.9, 3), (-10.1, -4)]]
        o = P(smooth(foam, True), fill='#CFE0D2') + P(smooth(foam, True), fill='none', stroke='#CFE0D2', stroke_width=9, stroke_dasharray='30 16', stroke_linecap='round')
        base = [c(*p)[:2] for p in [(-9.55, .1, -9.5), (9.55, .1, -9.5), (9.55, .1, 9.5), (-9.55, .1, 9.5)]]
        return o + P(path(base), fill='#566073', stroke=s.ink, stroke_width=4)

    def floor(s):
        c, rng = s.cam.p, random.Random(4)
        q = [c(*p)[:2] for p in [(-8.1, 0, -8.1), (8.1, 0, -8.1), (8.1, 0, 8.1), (-8.1, 0, 8.1)]]
        o = P(path(q), fill='#C9AE7F')
        for x0, x1, z0, z1 in flagstones(rng):
            g = .05
            pts = [c(x + rng.uniform(-.05, .05), 0, z + rng.uniform(-.05, .05))[:2] for x, z in [(x0 + g, z0 + g), (x1 - g, z0 + g), (x1 - g, z1 - g), (x0 + g, z1 - g)]]
            o += P(round_poly(pts, 9), fill=rng.choice(['#EFDFBB', '#EBD9B1', '#E6D2A6', '#F1E3C3', '#E9D5AE']), stroke='#8F7550', stroke_width=1.6)
            if rng.random() < .42:   # 刻痕
                x, z = rng.uniform(x0 + .3, x1 - .7), rng.uniform(z0 + .3, z1 - .3)
                for i in range(3):
                    a, b = c(x + i * .1, 0, z + i * .13), c(x + .55 + i * .08, 0, z + i * .13 + .05)
                    o += P(path([a[:2], b[:2]], False), stroke='#B99B6A', stroke_width=2, stroke_linecap='round')
        # 中央圖樣：水波家紋
        o += P(path(circle3(s.cam, 0, 0, 2.15)), fill='#C6503A') + P(path(circle3(s.cam, 0, 0, 1.95)), fill='none', stroke=s.paper, stroke_width=4)
        for r in (1.5, 1.05, .6):
            for a in (0, 2.09, 4.19):
                pts = [c(math.cos(a + t * .18) * r, 0, math.sin(a + t * .18) * r)[:2] for t in range(10)]
                o += P(smooth(pts), fill='none', stroke=s.paper, stroke_width=7, stroke_linecap='round')
        # 牆影
        o += P(path([c(*p)[:2] for p in [(-8.1, 0, -8.1), (8.1, 0, -8.1), (8.1, 0, -7.2), (-7.2, 0, -7.2), (-7.2, 0, 8.1), (-8.1, 0, 8.1)]]), fill=s.ink, opacity='.26')
        return o

    def stone(s, b, rng, side):
        top, fr, sd = b
        t = rng.choice(['#8E99A3', '#7F8B98', '#9BA49F', '#87929B'])
        st = dict(stroke=s.ink, stroke_width=3.6, stroke_linejoin='round')
        o = P(round_poly(fr, 7), fill=mix(t, s.ink, .5), **st)
        if sd:
            o += P(round_poly(sd, 7), fill=mix(t, s.ink, .38), **st)
        o += P(round_poly(top, 9), fill=t, **st)
        cx, cy = sum(p[0] for p in top) / 4, sum(p[1] for p in top) / 4
        if rng.random() < .6:
            o += P('M%s,%sl%d,2m-%d,5l%d,1' % (f1(cx - 14), f1(cy - 3), rng.randint(14, 26), rng.randint(12, 20), rng.randint(8, 16)), stroke='#C7CDBF', stroke_width=2.6, stroke_linecap='round', fill='none')
        if rng.random() < .3:
            p, q = top[0], top[1]
            m = [(p[0] + 2, p[1] + 1), (p[0] + (q[0] - p[0]) * .55, p[1] + 1), (p[0] + (q[0] - p[0]) * .4, p[1] + 9), (p[0] + (q[0] - p[0]) * .15, p[1] + 14)]
            o += P(smooth(m, True), fill='#6C9440')
        return o

    def post(s, x, z):
        c = s.cam.p
        o = ''
        st = dict(stroke=s.ink, stroke_width=4, stroke_linejoin='round')
        for w, y0, y1, col in [(.62, 0, 1.0, '#7F8B98'), (.48, 1.0, 1.65, '#F3C65A'), (.82, 1.65, 1.95, '#C6503A'), (.5, 1.95, 2.2, '#C6503A')]:
            top, fr, sd = s.box(x - w, x + w, z - w, z + w, y0, y1)
            o += P(path(fr), fill=mix(col, s.ink, .28 if col != '#F3C65A' else 0), **st)
            if sd:
                o += P(path(sd), fill=mix(col, s.ink, .42 if col != '#F3C65A' else .12), **st)
            o += P(path(top), fill=col, **st)
        return o

    def shadow(s, x, z, r, op=.5):
        o, c = '', s.cam.p   # 影子用一排刻線
        for i in range(7):
            t = -1 + (i + .5) * 2 / 7
            w = math.sqrt(1 - t * t) * r
            a, b = c(x + .42 - w, 0, z + .28 + t * r * .7), c(x + .42 + w, 0, z + .28 + t * r * .7)
            o += P(path([a[:2], b[:2]], False), stroke=s.ink, stroke_width=4.4, stroke_linecap='round', opacity=op)
        return o

    def slime(s, x, y, z, key, size=1.0, mood='smile', acc='sprout', rot=0, sq=(1, 1), jelly=3, shadow=True):
        a, b, k = s.cam.p(x, y, z)
        return (s.shadow(x, z, .82 * size) if shadow else '') + G(s.body(key, mood, acc, jelly), transform='translate(%s,%s) rotate(%d) scale(%.3f,%.3f)' % (f1(a), f1(b), rot, k / 56 * size * sq[0], k / 56 * size * sq[1]))

    def body(s, key, mood='smile', acc='sprout', jelly=3):
        c, d, l = s.hues[key]
        o = P(BODY, fill=s.ink, transform='translate(2.5,3) scale(1.075,1.06)')
        o += P(BODY, fill=c)
        o += P('M50,-16C53,-60 29,-86 8,-86C36,-70 42,-30 14,-4C0,6 -30,2 -47,-6C-42,5 -22,7 0,7C35,7 49,3 50,-16Z', fill=d)
        o += ''.join(P('M%d,%dL%d,%d' % (26 - i * 5, -68 + i * 11, 43 - i * 2, -62 + i * 11), stroke=c, stroke_width=3, stroke_linecap='round') for i in range(5))
        o += P('M-38,-46C-36,-64 -24,-74 -12,-77C-22,-68 -29,-58 -31,-44Z', fill=l) + E(-35, -34, 3.4, 4.6, fill=l)
        o += face(mood, s.ink, 1.1, s.paper)
        o += E(-32, -21, 7, 4, fill='#DB4B32' if key != 'r' else '#F4A583', opacity='.75') + E(32, -21, 7, 4, fill='#DB4B32' if key != 'r' else '#F4A583', opacity='.75')
        if acc == 'crown':
            o += P(CROWN, fill='#EFB935', stroke=s.ink, stroke_width=5, stroke_linejoin='round') + P('M-24,-86C-8,-82 8,-82 24,-86', stroke='#B9781C', stroke_width=4, fill='none') + E(0, -92, 5, 6, fill='#DB4B32')
        elif acc:
            o += P(SPROUT[0], fill='none', stroke=s.ink, stroke_width=5, stroke_linecap='round') + P(SPROUT[1], fill='#6C9440', stroke=s.ink, stroke_width=3.6) + P(SPROUT[2], fill='#8DB33A', stroke=s.ink, stroke_width=3.6)
        return o

    def gem(s, x, y, z, rot=0, size=1.0):
        a, b, k = s.cam.p(x, y, z)
        sh = '' if y else E(a + 7, b + 5, 17 * k / 56, 6 * k / 56, fill=s.ink, opacity='.4')
        return sh + G(s.gem_art(), transform='translate(%s,%s) rotate(%d) scale(%.2f)' % (f1(a), f1(b), rot, k / 56 * size * 1.05))

    def gem_art(s):
        return P(JELLY, fill=s.ink, transform='translate(1.5,2) scale(1.2)') + P(JELLY, fill='#35A79B') + P('M16,-13L16,-3C16,4 13,6 6,6L-5,6C6,2 10,-6 8,-22C13,-22 16,-19 16,-13Z', fill='#1E6B72') + P('M-10,-10C-10,-16 -8,-18 -1,-18', stroke='#CFEBD6', stroke_width=4, stroke_linecap='round', fill='none')

    def danger(s, x, z, r):
        o = P(path(rough_circle3(s.cam, x, z, r, random.Random(3), j=.03, n=30)), fill='#DB4B32', opacity='.42')
        for a in range(18):
            o += P(path([s.cam.p(x + math.cos(a / 18 * math.tau) * q, 0, z + math.sin(a / 18 * math.tau) * q)[:2] for q in (r * .72, r * .97)], False), stroke='#B3301F', stroke_width=4, stroke_linecap='round')
        return o + P(path(circle3(s.cam, x, z, r)), fill='none', stroke='#B3301F', stroke_width=5)

    def ring(s, x, z, r):
        return P(path(circle3(s.cam, x, z, r)), fill='none', stroke=s.ink, stroke_width=11) + P(path(circle3(s.cam, x, z, r)), fill='none', stroke=s.paper, stroke_width=6)

    def slam(s, x, z):
        rng, o = random.Random(5), ''
        for i in range(22):
            a = i / 22 * math.tau + rng.uniform(-.07, .07)
            q = wedge(s.cam, x, z, 1.6, rng.uniform(2.4, 3.5), a, .075)
            o += P(path(q), fill=s.ink if i % 3 else '#DB4B32')
        for i in range(13):
            t = i / 13 * math.tau + .2
            r = rng.uniform(1.45, 1.8)
            a, b, k = s.cam.p(x + math.cos(t) * r, 0, z + math.sin(t) * r)
            q = rng.uniform(.3, .5) * k
            o += E(a + 2, b + 3, q * 1.12, q * .95, fill=s.ink) + E(a, b, q, q * .82, fill=s.paper) + P('M%s,%sA%s,%s 0 0 0 %s,%s' % tuple(f1(v) for v in (a - q * .5, b + q * .1, q * .55, q * .5, a + q * .3, b + q * .34)), fill='none', stroke='#B99B6A', stroke_width=3, stroke_linecap='round')
        return o

    def trail(s, pts, key):
        q = [s.cam.p(*p) for p in pts]
        o = ''
        for off, w, col in ((0, 15, s.hues[key][0]), (-19, 6, s.ink), (17, 6, s.ink)):
            o += P(smooth([(a + off * .4, b + off * .8) for a, b, _ in q]), fill='none', stroke=col, stroke_width=w, stroke_linecap='round', stroke_dasharray='90 12 60 16 30 20')
        return o

    def hit(s, x, y, z, k=1):
        a, b, sc = s.cam.p(x, y, z)
        rng = random.Random(8)
        pts = [(math.cos(i / 20 * math.tau) * (74 if i % 2 else 36) * rng.uniform(.85, 1.15), math.sin(i / 20 * math.tau) * (74 if i % 2 else 36) * rng.uniform(.85, 1.15)) for i in range(20)]
        return G(P(path(pts), fill=s.ink, transform='translate(3,4) scale(1.08)') + P(path(pts), fill='#EFB935') + P(path(pts), fill=s.paper, transform='scale(.55)'), transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), k))

    def book(s, x, z):
        a, b, k = s.cam.p(x, .5, z)
        g = P('M-24,-14L0,-24L24,-14L24,16L0,26L-24,16Z', fill=s.ink, transform='scale(1.16)') + P('M-24,-14L0,-4L0,26L-24,16Z', fill='#C6503A') + P('M24,-14L0,-4L0,26L24,16Z', fill='#93261F') + P('M-24,-14L0,-24L24,-14L0,-4Z', fill=s.paper) + P('M-15,3L-9,-1L-11,8L-5,6L-15,17L-12,9L-18,10Z', fill='#EFB935')
        return s.shadow(x, z, .5) + G(g, transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), k / 56))

    def finish(s):
        return '<rect width="1560" height="720" filter="url(#grain)" opacity=".34"></rect>'


# ================= 水燈夜 =================
class Lantern(Style):
    ink = '#0B1330'
    hues = {'g': ('#7BE05A', '#1F8A4C', '#E9FFB0'), 'r': ('#FF6B70', '#A8204A', '#FFD0B8'),
            'b': ('#5AAEFF', '#2450B8', '#CDEBFF'), 'y': ('#FFC63E', '#C96A14', '#FFF3B0')}

    def defs(s):
        o = '<defs><linearGradient id="nwater" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0D1B45"></stop><stop offset=".5" stop-color="#123463"></stop><stop offset="1" stop-color="#0A2048"></stop></linearGradient>'
        o += '<radialGradient id="warm"><stop offset="0" stop-color="#FFB24D" stop-opacity=".95"></stop><stop offset=".35" stop-color="#FF8A3C" stop-opacity=".42"></stop><stop offset="1" stop-color="#FF7A2E" stop-opacity="0"></stop></radialGradient>'
        o += '<radialGradient id="moon"><stop offset="0" stop-color="#9DB8FF" stop-opacity=".34"></stop><stop offset="1" stop-color="#5E7FE0" stop-opacity="0"></stop></radialGradient>'
        o += '<radialGradient id="teal"><stop offset="0" stop-color="#4FFFE3" stop-opacity=".75"></stop><stop offset="1" stop-color="#22D9C9" stop-opacity="0"></stop></radialGradient>'
        o += '<radialGradient id="vig" cx=".5" cy=".48" r=".72"><stop offset=".55" stop-color="#050A20" stop-opacity="0"></stop><stop offset="1" stop-color="#050A20" stop-opacity=".72"></stop></radialGradient>'
        o += '<filter id="soft" x="-1" y="-1" width="3" height="3"><feGaussianBlur stdDeviation="7"></feGaussianBlur></filter><filter id="soft2" x="-1" y="-1" width="3" height="3"><feGaussianBlur stdDeviation="2.4"></feGaussianBlur></filter>'
        for k, (c, d, l) in s.hues.items():
            o += '<radialGradient id="b%s" cx=".5" cy=".72" r=".78"><stop offset="0" stop-color="%s"></stop><stop offset=".42" stop-color="%s"></stop><stop offset="1" stop-color="%s"></stop></radialGradient>' % (k, l, c, d)
            o += '<radialGradient id="h%s"><stop offset="0" stop-color="%s" stop-opacity=".72"></stop><stop offset=".5" stop-color="%s" stop-opacity=".24"></stop><stop offset="1" stop-color="%s" stop-opacity="0"></stop></radialGradient>' % (k, c, c, c)
        return o + '</defs>'

    LAMPS = [(-11.6, -6.0, 1), (-13.4, -2.2, .8), (-11.2, 1.2, .9), (-14.4, 4.2, 1.1), (11.9, -7.0, 1), (13.6, -3.6, .85), (11.3, -1.0, .9), (14.6, 1.6, 1.05), (-15.6, -7.4, .7), (15.6, -8.2, .7), (11.5, 6.4, 1), (-11.0, 7.6, .9), (2.6, -9.95, .5), (-4.5, -10.1, .5)]

    def water(s):
        o = '<rect width="1560" height="720" fill="url(#nwater)"></rect>' + E(1180, 60, 520, 300, fill='url(#moon)')
        rng, c = random.Random(2), s.cam.p
        ln = ''
        for i in range(150):
            x, z = rng.uniform(-19, 19), rng.uniform(-11.5, 9.5)
            if abs(x) < 9.8 and abs(z) < 9.8:
                continue
            w = rng.uniform(.4, 1.5)
            a, m, b = c(x - w, 0, z), c(x, 0, z - .08), c(x + w, 0, z)
            ln += P('M%s,%sQ%s,%s %s,%s' % tuple(f1(v) for v in (*a[:2], *m[:2], *b[:2])), stroke_width=rng.choice([1.4, 2, 2.8]), opacity='%.2f' % rng.uniform(.14, .5))
        o += G(ln, fill='none', stroke='#7FA9E8', stroke_linecap='round')
        for x, z, r in [(-10.9, -8.2, .55), (-12.6, .3, .5), (-12.0, 5.6, .62), (12.6, -5.6, .5), (12.8, 3.8, .6), (-13.1, -4.6, .4), (10.9, 3.4, .42)]:
            n = 24
            pts = [c(x + math.cos(.5 + i / n * 5.7) * r, 0, z + math.sin(.5 + i / n * 5.7) * r)[:2] for i in range(n)]
            o += P(path([(p[0] + 4, p[1] + 5) for p in pts]), fill='#050D26', opacity='.6') + P(path(pts + [c(x, 0, z)[:2]]), fill='#1C5B5E') + P(smooth(pts[13:22]), fill='none', stroke='#5FC2A8', stroke_width=2.4, opacity='.8')
        for x, z, k in s.LAMPS:
            o += s.lamp(x, z, k)
        return o

    def lamp(s, x, z, k):
        a, b, sc = s.cam.p(x, 0, z)
        q = k * sc / 56
        g = E(0, -6, 118, 74, fill='url(#warm)', opacity='.62')
        for i in range(5):   # 倒影
            g += E((-1) ** i * 3, 24 + i * 12, 17 - i * 2.6, 3.4, fill='#FFB65C', opacity='%.2f' % (.62 - i * .11))
        g += P('M-25,6C-16,14 16,14 25,6L20,-2L-20,-2Z', fill='#7A2F3B') + P('M-17,0L-19,-34C-8,-39 8,-39 19,-34L17,0C8,4 -8,4 -17,0Z', fill='#FFA743') + P('M-9,1L-10,-34C-4,-36 4,-36 10,-34L9,1C4,3 -4,3 -9,1Z', fill='#FFE29A') + P('M-19,-34C-8,-29 8,-29 19,-34C8,-39 -8,-39 -19,-34Z', fill='#FFF3C9')
        return G(g, transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), q))

    def plinth(s):
        c = s.cam.p
        q = [c(*p)[:2] for p in [(-9.8, 0, -9.8), (9.8, 0, -9.8), (9.8, 0, 9.8), (-9.8, 0, 9.8)]]
        o = P(path(q), fill='none', stroke='#8FC4FF', stroke_width=7, opacity='.35', stroke_dasharray='60 22 24 18', stroke_linecap='round')
        return o + P(path([c(*p)[:2] for p in [(-9.5, .1, -9.5), (9.5, .1, -9.5), (9.5, .1, 9.5), (-9.5, .1, 9.5)]]), fill='#131B3D')

    def floor(s):
        c, rng = s.cam.p, random.Random(4)
        o = P(path([c(*p)[:2] for p in [(-8.1, 0, -8.1), (8.1, 0, -8.1), (8.1, 0, 8.1), (-8.1, 0, 8.1)]]), fill='#1E2550')
        for x0, x1, z0, z1 in flagstones(rng):
            g = .055
            pts = [c(x, 0, z)[:2] for x, z in [(x0 + g, z0 + g), (x1 - g, z0 + g), (x1 - g, z1 - g), (x0 + g, z1 - g)]]
            d = min(1, math.hypot((x0 + x1) / 2, (z0 + z1) / 2) / 10)
            col = mix(mix('#5B62A0', '#3A4180', d), rng.choice(['#6C6AAE', '#4A5596', '#3C4684']), .3)
            o += P(round_poly(pts, 10), fill=col) + P(path([(pts[0][0] + 9, pts[0][1] + 2), (pts[1][0] - 9, pts[1][1] + 2)], False), stroke='#8F97D6', stroke_width=2, stroke_linecap='round', opacity='.42')
        o += P(path(circle3(s.cam, 0, 0, 2.2)), fill='#2A2F66') + P(path(circle3(s.cam, 0, 0, 2.0)), fill='none', stroke='#FFC76B', stroke_width=4, opacity='.9')
        for i in range(8):   # 蓮花紋
            t = i / 8 * math.tau
            tip, l, r = [(math.cos(t + d) * q, math.sin(t + d) * q) for d, q in ((0, 1.72), (-.3, 1.0), (.3, 1.0))]
            pp = [c(x, 0, z)[:2] for x, z in ((math.cos(t) * .45, math.sin(t) * .45), l, tip, r)]
            o += P(smooth(pp, True), fill='#4A4C96', stroke='#FFC76B', stroke_width=2.6)
        for x, z in ((-8, -8), (8, -8), (-8, 8), (8, 8)):   # 角落燈照亮地面
            a, b, k = c(x * .93, 0, z * .93)
            o += E(a, b, 300, 190, fill='url(#warm)', opacity='.55')
        o += P(path([c(*p)[:2] for p in [(-8.1, 0, -8.1), (8.1, 0, -8.1), (8.1, 0, -7.4), (-8.1, 0, -7.4)]]), fill='#0B1130', opacity='.45')
        return o

    def stone(s, b, rng, side):
        top, fr, sd = b
        t = rng.choice(['#7C83B8', '#6F77AE', '#8890C2', '#747CB0'])
        o = P(round_poly(fr, 8), fill='#2B3163')
        if sd:
            o += P(round_poly(sd, 8), fill='#363D74')
        o += P(round_poly(top, 11), fill=t)
        p, q = top[0], top[1]
        o += P(path([(p[0] + 9, p[1] + 3), (q[0] - 9, q[1] + 3)], False), stroke='#C3CBF2', stroke_width=2.6, stroke_linecap='round', opacity='.7')
        if rng.random() < .34:
            m = [(p[0] + 1, p[1] + 1), (p[0] + (q[0] - p[0]) * .5, p[1]), (p[0] + (q[0] - p[0]) * .42, p[1] + 9), (p[0] + (q[0] - p[0]) * .14, p[1] + 15)]
            o += P(smooth(m, True), fill='#2E7F74')
        return o

    def post(s, x, z):
        o = ''
        a, b, k = s.cam.p(x, 1.35, z)
        for w, y0, y1, col in [(.62, 0, .95, '#7C83B8'), (.46, .95, 1.65, '#FFD27A')]:
            top, fr, sd = s.box(x - w, x + w, z - w, z + w, y0, y1)
            glow = col == '#FFD27A'
            o += P(path(fr), fill='#FFE6A8' if glow else '#333A70') + (P(path(sd), fill='#FFBE5C' if glow else '#3F467F') if sd else '') + P(path(top), fill=col)
        o += E(a, b, 190, 150, fill='url(#warm)', opacity='.85')
        for w, y0, y1, col in [(.86, 1.65, 1.85, '#5A3A66'), (.5, 1.85, 2.1, '#6E4778')]:
            top, fr, sd = s.box(x - w, x + w, z - w, z + w, y0, y1)
            o += P(round_poly(fr, 4), fill=mix(col, '#FF9A4A', .35)) + (P(round_poly(sd, 4), fill=mix(col, '#0B1330', .3)) if sd else '') + P(round_poly(top, 6), fill=col)
        return o

    def shadow(s, x, z, r, op=.55):
        a, b, k = s.cam.p(x + .12, 0, z + .16)
        return E(a, b, r * k * 1.02, r * k * .6, fill='#070C26', opacity=op)

    def slime(s, x, y, z, key, size=1.0, mood='smile', acc='sprout', rot=0, sq=(1, 1), jelly=3, shadow=True):
        a, b, k = s.cam.p(x, y, z)
        ga, gb, _ = s.cam.p(x, 0, z)
        o = E(ga, gb, 2.5 * k * size, 1.7 * k * size, fill='url(#h%s)' % key)
        if shadow:
            o += s.shadow(x, z, .86 * size, .5)
        return o + G(s.body(key, mood, acc, jelly), transform='translate(%s,%s) rotate(%d) scale(%.3f,%.3f)' % (f1(a), f1(b), rot, k / 56 * size * sq[0], k / 56 * size * sq[1]))

    def body(s, key, mood='smile', acc='sprout', jelly=3):
        c, d, l = s.hues[key]
        o = P(BODY, fill=mix(d, s.ink, .45), transform='translate(0,1) scale(1.05,1.045)') + P(BODY, fill='url(#b%s)' % key)
        spots = [(-25, -10, -14, .5), (26, -9, 18, .48), (4, -66, 8, .42), (31, -56, 24, .36), (-22, -62, -20, .3), (2, -3, 5, .3)]
        for x, y, r, k in spots[:jelly]:
            o += G(P(JELLY, fill='#F4FFF6', opacity='.6') + P('M-9,-11C-9,-16 -7,-17 -1,-17', stroke='#fff', stroke_width=4, fill='none', stroke_linecap='round'), transform='translate(%d,%d) rotate(%d) scale(%.2f)' % (x, y, r, k))
        o += P('M-41,-40C-40,-62 -27,-76 -10,-79C-23,-70 -31,-58 -33,-40C-34,-34 -41,-34 -41,-40Z', fill='#fff', opacity='.82') + E(-36.5, -25, 3.6, 4.6, fill='#fff', opacity='.75')
        o += P('M46,-20C47,-52 34,-73 20,-79C38,-66 41,-40 38,-14C38,-8 45,-12 46,-20Z', fill='#C9D8FF', opacity='.5')
        o += face(mood, '#111A3A', 1.05)
        if acc == 'crown':
            o += E(0, -96, 74, 46, fill='url(#warm)', opacity='.8') + P(CROWN, fill='#FFC23D', stroke='#8A3E12', stroke_width=3.4, stroke_linejoin='round') + P('M-24,-101L-15,-92L0,-112L0,-78C-10,-77 -18,-78 -24,-80Z', fill='#FFE997') + E(0, -90, 5.4, 6.4, fill='#FF5D73')
        elif acc:
            o += P(SPROUT[0], fill='none', stroke='#1C6B4A', stroke_width=5, stroke_linecap='round') + P(SPROUT[1], fill='#48C97E') + P(SPROUT[2], fill='#8DF0A0')
        return o

    def gem(s, x, y, z, rot=0, size=1.0):
        a, b, k = s.cam.p(x, y, z)
        o = E(a, b - 6, 46 * k / 56 * size, 34 * k / 56 * size, fill='url(#teal)', opacity='.75')
        return o + G(s.gem_art(), transform='translate(%s,%s) rotate(%d) scale(%.2f)' % (f1(a), f1(b), rot, k / 56 * size * 1.05))

    def gem_art(s):
        return P(JELLY, fill='#0E5E77', transform='translate(0,.6) scale(1.13)') + P(JELLY, fill='#2FE3D0') + P('M-13,-2C-6,-8 6,-8 14,-2C15,4 12,5 6,5L-5,5C-11,5 -13,3 -13,-2Z', fill='#B6FFEF', opacity='.85') + P('M-10,-10C-10,-16 -8,-18 -1,-18', stroke='#fff', stroke_width=4.4, stroke_linecap='round', fill='none')

    def danger(s, x, z, r):
        a, b, k = s.cam.p(x, 0, z)
        o = P(path(circle3(s.cam, x, z, r * 1.08)), fill='#FF3558', opacity='.3', filter='url(#soft)')
        return o + P(path(circle3(s.cam, x, z, r)), fill='#FF2F52', opacity='.4') + P(path(circle3(s.cam, x, z, r)), fill='none', stroke='#FF8A95', stroke_width=5)

    def ring(s, x, z, r):
        q = path(circle3(s.cam, x, z, r))
        return P(q, fill='none', stroke='#D8FF9A', stroke_width=14, opacity='.4', filter='url(#soft)') + P(q, fill='none', stroke='#F6FFE0', stroke_width=5)

    def slam(s, x, z):
        rng, o = random.Random(5), ''
        a, b, k = s.cam.p(x, 0, z)
        o += E(a, b, 250, 160, fill='url(#hg)')
        for r, w, op in ((2.75, 5, .55), (2.1, 12, .9)):
            q = path(circle3(s.cam, x, z, r))
            o += P(q, fill='none', stroke='#C9FF7A', stroke_width=w + 12, opacity=op * .4, filter='url(#soft)') + P(q, fill='none', stroke='#F4FFD6', stroke_width=w, opacity=op)
        for i in range(18):
            t = i / 18 * math.tau + rng.uniform(-.1, .1)
            o += P(path(wedge(s.cam, x, z, 1.2, rng.uniform(1.8, 3.1), t, .05)), fill='#EFFFC4', opacity='.9')
        return o

    def trail(s, pts, key):
        q = [s.cam.p(*p)[:2] for p in pts]
        o, n = '', 22
        c, d, l = s.hues[key]
        d_ = smooth(q)
        for w, op, col, f in ((54, .22, c, 1), (30, .4, c, 1), (10, .9, l, 0)):
            o += P(d_, fill='none', stroke=col, stroke_width=w, opacity=op, stroke_linecap='round', **({'filter': 'url(#soft)'} if f else {}))
        return o

    def hit(s, x, y, z, k=1):
        a, b, sc = s.cam.p(x, y, z)
        g = E(0, 0, 150, 130, fill='url(#warm)')
        for i in range(12):
            t = i / 12 * math.tau
            r = 108 if i % 2 else 66
            g += P('M%s,%sL%s,%sL%s,%sZ' % tuple(f1(v) for v in (math.cos(t - .14) * 22, math.sin(t - .14) * 22, math.cos(t) * r, math.sin(t) * r, math.cos(t + .14) * 22, math.sin(t + .14) * 22)), fill='#FFF3C4')
        return G(g + E(0, 0, 30, 30, fill='#fff'), transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), k))

    def book(s, x, z):
        a, b, k = s.cam.p(x, .5, z)
        g = E(0, 0, 80, 64, fill='url(#warm)', opacity='.9') + P('M-24,-14L0,-4L0,26L-24,16Z', fill='#FF8A3C') + P('M24,-14L0,-4L0,26L24,16Z', fill='#C24A2C') + P('M-24,-14L0,-24L24,-14L0,-4Z', fill='#FFF0C2') + P('M-15,3L-9,-1L-11,8L-5,6L-15,17L-12,9L-18,10Z', fill='#FFF0C2')
        return s.shadow(x, z, .5) + G(g, transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), k / 56))

    def finish(s):
        rng, o = random.Random(12), ''
        for i in range(26):   # 螢火蟲
            x, y, r = rng.uniform(0, 1560), rng.uniform(20, 700), rng.uniform(1.6, 3.6)
            o += E(x, y, r * 4, r * 4, fill='url(#warm)', opacity='.6') + E(x, y, r, r, fill='#FFE9A8')
        return '<rect width="1560" height="720" fill="url(#vig)"></rect>' + o


# ================= 果凍玩具（白天） =================
class Gummy(Style):
    ink = '#3A2A5C'
    hues = {'g': ('#7ED321', '#3F9A1B', '#E6FF9E'), 'r': ('#FF5470', '#C41E4E', '#FFC2C0'),
            'b': ('#3FA2FF', '#1C5FCC', '#C3EBFF'), 'y': ('#FFC31F', '#E07F0A', '#FFF2A0')}

    def defs(s):
        o = '<defs><linearGradient id="gw" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2FA9D8"></stop><stop offset=".55" stop-color="#45C9DC"></stop><stop offset="1" stop-color="#35B4DA"></stop></linearGradient>'
        o += '<filter id="caus" x="0" y="0" width="1" height="1"><feTurbulence type="turbulence" baseFrequency=".0085 .016" numOctaves="2" seed="21"></feTurbulence><feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  -11 -5 0 0 2.05"></feColorMatrix></filter>'
        o += '<filter id="soft" x="-1" y="-1" width="3" height="3"><feGaussianBlur stdDeviation="6"></feGaussianBlur></filter>'
        o += '<linearGradient id="sun" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFF6C8" stop-opacity=".5"></stop><stop offset=".5" stop-color="#FFF6C8" stop-opacity="0"></stop></linearGradient>'
        for k, (c, d, l) in s.hues.items():
            o += '<radialGradient id="b%s" cx=".62" cy=".86" r=".95"><stop offset="0" stop-color="%s"></stop><stop offset=".3" stop-color="%s"></stop><stop offset=".8" stop-color="%s"></stop><stop offset="1" stop-color="%s"></stop></radialGradient>' % (k, l, mix(c, l, .25), c, mix(c, d, .55))
        o += '<linearGradient id="jl" x1="0" y1="0" x2=".6" y2="1"><stop offset="0" stop-color="#E05BD8"></stop><stop offset="1" stop-color="#FFC3F2"></stop></linearGradient>'
        return o + '</defs>'

    def water(s):
        o = '<rect width="1560" height="720" fill="url(#gw)"></rect><rect width="1560" height="720" filter="url(#caus)" opacity=".42"></rect>'
        rng, c = random.Random(6), s.cam.p
        for x, z, r in [(-10.9, -7.7, .7), (-12.3, -8.4, .46), (-11.0, 2.4, .52), (-12.2, 5.4, .78), (11.2, -6.3, .7), (12.5, -5.5, .46), (11.0, 3.0, .56), (12.5, 7.2, .7), (-14.6, -3, .52), (15, 2.2, .56)]:
            n = 26
            pts = [c(x + math.cos(.5 + i / n * 5.7) * r, .05, z + math.sin(.5 + i / n * 5.7) * r)[:2] for i in range(n)]
            ct = c(x, .05, z)
            o += P(path([(p[0] + 9, p[1] + 13) for p in pts]), fill='#12729C', opacity='.35') + P(path([(p[0], p[1] + 5) for p in pts] + [(ct[0], ct[1] + 5)]), fill='#2E9A4C') + P(path(pts + [ct[:2]]), fill='#6BD15E') + P(smooth(pts[11:20]), fill='none', stroke='#C8F59A', stroke_width=5, stroke_linecap='round', opacity='.8')
            if r > .6:
                k = r * ct[2] / 46
                fl = ''.join(P('M0,0C-11,-9 -8,-25 0,-28C8,-25 11,-9 0,0Z', transform='rotate(%d)' % a, fill=f) for a, f in ((-78, '#FF9CC2'), (78, '#FF9CC2'), (-40, '#FFB4D2'), (40, '#FFB4D2'), (0, '#FFD3E4')))
                o += G(fl + E(0, -3, 6, 4, fill='#FFD84D'), transform='translate(%s,%s) scale(%.2f)' % (f1(ct[0]), f1(ct[1]), k))
        for x, z, k, col in [(-12.6, -1.2, 1, '#FF8A3D'), (13.2, -2.2, .9, '#FF8A3D'), (-13.6, 1.0, .7, '#FFF4E0')]:   # 橡皮魚
            a, b, sc = c(x, 0, z)
            fish = P('M-40,0C-30,-19 4,-19 22,-5C32,-14 44,-15 46,-10C42,-4 42,4 46,10C44,15 32,14 22,5C4,19 -30,19 -40,0Z', fill=col) + P('M-28,-8C-18,-15 -4,-14 4,-10', stroke='#fff', stroke_width=5, stroke_linecap='round', opacity='.7', fill='none')
            o += G(G(fish, fill='#12729C', opacity='.35', transform='translate(9,14)') + fish, transform='translate(%s,%s) rotate(%d) scale(%.2f)' % (f1(a), f1(b), -20 if x < 0 else 165, k * sc / 56))
        return o

    def plinth(s):
        c = s.cam.p
        o, rng = '', random.Random(9)
        ed = [(-9.9 + i * 1.1, -9.8) for i in range(19)] + [(9.8, -9.9 + i * 1.1) for i in range(19)] + [(9.9 - i * 1.1, 9.8) for i in range(19)] + [(-9.8, 9.9 - i * 1.1) for i in range(19)]
        for x, z in ed:
            a, b, k = c(x + rng.uniform(-.2, .2), 0, z + rng.uniform(-.2, .2))
            r = rng.uniform(.45, .85) * k
            o += E(a, b, r, r * .72, fill='#fff', opacity='.9')
        return o + P(round_poly([c(*p)[:2] for p in [(-9.55, .1, -9.5), (9.55, .1, -9.5), (9.55, .1, 9.5), (-9.55, .1, 9.5)]], 26), fill='#B98A6A')

    def floor(s):
        c, rng = s.cam.p, random.Random(4)
        o = P(path([c(*p)[:2] for p in [(-8.1, 0, -8.1), (8.1, 0, -8.1), (8.1, 0, 8.1), (-8.1, 0, 8.1)]]), fill='#E3B98C')
        for x0, x1, z0, z1 in flagstones(rng):
            g = .07
            pts = [c(x, 0, z)[:2] for x, z in [(x0 + g, z0 + g), (x1 - g, z0 + g), (x1 - g, z1 - g), (x0 + g, z1 - g)]]
            o += P(round_poly([(a, b + 3.5) for a, b in pts], 15), fill='#CF9C6D') + P(round_poly(pts, 15), fill=rng.choice(['#FCE5BF', '#FBDFB4', '#F9D9AB', '#FDE9C9']))
        o += P(path([(a, b + 4) for a, b in circle3(s.cam, 0, 0, 2.25)]), fill='#CF9C6D') + P(path(circle3(s.cam, 0, 0, 2.25)), fill='#FFF6E4') + P(path(circle3(s.cam, 0, 0, 1.9)), fill='#FFCF8F')
        a, b, k = c(0, 0, 0)
        o += G(P(BODY, fill='#FFF6E4') + E(-18, -36, 7, 10, fill='#FFCF8F') + E(18, -36, 7, 10, fill='#FFCF8F') + P('M-9,-22C-4,-14 4,-14 9,-22', stroke='#FFCF8F', stroke_width=5, fill='none', stroke_linecap='round'), transform='translate(%s,%s) scale(%.2f,%.2f)' % (f1(a), f1(b + 34), k / 46, k / 58))
        o += P(path([c(*p)[:2] for p in [(-8.1, 0, -8.1), (8.1, 0, -8.1), (8.1, 0, -7.25), (-7.3, 0, -7.25), (-7.3, 0, 8.1), (-8.1, 0, 8.1)]]), fill='#A5617A', opacity='.28')
        return o

    def stone(s, b, rng, side):
        top, fr, sd = b
        t = rng.choice(['#FFF3DF', '#FFE9D0', '#F6E2EE', '#FDEBD9', '#E8E2F7'])
        dk = mix(t, '#8A5A8C', .42)
        o = P(round_poly(fr, 15), fill=dk)
        if sd:
            o += P(round_poly(sd, 13), fill=mix(t, '#8A5A8C', .3))
        o += P(round_poly(top, 17), fill=t)
        p, q = top[0], top[1]
        return o + P(path([(p[0] + 14, p[1] + 7), (p[0] + 14 + (q[0] - p[0] - 28) * .5, p[1] + 7)], False), stroke='#fff', stroke_width=6, stroke_linecap='round')

    def post(s, x, z):
        a, b, k = s.cam.p(x, 0, z)
        q = k / 56
        g = E(10, 8, 56, 24, fill='#6D3F7A', opacity='.25')
        for cy, rx, ry, col in ((-6, 50, 26, '#E8E2F7'), (-36, 38, 21, '#FFE9D0'), (-60, 25, 15, '#FFD3DF')):
            g += E(0, cy + 5, rx, ry, fill=mix(col, '#8A5A8C', .42)) + E(0, cy, rx, ry, fill=col) + P('M%d,%dC%d,%d %d,%d %d,%d' % (-rx * .62, cy - ry * .3, -rx * .4, cy - ry * .75, -rx * .1, cy - ry * .8, rx * .1, cy - ry * .78), stroke='#fff', stroke_width=5, stroke_linecap='round', fill='none')
        g += G(P(SPROUT[0], fill='none', stroke='#2F8F35', stroke_width=6, stroke_linecap='round') + P(SPROUT[1], fill='#4CBB47') + P(SPROUT[2], fill='#8BE05C'), transform='translate(0,16)')
        return G(g, transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), q))

    def shadow(s, x, z, r, op=.3):
        a, b, k = s.cam.p(x + .3, 0, z + .26)
        return E(a, b, r * k * 1.06, r * k * .66, fill='#7A3E5C', opacity=op)

    def slime(s, x, y, z, key, size=1.0, mood='smile', acc='sprout', rot=0, sq=(1, 1), jelly=3, shadow=True):
        a, b, k = s.cam.p(x, y, z)
        o = ''
        if shadow:   # 透光的影子，中間帶身體的顏色
            u, v, q = s.cam.p(x + .34, 0, z + .3)
            o = s.shadow(x, z, .9 * size, .3) + E(u, v + 2, .56 * size * q, .32 * size * q, fill=s.hues[key][0], opacity='.62', filter='url(#soft)')
        return o + G(s.body(key, mood, acc, jelly), transform='translate(%s,%s) rotate(%d) scale(%.3f,%.3f)' % (f1(a), f1(b), rot, k / 56 * size * sq[0], k / 56 * size * sq[1]))

    def body(s, key, mood='smile', acc='sprout', jelly=3):
        c, d, l = s.hues[key]
        o = P(BODY, fill=d, transform='translate(0,1) scale(1.045,1.035)') + P(BODY, fill='url(#b%s)' % key)
        for x, y, r, k in [(-25, -9, -14, .5), (26, -8, 18, .5), (4, -66, 8, .44), (32, -56, 24, .38), (-20, -60, -20, .32), (2, -2, 5, .32)][:jelly]:
            o += G(P(JELLY, fill='#D13CC6', opacity='.5') + P('M-9,-11C-9,-16 -7,-17 -1,-17', stroke='#fff', stroke_width=4, fill='none', stroke_linecap='round', opacity='.8'), transform='translate(%d,%d) rotate(%d) scale(%.2f)' % (x, y, r, k))
        o += P('M-40,-44C-39,-65 -25,-78 -7,-80C-1,-80 -1,-73 -7,-71C-20,-68 -29,-58 -31,-43C-32,-36 -40,-37 -40,-44Z', fill='#fff', opacity='.92') + E(-36, -28, 4, 5.4, fill='#fff', opacity='.85')
        o += P('M43,-22C44,-10 34,-1 14,0C28,-5 36,-12 37,-23C38,-28 43,-28 43,-22Z', fill='#fff', opacity='.42')
        o += face(mood, s.ink, 1.05) + E(-33, -21, 7.5, 4.4, fill='#FF4F7B', opacity='.42') + E(33, -21, 7.5, 4.4, fill='#FF4F7B', opacity='.42')
        if acc == 'crown':
            o += P(CROWN, fill='#C96C00', transform='translate(0,3) scale(1.05,1.0)') + P(CROWN, fill='#FFC524') + P('M-24,-101L-15,-90L0,-110L0,-78C-10,-77 -18,-78 -24,-80Z', fill='#FFE985') + E(0, -90, 6, 7, fill='#FF4778') + E(-1.6, -92, 2, 2.4, fill='#fff')
        elif acc:
            o += P(SPROUT[0], fill='none', stroke='#2F8F35', stroke_width=6, stroke_linecap='round') + P(SPROUT[1], fill='#4CBB47') + P(SPROUT[2], fill='#8BE05C') + P('M-6,-107C-13,-112 -20,-112 -25,-109', stroke='#D8FFB0', stroke_width=3, fill='none', stroke_linecap='round')
        return o

    def gem(s, x, y, z, rot=0, size=1.0):
        a, b, k = s.cam.p(x, y, z)
        sh = '' if y else E(a + 8, b + 6, 20 * k / 56, 8 * k / 56, fill='#A02B8C', opacity='.32')
        return sh + G(s.gem_art(), transform='translate(%s,%s) rotate(%d) scale(%.2f)' % (f1(a), f1(b), rot, k / 56 * size * 1.05))

    def gem_art(s):
        return P(JELLY, fill='#A81E9C', transform='translate(0,.8) scale(1.1)') + P(JELLY, fill='url(#jl)') + P('M-10,-10C-10,-16 -8,-18 1,-18', stroke='#fff', stroke_width=5, stroke_linecap='round', fill='none')

    def danger(s, x, z, r):
        return P(path(circle3(s.cam, x, z, r)), fill='#FF2B4E', opacity='.36') + P(path(circle3(s.cam, x, z, r)), fill='none', stroke='#F0193F', stroke_width=7) + P(path(circle3(s.cam, x, z, r * .8)), fill='none', stroke='#fff', stroke_width=3, opacity='.7', stroke_dasharray='16 12', stroke_linecap='round')

    def ring(s, x, z, r):
        q = path(circle3(s.cam, x, z, r))
        return P(q, fill='none', stroke='#3F9A1B', stroke_width=13) + P(q, fill='none', stroke='#fff', stroke_width=7)

    def slam(s, x, z):
        rng, o = random.Random(5), ''
        for i in range(16):
            t = i / 16 * math.tau + rng.uniform(-.08, .08)
            r = rng.uniform(1.75, 2.35)
            a, b, k = s.cam.p(x + math.cos(t) * r, 0, z + math.sin(t) * r)
            q = rng.uniform(.3, .55) * k
            o += E(a + 4, b + 7, q, q * .75, fill='#C98B62', opacity='.45') + E(a, b, q, q * .8, fill='#fff')
        o += P(path(circle3(s.cam, x, z, 1.75)), fill='#B9F06A', opacity='.55') + P(path(circle3(s.cam, x, z, 1.75)), fill='none', stroke='#fff', stroke_width=9)
        return o

    def trail(s, pts, key):
        d = smooth([s.cam.p(*p)[:2] for p in pts])
        c, dd, l = s.hues[key]
        return P(d, fill='none', stroke=c, stroke_width=46, opacity='.35', stroke_linecap='round') + P(d, fill='none', stroke=l, stroke_width=24, opacity='.75', stroke_linecap='round') + P(d, fill='none', stroke='#fff', stroke_width=7, opacity='.95', stroke_linecap='round')

    def hit(s, x, y, z, k=1):
        a, b, sc = s.cam.p(x, y, z)
        pts = [(math.cos(i / 18 * math.tau) * (78 if i % 2 else 44), math.sin(i / 18 * math.tau) * (78 if i % 2 else 44)) for i in range(18)]
        r = [(p[0] * .6, p[1] * .6) for p in pts]
        return G(P(round_poly(pts, 12), fill='#FF9D1E') + P(round_poly(pts, 12), fill='#FFE14A', transform='scale(.82)') + P(round_poly(r, 9), fill='#fff'), transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), k))

    def book(s, x, z):
        a, b, k = s.cam.p(x, .5, z)
        g = P(round_poly([(-28, -16), (0, -28), (28, -16), (28, 18), (0, 30), (-28, 18)], 7), fill='#5B2CB0') + P(round_poly([(-25, -13), (0, -3), (0, 26), (-25, 16)], 5), fill='#8E55F0') + P(round_poly([(25, -13), (0, -3), (0, 26), (25, 16)], 5), fill='#6F3AD0') + P(round_poly([(-25, -15), (0, -25), (25, -15), (0, -5)], 5), fill='#FFF6E4') + P('M-15,3L-9,-1L-11,8L-5,6L-15,17L-12,9L-18,10Z', fill='#FFE14A')
        return s.shadow(x, z, .5) + G(g, transform='translate(%s,%s) scale(%.2f)' % (f1(a), f1(b), k / 56))

    def finish(s):
        return '<rect width="1560" height="720" fill="url(#sun)"></rect>'


STYLES = {'wood': Woodblock, 'night': Lantern, 'gummy': Gummy}
CAM = Cam(-.6, .95, 15.6)


def fight():
    """同一瞬間：自己（綠）剛砸到藍的，黃的正要砸下來，紅的戴王冠在跑。"""
    it = []
    add = lambda z, f: it.append((z, f))
    for x, z, r in [(-7.1, -4.0, 8), (-1.9, -6.3, -12), (3.0, -5.2, 5), (6.9, 1.0, 14), (-6.6, 4.9, -8), (1.2, 5.6, 10), (-2.2, -2.9, 6), (3.9, 6.9, -10)]:
        add(z, lambda s, x=x, z=z, r=r: s.gem(x, 0, z, r))
    for x, y, z, r in [(1.9, 1.6, .2, 24), (2.7, 2.3, 1.7, -30), (3.9, 1.0, 2.5, 48), (1.6, 2.9, 1.0, -12), (4.9, 2.0, .4, 60)]:
        add(z + .6, lambda s, x=x, y=y, z=z, r=r: s.gem(x, y, z, r, .92))
    add(3.6, lambda s: s.book(6.3, 3.7))
    add(-3.9, lambda s: s.slime(6.75, 0, -3.5, 'r', 1.34, 'smug', 'crown', -5, jelly=6))
    add(1.2, lambda s: s.hit(1.85, .8, 1.5, .95))
    add(1.0, lambda s: s.slime(3.45, 1.15, .9, 'b', 1.0, 'hurt', 'sprout', 34, (1.08, .92), jelly=1))
    add(2.3, lambda s: s.slime(-.1, 0, 2.2, 'g', 1.12, 'smash', 'sprout', 0, (1.13, .86), jelly=4, shadow=False))
    add(-1.0, lambda s: s.slime(-5.6, 2.7, -1.0, 'y', 1.0, 'smash', 'sprout', 8, (.9, 1.12), jelly=2, shadow=False))
    ground = [lambda s: s.danger(-5.6, -1.0, 1.75), lambda s: s.shadow(-5.6, -1.0, .62), lambda s: s.slam(-.1, 2.1),
              lambda s: s.trail([(-5.2, .3, 4.6), (-4.1, 2.0, 4.0), (-2.7, 2.7, 3.4), (-1.3, 1.9, 2.8), (-.5, .9, 2.4)], 'g')]
    return {'items': it, 'ground': ground}


def art(style, w=1560, h=720):
    s = STYLES[style]()
    return s, '<svg width="%d" height="%d" viewBox="0 0 1560 720" aria-hidden="true" style="position: absolute; left: 0; top: 0; display: block">%s</svg>' % (w, h, s.scene(CAM, fight()))


NAMES = [('米粉湯', 18, 'g', -.1, 0, 2.2, 1.12), ('暴走蛋餅', 7, 'b', 3.45, 1.15, .9, 1.05), ('一刀999', 31, 'r', 6.75, 0, -3.5, 1.62), ('夜市之王', 11, 'y', -5.6, 2.7, -1.0, 1.1)]


if __name__ == '__main__':
    import sys
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        b = p.chromium.launch(channel='chrome')
        pg = b.new_page(viewport={'width': 1560, 'height': 720})
        for k in sys.argv[1:] or STYLES:
            pg.set_content('<body style="margin:0">' + art(k)[1])
            pg.screenshot(path='shot_%s.png' % k)
        b.close()
