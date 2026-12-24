# -*- coding: utf-8 -*-
"""共用零件：照遊戲鏡頭（俯角 55 度、視角 30 度）把世界座標投影到 1560x720 的畫面，三種風格共用同一場戰鬥。"""
import math, random

W, H = 1560, 720
PITCH, HALF = math.radians(55), math.radians(15)


def f1(v):
    return ('%.1f' % v).rstrip('0').rstrip('.') or '0'


class Cam:
    def __init__(s, fx=0.0, fz=0.0, size=14.0, cx=W / 2, cy=H / 2):
        s.fx, s.fz, s.d, s.cx, s.cy = fx, fz, size / 2 / math.tan(HALF), cx, cy
        s.F = H / 2 / math.tan(HALF)

    def p(s, x, y, z):
        rx, ry, rz = x - s.fx, y - s.d * math.sin(PITCH), z - s.fz - s.d * math.cos(PITCH)
        dep = -ry * math.sin(PITCH) - rz * math.cos(PITCH)
        up = ry * math.cos(PITCH) - rz * math.sin(PITCH)
        return s.cx + rx / dep * s.F, s.cy - up / dep * s.F, s.F / dep


def path(pts, close=True):
    return 'M' + ' L'.join('%s,%s' % (f1(a), f1(b)) for a, b in pts) + ('Z' if close else '')


def smooth(pts, close=False):
    """通過各點的圓滑曲線（Catmull-Rom）。"""
    n = len(pts)
    o = 'M%s,%s' % (f1(pts[0][0]), f1(pts[0][1]))
    for i in range(n if close else n - 1):
        g = (lambda k: pts[k % n]) if close else (lambda k: pts[max(0, min(n - 1, k))])
        a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2)
        o += 'C%s,%s %s,%s %s,%s' % tuple(f1(v) for v in (
            b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6, c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6, c[0], c[1]))
    return o + ('Z' if close else '')


def P(d, **a):
    return '<path d="%s"%s></path>' % (d, attrs(a))


def attrs(a):
    return ''.join(' %s="%s"' % (k.rstrip('_').replace('_', '-'), f1(v) if isinstance(v, float) else v) for k, v in a.items())


def E(cx, cy, rx, ry, **a):
    return '<ellipse cx="%s" cy="%s" rx="%s" ry="%s"%s></ellipse>' % (f1(cx), f1(cy), f1(rx), f1(ry), attrs(a))


def G(body, **a):
    return '<g%s>%s</g>' % (attrs(a), body)


def mix(a, b, t):
    A, B = [[int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in (a, b)]
    return '#' + ''.join('%02x' % max(0, min(255, round(x + (y - x) * t))) for x, y in zip(A, B))


def circle3(cam, x, z, r, y=0.0, n=40, squash=1.0):
    return [cam.p(x + math.cos(i / n * math.tau) * r, y, z + math.sin(i / n * math.tau) * r * squash)[:2] for i in range(n)]


def rough_circle3(cam, x, z, r, rng, y=0.0, n=14, j=.08):
    return [cam.p(x + math.cos(i / n * math.tau) * r * (1 + rng.uniform(-j, j)), y,
                  z + math.sin(i / n * math.tau) * r * (1 + rng.uniform(-j, j)))[:2] for i in range(n)]


def round_poly(pts, r):
    """四角形磨圓角。"""
    n, o = len(pts), ''
    for i in range(n):
        a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
        la, lc = math.dist(a, b) or 1, math.dist(b, c) or 1
        ra, rc = min(r, la * .45) / la, min(r, lc * .45) / lc
        s = (b[0] + (a[0] - b[0]) * ra, b[1] + (a[1] - b[1]) * ra)
        e = (b[0] + (c[0] - b[0]) * rc, b[1] + (c[1] - b[1]) * rc)
        o += ('M' if i == 0 else 'L') + '%s,%s' % (f1(s[0]), f1(s[1])) + 'Q%s,%s %s,%s' % tuple(f1(v) for v in (*b, *e))
    return o + 'Z'


def flagstones(rng, half=8.0):
    """不規則石板：一列一列、寬窄不一。回傳 (x0,x1,z0,z1)。"""
    out, z = [], -half
    rows = [1.5, 1.8, 1.4, 1.7, 1.6, 1.5, 1.8, 1.4, 1.7, 1.6]
    k = 2 * half / sum(rows)
    for r in rows:
        r *= k
        ws = [rng.uniform(1.5, 3.1) for _ in range(8)]
        ws = ws[:next(i for i in range(1, 9) if sum(ws[:i]) > 14.5)]
        q, x = 2 * half / sum(ws), -half
        for w in ws:
            out.append((x, x + w * q, z, z + r))
            x += w * q
        z += r
    return out


def wall_stones(rng, a=-9.0, b=9.0):
    """牆頂的石頭：長短、高矮不一。"""
    out, x = [], a
    while x < b - .01:
        w = rng.uniform(1.25, 2.7)
        if b - x - w < 1.1:
            w = b - x
        out.append((x, x + w, rng.uniform(.74, 1.02)))
        x += w
    return out


BODY = 'M-50,-16C-53,-60 -29,-86 0,-86C29,-86 53,-60 50,-16C49,3 35,7 0,7C-35,7 -49,3 -50,-16Z'
SPROUT = ('M0,-84C-1,-92 0,-97 2,-103', 'M2,-101C-6,-117 -24,-118 -33,-108C-24,-98 -9,-95 2,-101Z', 'M2,-101C9,-114 25,-114 32,-104C24,-95 11,-94 2,-101Z')
CROWN = 'M-27,-80L-33,-113L-15,-99L0,-121L15,-99L33,-113L27,-80C10,-75 -10,-75 -27,-80Z'
JELLY = 'M-15,-13C-15,-20 -12,-23 -5,-23L6,-23C13,-23 16,-20 16,-13L16,-3C16,4 13,6 6,6L-5,6C-12,6 -15,4 -15,-3Z'


def face(kind, ink, w=1.0, white='#fff'):
    st = dict(fill='none', stroke=ink, stroke_width=4.6 * w, stroke_linecap='round', stroke_linejoin='round')
    if kind == 'hurt':
        return P('M-28,-48L-15,-40L-28,-32M28,-48L15,-40L28,-32', **st) + E(0, -20, 8, 9, fill=ink)
    if kind == 'smash':
        o = P('M-29,-49L-11,-41M29,-49L11,-41', **st) + E(-18, -34, 6, 7, fill=ink) + E(18, -34, 6, 7, fill=ink)
        return o + P('M-13,-22C-6,-26 6,-26 13,-22C12,-8 -12,-8 -13,-22Z', fill=ink)
    if kind == 'happy':
        return P('M-27,-36C-24,-45 -14,-45 -11,-36M27,-36C24,-45 14,-45 11,-36', **st) + P('M-11,-25C-10,-9 10,-9 11,-25Z', fill=ink)
    if kind == 'sad':
        return (E(-18, -34, 6, 8, fill=ink) + E(18, -34, 6, 8, fill=ink) + E(-20, -37, 2.2, 2.6, fill=white) + E(16, -37, 2.2, 2.6, fill=white)
                + P('M-9,-15C-5,-21 5,-21 9,-15', **st) + P('M-28,-47L-14,-50M28,-47L14,-50', **st))
    o = E(-18, -36, 6.4, 9, fill=ink) + E(18, -36, 6.4, 9, fill=ink) + E(-20.4, -39.5, 2.4, 3, fill=white) + E(15.6, -39.5, 2.4, 3, fill=white)
    if kind == 'smug':
        return o + P('M-8,-21C-1,-16 8,-17 13,-25', **st)
    return o + P('M-8,-22C-4,-15 4,-15 8,-22', **st)
