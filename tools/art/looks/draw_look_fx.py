# -*- coding: utf-8 -*-
"""三套整體風格（night／wood／gummy）的「場上的東西與特效」圖：果凍、書、問號箱、道具圖示、地雷、木箱、戰鬥特效序列圖。
畫法直接用設計稿 .uiux/風格與結算-2026-12-24/battle.py 的 SVG 與數值，用本機 Chrome 截成透明 PNG。
用法：python tools/art/looks/draw_look_fx.py [night wood gummy] [--only=slam-burst,jelly…]
輸出：assets/looks/<風格>/props、ui、vfx/<效果>/（sprite-sheet.png＋manifest.json，格式同 assets/flat/vfx）。
長度單位跟設計稿一樣：56 = 1 公尺。manifest 多三個欄位給 SpriteVfx 讀：
  width_scale 一格比原本那張寬幾倍、tint 這張是白的要乘上誰的顏色（light／glow／body）、ground_stretch 貼地縱向拉長（1）。
"""
import json, math, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
sys.path.insert(0, os.path.join(ROOT, '.uiux', '風格與結算-2026-12-24'))
from lib import *          # noqa
from battle import STYLES  # noqa

TAU = math.tau
S = 56.0
LIT = dict(stroke_linecap='round', stroke_linejoin='round')


class TopCam:
    """正上方的假鏡頭：1 公尺 = 56。"""
    fx = fz = 0.0

    def p(s, x, y, z):
        return x * S, z * S, S


TOP = TopCam()


def ease(u, power=2.4):
    return 1 - (1 - min(max(u, 0), 1)) ** power


def fade(u, start):
    """start 之前是 1，之後走到 0。"""
    return 1.0 if u <= start else max(0.0, 1 - (u - start) / (1 - start))


def star(n, long, short, rng=None, j=0.0, turn=0.0):
    o = []
    for i in range(n * 2):
        r = (long if i % 2 == 0 else short) * (1 + (rng.uniform(-j, j) if rng else 0))
        a = turn + i / (n * 2) * TAU
        o.append((math.cos(a) * r, math.sin(a) * r))
    return o


def hollow(pts, hole):
    """中間挖空的形狀（evenodd）。"""
    d = path(pts)
    if hole > 0:
        d += path([(a * hole, b * hole) for a, b in pts])
    return d


def spike(a, r0, r1, half):
    """從 r0 射到 r1 的尖刺，half 是最寬處的半寬。"""
    c, s_ = math.cos(a), math.sin(a)
    m = r0 + (r1 - r0) * .3
    return path([(c * r0, s_ * r0), (c * m - s_ * half, s_ * m + c * half), (c * r1, s_ * r1), (c * m + s_ * half, s_ * m - c * half)])


def bar(a, r0, r1, half):
    """放射線（外頭寬、裡頭窄的短棒）。"""
    c, s_ = math.cos(a), math.sin(a)
    q = half * .55
    return path([(c * r0 - s_ * q, s_ * r0 + c * q), (c * r1 - s_ * half, s_ * r1 + c * half), (c * r1 + s_ * half, s_ * r1 - c * half), (c * r0 + s_ * q, s_ * r0 - c * q)])


def ring(r, **a):
    return '<circle cx="0" cy="0" r="%s" fill="none"%s></circle>' % (f1(r), attrs(a))


def arcs(r, n, cover, turn=0.0, **a):
    """斷成 n 段的圈，每段占 cover 成。"""
    c = TAU * r / n
    return ring(r, stroke_dasharray='%.1f %.1f' % (c * cover, c * (1 - cover)), transform='rotate(%d)' % math.degrees(turn), **a)


def sparkle(x, y, r, **a):
    q = r * .2
    return P('M%s,%sQ%s,%s %s,%sQ%s,%s %s,%sQ%s,%s %s,%sQ%s,%s %s,%sZ' % tuple(f1(v) for v in (
        x, y - r, x + q, y - q, x + r, y, x + q, y + q, x, y + r, x - q, y + q, x - r, y, x - q, y - q, x, y - r)), **a)


# ================= 三個風格共同要會的零件 =================
class Fx:
    def __init__(s, key):
        s.key, s.st = key, STYLES[key]()
        s.st.cam = TOP

    def defs(s):
        d = s.st.defs()
        if s.key == 'night':
            d += ('<defs><radialGradient id="glow"><stop offset="0" stop-color="#fff" stop-opacity=".8"></stop><stop offset=".45" stop-color="#fff" stop-opacity=".3"></stop><stop offset="1" stop-color="#fff" stop-opacity="0"></stop></radialGradient>'
                  '<radialGradient id="redglow"><stop offset="0" stop-color="#FF5A78" stop-opacity=".9"></stop><stop offset=".4" stop-color="#FF2F62" stop-opacity=".42"></stop><stop offset="1" stop-color="#FF2F52" stop-opacity="0"></stop></radialGradient>'
                  '<radialGradient id="puff"><stop offset="0" stop-color="#DDE5FF" stop-opacity=".62"></stop><stop offset=".6" stop-color="#A9B8F2" stop-opacity=".42"></stop><stop offset="1" stop-color="#8296E6" stop-opacity="0"></stop></radialGradient>'
                  '<linearGradient id="beam" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#7FFFE9" stop-opacity=".95"></stop><stop offset="1" stop-color="#4FFFE3" stop-opacity="0"></stop></linearGradient>'
                  '<linearGradient id="beamc" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#fff"></stop><stop offset="1" stop-color="#E6FFF8" stop-opacity="0"></stop></linearGradient></defs>')
        if s.key == 'gummy':
            d += ('<defs><linearGradient id="beam" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#fff" stop-opacity=".95"></stop><stop offset="1" stop-color="#BDF3FF" stop-opacity="0"></stop></linearGradient></defs>')
        return d

    # ---- 一團煙 ----
    def puff(s, x, y, q, op=1.0):
        if q <= .6:
            return ''
        if s.key == 'wood':
            o = E(x + 2, y + 3, q * 1.12 + 1.5, q * .98 + 1.5, fill=s.st.ink) + E(x, y, q, q * .84, fill=s.st.paper)
            if q > 7:
                o += P('M%s,%sA%s,%s 0 0 0 %s,%s' % tuple(f1(v) for v in (x - q * .5, y + q * .1, q * .55, q * .5, x + q * .3, y + q * .34)), fill='none', stroke='#B99B6A', stroke_width=3, stroke_linecap='round')
            return o
        if s.key == 'gummy':
            return E(x + 3, y + 5, q, q * .8, fill='#C98B62', opacity=.4 * op) + E(x, y, q, q * .84, fill='#fff', opacity=op)
        return E(x, y, q * 1.5, q * 1.3, fill='url(#puff)', opacity=op)

    # ================= 貼地的 =================
    def slam(s, u):
        """命中落地：設計稿 slam()。"""
        rng, o = random.Random(5), ''
        g, thin = .5 + .56 * ease(u, 3), fade(u, .42)
        if s.key == 'night':
            for r, w, op in ((2.75, 5, .55), (2.1, 12, .9)):
                q = r * S * g
                o += ring(q, stroke='#fff', stroke_width=(w + 12) * (.4 + .6 * thin), opacity=op * .4 * thin, filter='url(#soft)') + ring(q, stroke='#fff', stroke_width=w * max(thin, .12), opacity=op * min(1, thin * 1.4))
            for i in range(18):
                t = i / 18 * TAU + rng.uniform(-.1, .1)
                far = rng.uniform(1.8, 3.1) * S * (.55 + .5 * ease(u, 3))
                near = 1.2 * S * (.4 + .6 * ease(u, 3)) + (far - 1.2 * S) * .9 * (1 - thin) * (u > .42)
                if far - near > 4:
                    o += P(bar(t, near, far, 3.4 * (.3 + .7 * thin)), fill='#fff', opacity=.9 * min(1, thin * 1.5))
            return o
        if s.key == 'wood':
            for i in range(22):
                a = i / 22 * TAU + rng.uniform(-.07, .07)
                far = rng.uniform(2.4, 3.5) * S * (.52 + .48 * ease(u, 3))
                near = 1.25 * S * (.5 + .7 * ease(u, 3)) + max(0, far - 1.6 * S) * (1 - thin)
                if far - near > 5:
                    o += P(bar(a, near, far, 6.2 * (.35 + .65 * thin)), fill=s.st.ink if i % 3 else '#DB4B32')
            for i in range(13):
                t = i / 13 * TAU + .2
                r = rng.uniform(1.45, 1.8) * S * (.55 + .55 * ease(u, 2.6))
                q = rng.uniform(.3, .5) * S * min(1, .6 + u * 2.2) * (fade(u, .38) ** .7)
                o += s.puff(math.cos(t) * r, math.sin(t) * r, q)
            return o
        for i in range(16):
            t = i / 16 * TAU + rng.uniform(-.08, .08)
            r = rng.uniform(1.75, 2.35) * S * (.6 + .5 * ease(u, 2.6))
            q = rng.uniform(.3, .55) * S * min(1, .6 + u * 2.2) * (fade(u, .4) ** .7)
            o += s.puff(math.cos(t) * r, math.sin(t) * r, q)
        return o + ring(1.75 * S * g, stroke='#fff', stroke_width=max(9 * thin, .8), opacity=min(1, thin * 1.6))

    def ring_amber(s, u, R):
        """命中那一圈的底：夜＝自己顏色的光、果凍＝半透明的色餅、木＝紅色斷線。"""
        g, thin = .3 + .7 * ease(u), fade(u, .4)
        if s.key == 'night':
            r = R * 1.02
            return E(0, 0, r * (.6 + .4 * g), r * (.6 + .4 * g), fill='url(#glow)', opacity=thin) + ring(R * .86 * g, stroke='#fff', stroke_width=20, opacity=.5 * thin, filter='url(#soft)')
        if s.key == 'gummy':
            return '<circle cx="0" cy="0" r="%s" fill="#fff" opacity="%.2f"></circle>' % (f1(R * .76 * g), .62 * thin)
        return arcs(R * .94 * g, 7, .1 + .5 * thin, .3, stroke='#DB4B32', stroke_width=1 + 5 * thin)

    def ring_cream(s, u, R):
        """蹬地、落空、命中裡圈：跟瞄準圈同一種線，越擴越細。"""
        g, thin = .28 + .69 * ease(u), fade(u, .35)
        if s.key == 'night':
            return ring(R * g, stroke='#fff', stroke_width=14, opacity=.5 * thin, filter='url(#soft)') + ring(R * g, stroke='#fff', stroke_width=1 + 4.5 * thin, opacity=min(1, .1 + thin))
        if s.key == 'gummy':
            return ring(R * g, stroke='#C98B62', stroke_width=1 + 8 * thin, opacity=.4 * thin, transform='translate(2,3)') + ring(R * g, stroke='#fff', stroke_width=1 + 8 * thin, opacity=min(1, .15 + thin))
        n, cov = 6, .99 if u < .3 else .25 + .72 * thin
        return arcs(R * g, n, cov, .4, stroke=s.st.ink, stroke_width=3 + 8 * thin) + arcs(R * g, n, max(cov - .015, .1), .4 + .02, stroke=s.st.paper, stroke_width=6 * thin + .6)

    def ring_red(s, u, R):
        """擊殺：腳下一圈紅。"""
        g, thin = .28 + .68 * ease(u), fade(u, .4)
        rng, o = random.Random(9), ''
        if s.key == 'night':
            o += E(0, 0, R * g, R * g, fill='url(#redglow)', opacity=.55 * thin)
            return o + ring(R * g, stroke='#FF3558', stroke_width=26, opacity=.6 * thin, filter='url(#soft)') + ring(R * g, stroke='#FFB3BC', stroke_width=1 + 9 * thin, opacity=min(1, .1 + thin))
        if s.key == 'gummy':
            return ring(R * g, stroke='#F0193F', stroke_width=1 + 20 * thin, opacity=min(1, .1 + thin)) + ring(R * g, stroke='#fff', stroke_width=.5 + 6 * thin, opacity=min(1, thin), stroke_dasharray='16 14', stroke_linecap='round')
        for i in range(26):
            a = i / 26 * TAU + rng.uniform(-.06, .06)
            if thin > .15:
                o += P(bar(a, R * g * (1.0 - .24 * thin), R * g * .97, 5 * thin + 1), fill='#B3301F' if i % 2 else s.st.ink)
        return o + arcs(R * g, 8, .3 + .69 * thin, .2, stroke=s.st.ink, stroke_width=4 + 14 * thin) + arcs(R * g, 8, .28 + .69 * thin, .21, stroke='#DB4B32', stroke_width=1 + 12 * thin)

    def shock(s, u, R):
        """落地震波：最外面那圈細的。"""
        g, thin = .3 + .66 * ease(u, 2.2), fade(u, .3)
        if s.key == 'night':
            return ring(R * g, stroke='#fff', stroke_width=17, opacity=.26 * thin, filter='url(#soft)') + ring(R * g, stroke='#fff', stroke_width=1 + 4 * thin, opacity=.6 * min(1, .1 + thin))
        if s.key == 'gummy':
            return ring(R * g, stroke='#fff', stroke_width=1 + 13 * thin, opacity=.5 * thin)
        return arcs(R * g, 9, .15 + .5 * thin, .2, stroke=s.st.ink, stroke_width=1 + 5 * thin, stroke_linecap='round')

    # ================= 面向鏡頭的 =================
    def hit(s, u, size=1.0, red=False):
        """命中：設計稿 hit()。先整顆爆開，再從中間挖空變細。"""
        k = size * (.55 + .5 * ease(u * 2.2, 2) + .16 * u)
        hole, thin = max(0, (u - .5) / .5), fade(u, .5)
        if s.key == 'night':
            o = E(0, 0, 146 * size, 130 * size, fill='url(#redglow)' if red else 'url(#warm)', opacity=min(1, thin * 1.1))
            for i in range(12):
                t = i / 12 * TAU
                r = (108 if i % 2 else 66) * k
                near = r * .86 * hole
                if r - near > 5:
                    if hole <= 0:
                        o += P('M%s,%sL%s,%sL%s,%sZ' % tuple(f1(v) for v in (math.cos(t - .14) * 22 * k, math.sin(t - .14) * 22 * k, math.cos(t) * r, math.sin(t) * r, math.cos(t + .14) * 22 * k, math.sin(t + .14) * 22 * k)), fill='#FFE0E4' if red else '#FFF3C4')
                    else:
                        o += P(spike(t, near, r, 3.2 * size * (.3 + thin)), fill='#FFE0E4' if red else '#FFF3C4', opacity=min(1, thin * 1.6))
            return o + ('' if hole > .45 else E(0, 0, 30 * k * (1 - hole * 2.2), 30 * k * (1 - hole * 2.2), fill='#fff'))
        if s.key == 'wood':
            if u > .9:   # 最後只剩線頭，看起來像塗鴉，不畫
                return ''
            rng = random.Random(8)
            pts = star(10, 74 * k, 36 * k, rng, .15, .2)
            main, core = ('#DB4B32', '#EFB935') if red else ('#EFB935', s.st.paper)
            h = 0 if hole <= 0 else .42 + .56 * hole
            o = P(hollow(pts, h), fill=s.st.ink, fill_rule='evenodd', transform='translate(3,4)', stroke=s.st.ink, stroke_width=6 * size * (.15 + .85 * thin), stroke_linejoin='round') + P(hollow(pts, h), fill=main, fill_rule='evenodd', stroke=s.st.ink, stroke_width=.6 + 1.8 * thin, stroke_linejoin='round')
            return o + (P(path(pts), fill=core, transform='scale(.55)') if hole <= 0 else '')
        pts = star(9, 78 * k, 44 * k, turn=.35)
        cols = ('#F0193F', '#FF9D1E', '#fff') if red else ('#FF9D1E', '#FFE14A', '#fff')
        if hole <= 0:
            return P(round_poly(pts, 12 * k), fill=cols[0]) + P(round_poly(pts, 12 * k), fill=cols[1], transform='scale(.82)') + P(round_poly([(a * .6, b * .6) for a, b in pts], 9 * k), fill=cols[2])
        o = ''
        for i in range(9):   # 散成一圈圓珠
            t = .35 + i / 9 * TAU
            r, q = 78 * k * (.78 + .3 * hole), 11 * size * thin
            o += E(math.cos(t) * r, math.sin(t) * r, q, q, fill=cols[i % 2]) + E(math.cos(t + .3) * r * .74, math.sin(t + .3) * r * .74, q * .6, q * .6, fill='#fff')
        return o + ring(58 * k, stroke=cols[1], stroke_width=16 * thin * size, opacity=thin)

    def crit(s, u):
        """致命一擊：大一號、紅的，前幾格多一道斜斬。"""
        o = s.hit(u, 1.5, True)
        if u < .45:
            w = 9 * (1 - u * 1.9)
            far = 190 if s.key == 'night' else 138
            d = path([(-far, far * .39), (0, -w), (far, -far * .39), (0, w)])
            col = {'night': '#fff', 'wood': s.st.paper if s.key == 'wood' else '', 'gummy': '#fff'}[s.key]
            o += P(d, fill=col, **(dict(stroke=s.st.ink, stroke_width=4) if s.key == 'wood' else {}))
        return o

    def kill(s, u):
        """擊殺：放射線。"""
        rng, o = random.Random(14), ''
        g, thin = .5 + .5 * ease(u, 3), fade(u, .3)
        n = 24
        if s.key == 'night':
            o += E(0, 0, 138, 138, fill='url(#redglow)', opacity=thin)
        for i in range(n):
            a = i / n * TAU + rng.uniform(-.06, .06)
            far = rng.uniform(92, 136) * g
            near = 30 * g + (far - 30 * g) * .92 * (1 - thin)
            if far - near < 5:
                continue
            if s.key == 'night':
                o += P(spike(a, near, far, 4 * (.35 + thin)), fill='#FFD9DE' if i % 3 else '#FF7F92', opacity=min(1, thin * 1.5))
            elif s.key == 'wood':
                o += P(bar(a, near, far, 5.4 * (.35 + .65 * thin)), fill=[s.st.ink, '#DB4B32', '#DB4B32'][i % 3])
            else:
                q = 7 * (.4 + .6 * thin)
                o += P(path([(math.cos(a) * near, math.sin(a) * near), (math.cos(a) * far, math.sin(a) * far)], False), fill='none', stroke=['#F0193F', '#FF9D1E', '#fff'][i % 3], stroke_width=q * 1.5, stroke_linecap='round')
        if u < .42:
            o += G(s.hit(u * .7, .62, True))
        return o

    def halo(s, u, red=False):
        """被打的人身後那圈亮的（只有四格）。"""
        k = .82 + .2 * u
        thin = fade(u, .5)
        if s.key == 'night':
            return E(0, 0, 62, 62, fill='url(#redglow)' if red else 'url(#warm)', opacity=thin) + E(0, 0, 34 * k, 34 * k, fill='#FFF3C4', opacity=.85 * thin)
        if s.key == 'wood':
            pts = star(12, 58 * k, 42 * k, random.Random(3), .08)
            h = 0 if u < .6 else .8
            return P(hollow(pts, h), fill='#DB4B32' if red else '#EFB935', fill_rule='evenodd', stroke=s.st.ink, stroke_width=3.4, stroke_linejoin='round') + (P(path(pts), fill=s.st.paper, transform='scale(.72)') if h == 0 else '')
        pts = star(12, 59 * k, 46 * k)
        return G(P(round_poly(pts, 8), fill='#F0193F' if red else '#FF9D1E') + P(round_poly(pts, 8), fill='#FFE14A', transform='scale(.86)') + P(round_poly(pts, 8), fill='#fff', transform='scale(.7)'), opacity=thin)

    def dust(s, u):
        """蹬地、落地：腳邊往兩旁推開的一排煙（錨點是腳下）。"""
        rng, o = random.Random(21), ''
        shrink = fade(u, .3) ** .8
        items = []
        for i in range(12):
            side = -1 if i % 2 else 1
            far = (i // 2 + rng.uniform(.2, .9)) / 6
            items.append((side * (14 + 64 * far * ease(u, 2.4)), -rng.uniform(3, 14) - 14 * far * u, rng.uniform(10, 15) * (1.15 - .4 * far) * min(1, .65 + u * 2) * shrink))
        for x, y, q in sorted(items, key=lambda t: t[1]):
            o += s.puff(x, y, q, .4 + .6 * shrink)
        return o

    def poof(s, u):
        """死掉、踩到地雷：一團煙炸開。"""
        rng, o = random.Random(31), ''
        shrink = fade(u, .35) ** .8
        items = [(0, 0, 26)]
        for i in range(9):
            a = i / 9 * TAU + rng.uniform(-.2, .2)
            r = rng.uniform(34, 50) * (.35 + .75 * ease(u, 2.4))
            items.append((math.cos(a) * r, math.sin(a) * r * .86 - 8 * u, rng.uniform(17, 24)))
        for x, y, q in sorted(items, key=lambda t: t[1]):
            o += s.puff(x, y, q * min(1, .55 + u * 2.2) * shrink, .35 + .65 * shrink)
        if u < .5:
            for i in range(8):
                a = i / 8 * TAU + .3
                r = 44 + 42 * ease(u * 2)
                col = {'night': '#FFF3C4', 'wood': s.st.ink, 'gummy': '#FFE14A'}[s.key]
                o += P(bar(a, r, r + 15 * (1 - u * 1.8), 3), fill=col)
        return o

    def respawn(s, u):
        """復活、護盾、變大：一道光往上，腳下一圈收起來（錨點是腳下）。"""
        up, thin = ease(u * 2.4, 2), fade(u, .45)
        rng, o = random.Random(6), ''
        w, h = 30 * up * (.25 + .75 * thin), 96 * up
        c1, c2, line = {'night': ('url(#beam)', 'url(#beamc)', '#7FFFE9'), 'wood': ('#35A79B', '#CFEBD6', s.st.ink), 'gummy': ('url(#beam)', '#fff', '#fff')}[s.key]
        rx = 44 * (.5 + .5 * ease(u * 1.6))
        if s.key == 'night':
            o += E(0, 0, 56, 26, fill='url(#teal)', opacity=thin)
        ell = lambda r, **a: '<ellipse cx="0" cy="0" rx="%s" ry="%s" fill="none"%s></ellipse>' % (f1(r), f1(r * .5), attrs(a))
        if s.key == 'wood':
            o += ell(rx, stroke=s.st.ink, stroke_width=3 + 5 * thin) + ell(rx, stroke='#CFEBD6', stroke_width=.6 + 3.4 * thin)
        else:
            o += ell(rx, stroke=line, stroke_width=1 + 4 * thin, opacity=min(1, .2 + thin))
        if w > 1.5:
            if s.key == 'wood':   # 三條往上收尖的色帶
                lift = 60 * (1 - thin)
                for x, k in ((-17, .62), (17, .7), (0, 1.0)):
                    d = 'M%s,%sL%s,%sL%s,%sZ' % tuple(f1(v) for v in (x - w * .34 * k, -lift, x + w * .34 * k, -lift, x, -lift - h * k * thin))
                    o += P(d, fill='#35A79B' if x else '#CFEBD6', stroke=s.st.ink, stroke_width=3, stroke_linejoin='round')
            else:
                o += P('M%s,0L%s,%sL%s,%sL%s,0Z' % tuple(f1(v) for v in (-w, -w * .9, -h, w * .9, -h, w)), fill=c1, opacity=.75 * thin)
                o += P('M%s,0L%s,%sL%s,%sL%s,0Z' % tuple(f1(v) for v in (-w * .45, -w * .36, -h, w * .36, -h, w * .45)), fill=c2 if s.key == 'night' else 'url(#beam)', opacity=thin)
        for i in range(7):
            x, y0 = rng.uniform(-40, 40), rng.uniform(5, 45)
            q = rng.uniform(4, 8) * math.sin(math.pi * min(1, max(0, u * 1.25 - i * .03)))
            if q > .8:
                y = -y0 - 52 * u
                o += sparkle(x, y, q * 1.4, fill='#fff' if s.key != 'wood' else '#EFB935', **(dict(stroke=s.st.ink, stroke_width=1.6) if s.key == 'wood' else {}))
        return o

    def pickup(s, u):
        """撿到東西：頭上星星爆開。"""
        k, thin = ease(u * 1.8, 2), fade(u, .4)
        cols = {'night': ('#FFC76B', '#FFF3C4'), 'wood': ('#EFB935', s.st.paper if s.key == 'wood' else ''), 'gummy': ('#FFC524', '#fff')}[s.key]
        line = dict(stroke=s.st.ink, stroke_width=2.4, stroke_linejoin='round') if s.key == 'wood' else {}
        o = ''
        if s.key == 'night':
            o += E(0, 0, 44, 44, fill='url(#warm)', opacity=thin)
        if u < .5:
            q = 34 * k * (1 - .6 * u)
            o += sparkle(0, 0, q, fill=cols[0], **line) + sparkle(0, 0, q * .55, fill=cols[1])
        for i in range(8):
            a = i / 8 * TAU + .39
            r = 38 * k + 6 * u
            q = (10 if i % 2 else 7) * thin
            if q > .8:
                o += sparkle(math.cos(a) * r, math.sin(a) * r, q, fill=cols[i % 2], **line)
        return o

    # ================= 其他（火、炸彈、風、必殺球） =================
    def bomb(s, u):
        """炸彈：地上炸開（錨點在下緣往上一點）。"""
        rng, o = random.Random(41), ''
        shrink = fade(u, .4) ** .8
        items = []
        for i in range(12):
            a = i / 12 * TAU + rng.uniform(-.15, .15)
            r = rng.uniform(50, 78) * (.4 + .7 * ease(u, 2.4))
            items.append((math.cos(a) * r, math.sin(a) * r * .75 - 10 - 22 * u, rng.uniform(17, 27)))
        for x, y, q in sorted(items, key=lambda t: t[1]):
            o += s.puff(x, y, q * min(1, .5 + u * 2.4) * shrink, .4 + .6 * shrink)
        if u < .62:
            o += G(s.hit(u * 1.5, 1.05, True), transform='translate(0,-12)')
        return o

    def flame(s, i):
        """草叢的火：六格循環，錨點在底。"""
        rng = random.Random(50 + i)
        cols = {'night': ('#FF7A2E', '#FFB24D', '#FFF0C2'), 'wood': ('#DB4B32', '#EFB935', '#F2E4C4'), 'gummy': ('#FF6A3D', '#FFB52E', '#FFF6C8')}[s.key]
        o = E(0, -34, 46, 52, fill='url(#warm)', opacity='.7') if s.key == 'night' else ''
        for k, col in zip((1.0, .7, .38), cols):
            t, m = rng.uniform(-9, 9), rng.uniform(-4, 4)
            h = (92 + rng.uniform(-8, 8)) * (k ** .85)
            w = 27 * k
            d = 'M0,0C%s,0 %s,%s %s,%sC%s,%s %s,%s %s,%sC%s,%s %s,%s %s,%sC%s,%s %s,0 0,0Z' % tuple(f1(v) for v in (
                -w * 1.2, -w * 1.3, -h * .38, -w * .7 + m, -h * .6, -w * .5, -h * .5, -w * .1, -h * .72, t * k, -h,
                w * .3 + t * k, -h * .8, w * .9, -h * .66, w * .85 - m, -h * .42, w * 1.25, -h * .2, w * .9))
            o += P(d, fill=col, **(dict(stroke=s.st.ink, stroke_width=3.6, stroke_linejoin='round') if s.key == 'wood' and k == 1.0 else {}))
        return o

    def smoke(s, u):
        """火上面的煙：往上飄、變小不見。"""
        o = ''
        for i, (x, q) in enumerate(((-9, 12), (10, 10), (0, 15))):
            t = u * 1.1 + i * .07
            o += s.puff(x * (1 + t * .5), -18 - 92 * t - i * 5, q * min(1, .4 + u * 2.4) * (fade(u, .45) ** .8), .35 + .5 * fade(u, .4))
        return o

    def fuse(s, i):
        pts = star(6, 20 - (i % 2) * 5, 8, turn=i * .4)
        cols = {'night': ('#FFB24D', '#FFF3C4'), 'wood': ('#EFB935', '#F2E4C4'), 'gummy': ('#FF9D1E', '#FFF6C8')}[s.key]
        return P(path(pts), fill=cols[0], **(dict(stroke=s.st.ink, stroke_width=2) if s.key == 'wood' else {})) + P(path(pts), fill=cols[1], transform='scale(.5)')

    def orb(s, i):
        """必殺球、必殺持有者身後的光環：六格循環。"""
        t = i / 6 * TAU / 12
        if s.key == 'night':
            o = E(0, 0, 94, 94, fill='url(#warm)', opacity='.9')
            for k in range(12):
                o += P(spike(k / 12 * TAU + t, 52, 92 if k % 2 else 76, 4.4), fill='#FFF3C4', opacity='.85')
            return o
        if s.key == 'wood':
            o = ''
            for k in range(12):
                o += P(spike(k / 12 * TAU + t, 54, 92 if k % 2 else 78, 9), fill='#EFB935' if k % 2 else '#DB4B32', stroke=s.st.ink, stroke_width=3, stroke_linejoin='round')
            return o + ring(58, stroke=s.st.ink, stroke_width=9) + ring(58, stroke=s.st.paper, stroke_width=4)
        pts = star(12, 92, 74, turn=t)
        return P(hollow([(a, b) for a, b in pts], .74), fill='#FFC524', fill_rule='evenodd', stroke='#FFC524', stroke_width=5, stroke_linejoin='round') + ring(66, stroke='#fff', stroke_width=10)

    def wind(s, i, kind):
        """強風：一條順風的線（256x64，朝右）。"""
        rng = random.Random(70 + kind * 10 + i)
        col = {'night': '#C9D4FF', 'wood': '#F2E4C4', 'gummy': '#FFFFFF'}[s.key]
        x0, x1 = -112 + rng.uniform(0, 14), 112 - rng.uniform(0, 14)
        y = rng.uniform(-3, 3)
        if kind == 2:
            d = 'M%s,%sC-40,%s 30,%s 62,%sC92,%s 88,-22 70,-20C58,-18 60,-6 70,-6' % tuple(f1(v) for v in (x0, y + 6, y - 8, y + 12, y + 3, y - 4))
        else:
            d = 'M%s,%sC-40,%s 40,%s %s,%s' % tuple(f1(v) for v in (x0, y + 4, y - 9, y + 9, x1, y - 3))
        o = ''
        if s.key == 'wood':
            o += P(d, fill='none', stroke=s.st.ink, stroke_width=9, stroke_linecap='round')
        if s.key == 'night':
            o += P(d, fill='none', stroke=col, stroke_width=12, opacity='.3', stroke_linecap='round', filter='url(#soft2)')
        o += P(d, fill='none', stroke=col, stroke_width=4.6, opacity='.9', stroke_linecap='round')
        if kind == 1:
            o += P('M-60,%sL10,%s' % (f1(y + 17), f1(y + 15)), fill='none', stroke=col, stroke_width=3, opacity='.7', stroke_linecap='round')
        return o

    # ================= 東西 =================
    def cube(s, tones, mark, both=False, k=1.0):
        """設計稿 book() 的立方體。tones = 左面、右面、頂面；mark(顏色) 畫在左面（both 時右面也畫）。"""
        left, right, top, ink_ = tones
        if s.key == 'wood':
            g = P('M-24,-14L0,-24L24,-14L24,16L0,26L-24,16Z', fill=s.st.ink, transform='scale(1.16)') + P('M-24,-14L0,-4L0,26L-24,16Z', fill=left) + P('M24,-14L0,-4L0,26L24,16Z', fill=right) + P('M-24,-14L0,-24L24,-14L0,-4Z', fill=top)
        elif s.key == 'night':
            g = P('M-24,-14L0,-4L0,26L-24,16Z', fill=left) + P('M24,-14L0,-4L0,26L24,16Z', fill=right) + P('M-24,-14L0,-24L24,-14L0,-4Z', fill=top)
        else:
            g = P(round_poly([(-28, -16), (0, -28), (28, -16), (28, 18), (0, 30), (-28, 18)], 7), fill=ink_) + P(round_poly([(-25, -13), (0, -3), (0, 26), (-25, 16)], 5), fill=left) + P(round_poly([(25, -13), (0, -3), (0, 26), (25, 16)], 5), fill=right) + P(round_poly([(-25, -15), (0, -25), (25, -15), (0, -5)], 5), fill=top)
        g += G(mark, transform='matrix(1,.417,0,1,-12.2,6)')
        if both:
            g += G(mark, transform='matrix(1,-.417,0,1,12.2,6)')
        return G(g, transform='scale(%.3f)' % k)

    BOLT = 'M-3,-10L3,-9L.5,-2L6,-1.5L-4,11L-1,2L-6.5,2Z'

    def mark(s, kind, col):
        st = dict(fill='none', stroke=col, stroke_width=3.4, **LIT)
        if kind == 'instant':
            return P(s.BOLT, fill=col)
        if kind == 'double':     # 兩個往上的箭頭
            return P('M-6.5,-1L0,-8L6.5,-1M-6.5,8L0,1L6.5,8', **st)
        if kind == 'shock':      # 頭上轉星星：一圈加一顆星
            return P(path(star(5, 6.4, 2.8, turn=-math.pi / 2)), fill=col, transform='translate(0,-3)') + '<ellipse cx="0" cy="6.5" rx="8" ry="3.2" fill="none" stroke="%s" stroke-width="2.4"></ellipse>' % col
        if kind == 'lethal':     # 骷髏
            return P('M-7.5,-3C-7.5,-12 7.5,-12 7.5,-3C7.5,1 5.4,2.6 4.4,3.4L4.4,8L-4.4,8L-4.4,3.4C-5.4,2.6 -7.5,1 -7.5,-3ZM-4.9,-2.4A2.2,2.4 0 1 0 -.5,-2.4A2.2,2.4 0 1 0 -4.9,-2.4ZM.5,-2.4A2.2,2.4 0 1 0 4.9,-2.4A2.2,2.4 0 1 0 .5,-2.4Z', fill=col, fill_rule='evenodd')
        if kind == 'chain':      # 兩個扣在一起的環
            return G('<rect x="-9.5" y="-3.6" width="11" height="7.2" rx="3.6" fill="none" stroke="{0}" stroke-width="2.7"></rect><rect x="-1.5" y="-3.6" width="11" height="7.2" rx="3.6" fill="none" stroke="{0}" stroke-width="2.7"></rect>'.format(col), transform='rotate(-38)')
        return P('M-5,-5.5C-5,-12.5 5.5,-12.5 5.5,-5.5C5.5,-1 0,-1 0,3.4', fill='none', stroke=col, stroke_width=4, **LIT) + E(0, 9.2, 2.5, 2.5, fill=col)

    BOOKS = {
        'night': dict(instant=('#FF8A3C', '#C24A2C'), double=('#3FA7F5', '#2360B4'), shock=('#F2C230', '#B07A14'), lethal=('#F0365E', '#9A1743'), chain=('#FF7BC8', '#B03A8C')),
        'wood': dict(instant=('#C6503A', '#93261F'), double=('#3F78B0', '#1F4478'), shock=('#7D5590', '#4D3260'), lethal=('#4A5270', '#2C3350'), chain=('#6C9440', '#3E6130')),
        'gummy': dict(instant=('#8E55F0', '#6F3AD0', '#5B2CB0'), double=('#FF9D1E', '#EC7A08', '#B9560A'), shock=('#3FA2FF', '#1F7BE0', '#1457A8'), lethal=('#FF5470', '#DE2F52', '#A81838'), chain=('#2DC58E', '#17A172', '#0E7352')),
    }
    TOPS = {'night': '#FFF0C2', 'wood': '#F2E4C4', 'gummy': '#FFF6E4'}
    MARKS = {'night': '#FFF0C2', 'wood': '#EFB935', 'gummy': '#FFE14A'}

    def book(s, kind, glow=True):
        t = s.BOOKS[s.key][kind]
        o = E(0, 0, 80, 64, fill='url(#warm)', opacity='.9') if s.key == 'night' and glow else ''
        col = s.MARKS[s.key]
        if s.key == 'gummy' and kind in ('double', 'shock', 'lethal', 'chain'):
            col = '#FFFFFF'
        if s.key == 'night' and kind == 'shock':
            col = '#5A2A08'
        return o + s.cube((t[0], t[1], s.TOPS[s.key], t[2] if len(t) > 2 else s.st.ink), s.mark(kind, col))

    def itembox(s):
        """問號箱：跟書同一種立方體，大一號、兩面都有問號、頂面有一條緞帶。"""
        tones = {'night': ('#8F7BF5', '#5A45BE', '#DCD3FF', ''), 'wood': ('#EFB935', '#B9781C', '#FBE59B', ''), 'gummy': ('#FFC524', '#F29C12', '#FFF2A0', '#B96A08')}[s.key]
        col = {'night': '#FFF0C2', 'wood': s.st.ink, 'gummy': '#FFFFFF'}[s.key]
        rib = {'night': '#FFC76B', 'wood': '#C6503A', 'gummy': '#FF5470'}[s.key]
        o = E(0, 0, 80, 64, fill='url(#hb)', opacity='.75') if s.key == 'night' else ''
        g = s.cube(tones, s.mark('?', col), True)
        g += P('M-14.5,-10L9.5,-20L14.5,-18L-9.5,-8Z', fill=rib) + P('M14.5,-10L-9.5,-20L-14.5,-18L9.5,-8Z', fill=rib) + E(0, -14, 4.2, 3, fill=mix(rib, '#ffffff', .35))
        return o + G(g, transform='scale(1.16)')

    def jelly(s):
        o = E(0, -6, 46, 34, fill='url(#teal)', opacity='.75') if s.key == 'night' else ''
        return o + s.st.gem_art()

    def mine(s):
        """地雷：從正上方看的一灘黏液。"""
        rng = random.Random(3)
        pts = [(math.cos(i / 11 * TAU) * 88 * rng.uniform(.76, 1.12), math.sin(i / 11 * TAU) * 80 * rng.uniform(.76, 1.12)) for i in range(11)]
        d = smooth(pts, True)
        c, dk, l = {'night': ('#A45BFF', '#5B2AA8', '#E9C8FF'), 'wood': ('#7D5590', '#4D3260', '#CDB3D6'), 'gummy': ('#8E55F0', '#5B2CB0', '#D9C2FF')}[s.key]
        line = dict(stroke=s.st.ink, stroke_width=9, stroke_linejoin='round') if s.key == 'wood' else {}
        o = E(0, 0, 124, 118, fill='#A45BFF', opacity='.42', filter='url(#soft)') if s.key == 'night' else ''
        o += P(d, fill=dk, transform='translate(3,8)', **line) + P(d, fill=c, **line) + P(d, fill=mix(c, l, .35), transform='translate(-6,-8) scale(.72)')
        for x, y, q in ((-30, -26, 20), (26, 10, 26), (-20, 34, 13), (44, -34, 12), (92, 52, 11), (-96, 24, 9)):
            o += E(x, y, q, q, fill=mix(c, dk, .35), **(dict(stroke=s.st.ink, stroke_width=5) if s.key == 'wood' else {})) + E(x - q * .12, y - q * .14, q * .74, q * .74, fill=mix(c, l, .6)) + E(x - q * .3, y - q * .36, q * .24, q * .2, fill='#fff')
        return o

    ITEM = {
        'night': dict(shield=('#6C55D9', '#4A36AC', '#B9A8FF'), spring=('#2F86E0', '#1D5AA8', '#A5D2FF'), mine=('#2E9C74', '#1C6B52', '#9CEBCB'), quake=('#E0476A', '#A02448', '#FFB4C1'), grow=('#D257BC', '#92348A', '#FFBDF0')),
        'wood': dict(shield=('#24508B',), spring=('#C98A1C',), mine=('#54752A',), quake=('#C6503A',), grow=('#7D5590',)),
        'gummy': dict(shield=('#7D45E0', '#4F229F'), spring=('#FF9D1E', '#C96C00'), mine=('#3FB54A', '#22803A'), quake=('#FF5470', '#B9274A'), grow=('#FF6FC0', '#C03A8C')),
    }

    def item(s, kind):
        """道具圖示：設計稿道具鈕的圓（填滿整張）加白色圖案。畫布 100x100，中心在 0。"""
        t = s.ITEM[s.key][kind]
        w = '#F2E4C4' if s.key == 'wood' else '#FFFFFF'
        clip = '<clipPath id="c"><circle cx="0" cy="0" r="46"></circle></clipPath>'
        if s.key == 'wood':
            o = E(0, 0, 50, 50, fill=s.st.ink) + E(0, 0, 44.5, 44.5, fill=t[0])
        elif s.key == 'night':
            o = clip + E(0, 0, 50, 50, fill=t[2]) + E(0, 0, 46, 46, fill=t[1]) + G(E(0, -8, 47, 47, fill=t[0]), clip_path='url(#c)')
        else:
            o = clip + E(0, 0, 50, 50, fill='#fff') + E(0, 0, 44, 44, fill=t[0]) + '<clipPath id="d"><circle cx="0" cy="0" r="44"></circle></clipPath>' + G(P('M-60,-60L60,-60L60,-30C30,-46 -30,-46 -60,-30Z', fill='#fff', opacity='.3') + P('M-60,60L60,60L60,28C30,46 -30,46 -60,28Z', fill=t[1], opacity='.55'), clip_path='url(#d)')
        dk = s.st.ink if s.key == 'wood' else t[1]
        st = dict(fill='none', stroke=w, stroke_width=6.4, **LIT)
        if kind == 'shield':
            g = P('M0,-24L22,-15C22,8 14,20 0,27C-14,20 -22,8 -22,-15Z', fill=w)
        elif kind == 'spring':
            g = P('M-17,-24L17,-24M-17,24L17,24', **dict(st, stroke_width=8)) + P('M-13,-16L13,-9L-13,0L13,8L-13,16', **dict(st, stroke_width=6))
        elif kind == 'mine':
            g = P(smooth([(-29, 12), (-20, 2), (-2, 0), (16, 0), (28, 9), (22, 20), (0, 23), (-22, 21)], True), fill=w) + E(-5, -10, 9, 9, fill=w) + E(13, -18, 6.5, 6.5, fill=w) + E(-8, -13, 2.6, 2.6, fill=dk) + E(12, 11, 4, 4, fill=dk) + E(-13, 13, 3, 3, fill=dk)
        elif kind == 'quake':
            g = P(round_poly([(-28, 8), (-3, 8), (3, 14), (-3, 19), (2, 25), (-28, 25)], 4), fill=w) + P(round_poly([(5, 8), (28, 8), (28, 25), (9, 25), (4, 19), (10, 14)], 4), fill=w) + P('M0,0L0,-24M-13,-2L-22,-17M13,-2L22,-17', **st)
        else:
            g = E(0, 2, 13, 12, fill=w) + E(-4.4, 1, 2, 3, fill=dk) + E(4.4, 1, 2, 3, fill=dk)
            for a in (45, 135, 225, 315):
                g += G(P('M20,0L30,0M25,-7L32,0L25,7', **dict(st, stroke_width=5)), transform='rotate(%d)' % a)
        return o + g

    # ---- 木箱（正面、頂面、碎掉） ----
    def crate_tones(s):
        return {'night': ('#6A4B84', '#4A3263', '#FFC76B', '#2A1D45', '#8A6AA6'), 'wood': ('#C99B5A', '#9A6B34', '#C6503A', '#1B2238', '#E6C68A'), 'gummy': ('#FFD9A0', '#F2B870', '#FF7D9C', '#C98B52', '#FFF0CF')}[s.key]

    def crate(s, face):
        board, gap, metal, ink_, light = s.crate_tones()
        o = '<rect x="-64" y="-64" width="128" height="128" fill="%s"></rect>' % ink_
        o += '<rect x="-60" y="-60" width="120" height="120" rx="7" fill="%s"></rect>' % (board if face == 'side' else light)
        for y in (-20, 20):
            o += P('M-56,%dL56,%d' % (y, y), stroke=gap, stroke_width=5, stroke_linecap='round')
        if face == 'side':
            o += P('M-46,46L46,-46', stroke=ink_, stroke_width=25) + P('M-46,46L46,-46', stroke=light, stroke_width=17)
        o += '<rect x="-52" y="-52" width="104" height="104" rx="5" fill="none" stroke="%s" stroke-width="13"></rect>' % (mix(board, light, .5) if face == 'side' else board)
        for x in (-1, 1):
            for y in (-1, 1):
                o += G(P(round_poly([(-62, -62), (-28, -62), (-28, -46), (-46, -46), (-46, -28), (-62, -28)], 5), fill=metal, stroke=ink_, stroke_width=3) + E(-53, -53, 3.4, 3.4, fill=ink_), transform='scale(%d,%d)' % (x, y))
        return o

    def crate_broken(s):
        board, gap, metal, ink_, light = s.crate_tones()
        rng, o = random.Random(12), ''
        for i in range(20):
            a, r = i * 2.4 + rng.uniform(-.2, .2), 14 + i * 3.7
            w, h = rng.uniform(20, 34), rng.uniform(8, 12)
            pts = [(-w, -h), (w - 6, -h), (w, -h * .2), (w - 5, h), (-w + 5, h), (-w - 3, 0)]
            col = metal if i % 5 == 0 else [board, light, mix(board, light, .5)][i % 3]
            o += G(P(path(pts), fill=ink_ if s.key != 'gummy' else gap, transform='translate(2,4)', opacity='.55') + P(path(pts), fill=col, stroke=ink_ if s.key != 'gummy' else gap, stroke_width=4, stroke_linejoin='round') + P('M%s,0L%s,0' % (f1(-w * .6), f1(w * .4)), stroke=gap, stroke_width=2), transform='translate(%s,%s) rotate(%d)' % (f1(math.cos(a) * r), f1(math.sin(a) * r), rng.randint(0, 180)))
        return o

    def chips(s, i):
        """碎片 2x2 四種，白的，遊戲裡乘上顏色（木版畫多一圈墨線，乘完還是墨色）。"""
        if s.key == 'wood':
            pts = [[(-22, -16), (18, -24), (26, 10), (-6, 25)], [(-26, 8), (2, -26), (24, 18)], [(-24, -8), (22, -20), (20, 8), (-16, 20)], [(-10, -26), (20, -10), (10, 25), (-23, 12)]][i]
            return P(path(pts), fill='#fff', stroke=s.st.ink, stroke_width=8, stroke_linejoin='round')
        if s.key == 'gummy':
            return P(JELLY, fill='#fff', transform='rotate(%d) translate(0,%d) scale(%.2f)' % (i * 24 - 30, 10, 1.3 - i * .12))
        return E(0, 0, 25 - i * 3, 25 - i * 3, fill='#fff') if i % 2 else sparkle(0, 0, 29, fill='#fff')


# 名字：(格數, 每排幾格, 一格幾像素寬高, 一格多大（單位）, 錨點（從左上，單位）, 每格毫秒, 原本那張在遊戲裡一格寬幾公尺, 畫法)
def sheets(fx):
    seq = lambda fn, *a: (lambda i, n: fn(i / (n - 1.0) if n > 1 else 0, *a))
    loop = lambda fn, *a: (lambda i, n: fn(i, *a))
    k = fx.key
    white = {'night': 'light', 'wood': '', 'gummy': ''}[k]
    big = {'night': 300, 'wood': 212, 'gummy': 212}[k]
    return {
        'slam-burst': dict(n=8, cols=4, px=(400, 400), size=(404, 404), ms=45, was=5.346, ground=1, tint=white, draw=seq(fx.slam)),
        'shockwave-ring': dict(n=8, cols=4, px=(256, 256), size=(300, 300), ms=62, was=300 / S, ground=1, tint=white, draw=seq(fx.shock, 146)),
        'ring-amber': dict(n=8, cols=4, px=(256, 256), size=(298, 298), ms=40, was=298 / S, ground=1, tint={'night': 'glow', 'wood': '', 'gummy': 'body'}[k], draw=seq(fx.ring_amber, 131)),
        'ring-cream': dict(n=8, cols=4, px=(256, 256), size=(210, 210), ms=40, was=210 / S, ground=1, tint=white, draw=seq(fx.ring_cream, 92)),
        'ring-red': dict(n=8, cols=4, px=(320, 320), size=(412, 412), ms=40, was=412 / S, ground=1, tint='', draw=seq(fx.ring_red, 181)),
        'halo-amber': dict(n=4, cols=4, px=(192, 192), size=(128, 128), ms=35, was=128 / S, draw=seq(fx.halo)),
        'halo-red': dict(n=4, cols=4, px=(192, 192), size=(128, 128), ms=35, was=128 / S, draw=seq(fx.halo, True)),
        'hit-spark': dict(n=8, cols=4, px=(256, 256), size=(big, big), ms=46, was=3.0, draw=seq(fx.hit)),
        'crit-hit': dict(n=8, cols=4, px=(320, 320), size=(big * 1.4, big * 1.4), ms=55, was=4.4, draw=seq(fx.crit)),
        'kill-burst': dict(n=8, cols=4, px=(320, 320), size=(280, 280), ms=52, was=5.0, draw=seq(fx.kill)),
        'dust-puff': dict(n=8, cols=4, px=(288, 160), size=(180, 100), pivot=(90, 82), ms=60, was=3.0, draw=seq(fx.dust)),
        'death-poof': dict(n=8, cols=4, px=(256, 256), size=(192, 192), pivot=(96, 104), ms=75, was=3.2, draw=seq(fx.poof)),
        'respawn-shimmer': dict(n=10, cols=5, px=(192, 192), size=(128, 128), pivot=(64, 102), ms=75, was=2.3, draw=seq(fx.respawn)),
        'star-burst-pickup': dict(n=8, cols=4, px=(192, 192), size=(108, 108), ms=60, was=1.6, draw=seq(fx.pickup)),
        'bomb-blast': dict(n=10, cols=5, px=(256, 256), size=(256, 256), pivot=(128, 150), ms=70, was=256 / S, draw=seq(fx.bomb)),
        'fire-flame': dict(n=6, cols=6, px=(144, 192), size=(96, 128), pivot=(48, 116), ms=90, was=96 / S, draw=loop(fx.flame)),
        'fire-smoke': dict(n=9, cols=9, px=(144, 240), size=(96, 160), pivot=(48, 150), ms=100, was=96 / S, draw=seq(fx.smoke)),
        'fuse-spark': dict(n=4, cols=4, px=(96, 96), size=(48, 48), ms=60, was=48 / S, draw=loop(fx.fuse)),
        'orb-halo': dict(n=6, cols=6, px=(256, 256), size=(192, 192), ms=110, was=192 / S, draw=loop(fx.orb)),
        'wind-streak-a': dict(n=3, cols=3, px=(256, 64), size=(256, 64), ms=110, was=256 / S, draw=loop(fx.wind, 0)),
        'wind-streak-b': dict(n=3, cols=3, px=(256, 64), size=(256, 64), ms=110, was=256 / S, draw=loop(fx.wind, 1)),
        'wind-streak-c': dict(n=3, cols=3, px=(256, 64), size=(256, 64), ms=110, was=256 / S, draw=loop(fx.wind, 2)),
    }


# 單張圖：路徑：(像素寬高, 一張多大（單位）, 中心對到畫布哪裡（單位）, 畫法)
def singles(fx):
    night = fx.key == 'night'
    j = (96, 96) if night else (48, 48)
    jc = (48, 54) if night else (24, 33)
    c = (168, 168) if night else (76, 76)
    o = {
        'props/jelly.png': ((256, 256) if night else (160, 160), j, jc, fx.jelly),
        'ui/jelly_icon.png': ((96, 92), (40, 38.33), (20, 28), fx.st.gem_art),
        'props/item_cube.png': ((384, 384) if night else (224, 224), c, (c[0] / 2, c[1] / 2), fx.itembox),
        'props/mine.png': ((256, 256), (256, 256), (128, 128), fx.mine),
        'props/crate_side.png': ((256, 256), (128, 128), (64, 64), lambda: fx.crate('side')),
        'props/crate_top.png': ((256, 256), (128, 128), (64, 64), lambda: fx.crate('top')),
        'props/crate_broken.png': ((256, 256), (230, 230), (115, 115), fx.crate_broken),
        'vfx/chips/chips.png': ((128, 128), (128, 128), (0, 0), lambda: ''.join(G(fx.chips(i), transform='translate(%d,%d)' % (32 + 64 * (i % 2), 32 + 64 * (i // 2))) for i in range(4))),
    }
    for b in ('instant', 'double', 'shock', 'lethal', 'chain'):
        o['props/book_cube_%s.png' % b] = ((384, 384) if night else (224, 224), c, (c[0] / 2, c[1] / 2), lambda b=b: fx.book(b))
        o['ui/icon_book_%s.png' % b] = ((128, 128), (64, 64), (32, 31), lambda b=b: fx.book(b, False))
    for i in ('shield', 'spring', 'mine', 'quake', 'grow'):
        o['ui/item_%s.png' % i] = ((256, 256), (100, 100), (50, 50), lambda i=i: fx.item(i))
    return o


def shoot(page, w, h, body, out):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    page.set_viewport_size({'width': int(w), 'height': int(h)})
    page.set_content('<body style="margin:0;background:transparent"><svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" style="display:block">%s</svg></body>' % (w, h, body))
    page.screenshot(path=out, omit_background=True)


def cell(px, size, pivot, x, y, body):
    """把一格擺到大圖的 (x, y)，超出格子的切掉。"""
    return '<svg x="%d" y="%d" width="%d" height="%d" viewBox="%s %s %s %s" overflow="hidden">%s</svg>' % (x, y, px[0], px[1], f1(-pivot[0]), f1(-pivot[1]), f1(size[0]), f1(size[1]), body)


def main():
    from playwright.sync_api import sync_playwright
    only = [a[7:].split(',') for a in sys.argv[1:] if a.startswith('--only=')]
    only = only[0] if only else None
    keys = [a for a in sys.argv[1:] if not a.startswith('--')] or list(STYLES)
    with sync_playwright() as p:
        b = p.chromium.launch(channel='chrome')
        page = b.new_page()
        for key in keys:
            fx = Fx(key)
            base = os.path.join(ROOT, 'assets', 'looks', key)
            for rel, (px, size, ctr, draw) in singles(fx).items():
                if only and not any(w in rel for w in only):
                    continue
                shoot(page, px[0], px[1], fx.defs() + cell(px, size, ctr, 0, 0, draw()), os.path.join(base, rel))
            for name, d in sheets(fx).items():
                if only and name not in only:
                    continue
                n, cols, px, size = d['n'], d['cols'], d['px'], d['size']
                rows = -(-n // cols)
                pivot = d.get('pivot', (size[0] / 2, size[1] / 2))
                body = fx.defs() + ''.join(cell(px, size, pivot, i % cols * px[0], i // cols * px[1], d['draw'](i, n)) for i in range(n))
                folder = os.path.join(base, 'vfx', name)
                shoot(page, cols * px[0], rows * px[1], body, os.path.join(folder, 'sprite-sheet.png'))
                m = {'schema': 'pvfx.fx.export-manifest/1', 'program': 'tools/art/looks/draw_look_fx.py:' + name, 'tier': 'strict', 'loop_mode': 'none',
                     'source_size': list(px), 'pivot': [round(pivot[0] * px[0] / size[0], 2), round(pivot[1] * px[1] / size[1], 2)],
                     'width_scale': round(size[0] / S / d['was'], 3)}
                if d.get('ground'):
                    m['ground_stretch'] = 1
                if d.get('tint'):
                    m['tint'] = d['tint']
                m['frames'] = [{'frame': i, 'duration': {'numerator_ms': d['ms'], 'denominator': 1}, 'sheet': {'image': 'sprite-sheet.png', 'x': i % cols * px[0], 'y': i // cols * px[1], 'width': px[0], 'height': px[1], 'scale': 1}} for i in range(n)]
                with open(os.path.join(folder, 'manifest.json'), 'w', encoding='utf-8', newline='\n') as f:
                    json.dump(m, f, ensure_ascii=False, indent=1)
            print(key, 'ok')
        b.close()


if __name__ == '__main__':
    main()
