"""場上的木箱、問號箱、技能書封面，換成跟場地同一套畫法。尺寸與碰撞在程式裡，這裡只換圖。
輸出 assets/arena/style2/props/。用法：python a2_props.py"""
from PIL import ImageDraw
from s2 import *

N = Noise(77)
r = N.r
INK = np.array((14, 11, 22)) / 255
OUTDIR = "assets/arena/style2/props/"


def grid(h, w):
    return np.mgrid[0:h, 0:w].astype(np.float32)


def boards(w, h, count, base=.46, across=False):
    """直的木板 count 片；across＝橫的"""
    if across:
        return boards(h, w, count, base).transpose(1, 0, 2)
    im = np.zeros((h, w, 3), np.float32)
    cuts = np.linspace(0, w, count + 1).astype(int)
    for a, b in zip(cuts, cuts[1:]):
        q = b - a
        y, x = grid(h, q)
        g = np.abs(((x / q * 3 + .25 * np.sin(y / h * 7 + a) + .5 * N.fbm(h, q, 2, 4, 3)) % 1) - .5) * 2
        H = 3 * st(0, .55, g) + 4 * N.fbm(h, q, 4, 8, 3) + 7 * np.minimum(edge(h, q, 6), 1)
        p = paint(H, "wood", .85, base + r.uniform(-.05, .05), .9, .4, 4, 0, False)
        im[:, a:b] = mix(p, INK, st(.5, 0, edge(h, q, 5)) * .9)
    return im


def rivet(im, cx, cy, rad, ramp_name="iron"):
    y, x = grid(*im.shape[:2])
    q = np.hypot(x - cx, y - cy)
    im = mix(im, INK, st(rad * 1.35, rad, q) * .9)
    return mix(im, ramp(.68 - (x - cx + y - cy) / rad / 4.2, ramp_name), st(rad, rad * .82, q))


def frame_(im, wide, ramp_name, base=.50):
    h, w = im.shape[:2]
    y, x = grid(h, w)
    e = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y))
    H = 8 * st(0, 7, np.minimum(e, wide - e)) + 3 * N.fbm(h, w, 12, 12, 3)
    im = mix(im, im * .45, st(wide + 12, wide, e) * .8)
    im = mix(im, paint(H, ramp_name, 1.0, base, .95, .4, 4, 0, False), (e < wide).astype(float))
    return mix(im, INK, np.maximum(st(3, .8, np.abs(e - wide)), st(3, .5, e)) * .9)


def stroke(shape, size, wide):
    """把折線畫成 0..1 的遮罩（3 倍大再縮小）"""
    h, w = size
    im = Image.new("L", (w * 3, h * 3), 0)
    d = ImageDraw.Draw(im)
    for pts in shape:
        P = [(x * 3, y * 3) for x, y in pts]
        d.line(P, fill=255, width=int(wide * 3), joint="curve")
        for x, y in P:
            q = wide * 1.5
            d.ellipse((x - q, y - q, x + q, y + q), fill=255)
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255


def poly(shape, size):
    h, w = size
    im = Image.new("L", (w * 3, h * 3), 0)
    for pts in shape:
        ImageDraw.Draw(im).polygon([(x * 3, y * 3) for x, y in pts], fill=255)
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255


def emboss(im, m, name="gold", base=.60, out=5):
    """浮雕圖案：外圈一道近黑的邊、本體有高低"""
    m = np.asarray(m, np.float32)
    H = 10 * gaussian_filter(m, 3) + 1.5 * N.fbm(*m.shape, 12, 12, 3)
    im = mix(im, INK, np.clip(gaussian_filter(m, out) * 2.6, 0, 1) * .9)
    return mix(im, paint(H, name, .9, base, .9, .35, 4, 0, False), m)


def crate():
    n = 256
    y, x = grid(n, n)
    im = boards(n, n, 5, .52)
    d = np.abs((x - y) * .7071)                                        # 斜撐
    H = 8 * st(24, 17, d) + 3 * N.fbm(n, n, 10, 10, 3)
    im = mix(im, im * .4, st(36, 24, d) * .8)
    im = mix(im, paint(H, "wood", .9, .64, .9, .4, 4), (d < 24).astype(float))
    im = mix(im, INK, st(3, .8, np.abs(d - 24)) * .9)
    im = frame_(im, 38, "wood", .62)
    for cx in (0, 1):
        for cy in (0, 1):                                              # 四角鐵片
            u, v = np.abs(x - cx * (n - 1)), np.abs(y - cy * (n - 1))
            m = ((u < 62) & (v < 38)) | ((u < 38) & (v < 62))
            H = 6 * gaussian_filter(m.astype(np.float32), 3) + 3 * N.fbm(n, n, 14, 14, 3)
            im = mix(im, INK, np.clip(gaussian_filter(m.astype(np.float32), 2.5) * 2.4, 0, 1) * .9)
            im = mix(im, paint(H, "iron", 1.0, .50, .9, .4, 4, 0, False), m.astype(float))
            for a, b in ((19, 19), (50, 19), (19, 50)):
                im = rivet(im, abs(cx * (n - 1) - a), abs(cy * (n - 1) - b), 6, "gold")
    save(OUTDIR + "crate_side.png", im)
    top = frame_(boards(n, n, 5, .56, True), 30, "wood", .62)
    for cx in (15, n - 16):
        for cy in (15, n - 16):
            top = rivet(top, cx, cy, 8)
    save(OUTDIR + "crate_top.png", top)
    # 碎箱：散開的斷木板，邊緣硬、外面透明
    im, al = np.zeros((n, n, 3), np.float32), np.zeros((n, n), np.float32)
    src = boards(300, 40, 1, .50, True)
    for i in range(13):
        a, q = i * 2.4 + r.uniform(-.3, .3), (i / 13) ** .6 * 78
        cx, cy, t = n / 2 + np.cos(a) * q, n / 2 + np.sin(a) * q, r.uniform(0, 3.14)
        L, w = r.uniform(34, 62), r.uniform(11, 17)
        u, v = (x - cx) * np.cos(t) + (y - cy) * np.sin(t), -(x - cx) * np.sin(t) + (y - cy) * np.cos(t)
        jag = L - 9 * np.abs(((v / w * 1.7 + i) % 1) - .5) * 2                # 斷口是鋸齒
        m = (np.abs(v) < w) & (np.abs(u) < jag)
        inner = (np.abs(v) < w - 3) & (np.abs(u) < jag - 3)
        sh = (np.abs(v - 4) < w + 2) & (np.abs(u - 4) < jag + 2)
        im = mix(im, INK, (sh & ~m).astype(float))
        al = np.maximum(al, np.maximum(m * 1.0, sh * .75))
        c = np.stack([map_coordinates(src[..., k], [np.clip(v / w * 18 + 20, 0, 39), np.clip(u + 150, 0, 299)], order=1) for k in range(3)], -1)
        im = mix(im, INK, m.astype(float))
        im = mix(im, c * (.95 + .25 * r.random()), inner.astype(float))
    save(OUTDIR + "crate_broken.png", np.dstack([im, al]))


def itembox():
    n = 256
    im = ramp(.66 + .5 * (N.fbm(n, n, 5, 5, 4) - .5), [(40, 14, 26), (92, 30, 26), (150, 60, 24), (206, 104, 28), (246, 162, 54), (255, 226, 140)])
    im = frame_(im, 34, "gold", .72)
    for cx in (17, n - 18):
        for cy in (17, n - 18):
            im = rivet(im, cx, cy, 11, "iron")
    # 「？」自己畫：一道弧加一個點
    arc = [(128 + 42 * np.cos(t), 98 + 40 * np.sin(t)) for t in np.linspace(np.pi * 1.02, np.pi * 2.30, 22)] + [(134, 146), (128, 166)]
    m = np.maximum(stroke([arc], (n, n), 25), stroke([[(128, 199), (128, 200)]], (n, n), 29))
    save(OUTDIR + "itembox.png", emboss(im, m, "bone", .88, 6))


def books():
    w, h = 256, 384
    cx, cy = w / 2 + 10, h / 2
    ring = lambda ox, oy, a, b, rot: [(ox + np.cos(t) * a * np.cos(rot) - np.sin(t) * b * np.sin(rot), oy + np.cos(t) * a * np.sin(rot) + np.sin(t) * b * np.cos(rot)) for t in np.linspace(0, 6.283, 30)]
    blade = lambda ox, oy, L, wd, rot: [(ox + u * np.cos(rot) - v * np.sin(rot), oy + u * np.sin(rot) + v * np.cos(rot)) for u, v in [(-L, 0)] + [(L * np.cos(t), -wd * np.sin(t)) for t in np.linspace(3.0, .1, 14)] + [(L, 0)] + [(L * np.cos(t), -wd * .35 * np.sin(t)) for t in np.linspace(.1, 3.0, 14)]]
    size = (h, w)
    marks = {
        "chain": ([(36, 8, 44), (90, 22, 88), (150, 44, 130), (200, 82, 168), (236, 150, 204)], np.maximum(stroke([ring(cx - 30, cy + 22, 40, 22, -.7)], size, 13), stroke([ring(cx + 30, cy - 28, 40, 22, -.7)], size, 13))),
        "double": ([(48, 14, 22), (116, 42, 18), (188, 84, 20), (236, 138, 40), (255, 200, 100)], poly([blade(cx - 4, cy - 16, 78, 46, -.35), blade(cx + 4, cy + 44, 78, 46, -.35)], size)),
        "instant": ([(6, 28, 40), (12, 74, 84), (24, 128, 132), (60, 184, 176), (150, 230, 210)], poly([[(cx + 26, cy - 88), (cx - 50, cy + 14), (cx - 6, cy + 14), (cx - 28, cy + 88), (cx + 52, cy - 22), (cx + 6, cy - 22)]], size)),
        "lethal": ([(34, 4, 20), (88, 8, 26), (142, 18, 28), (190, 40, 36), (232, 96, 70)], None),
        "shock": ([(22, 10, 48), (54, 28, 96), (88, 54, 144), (132, 96, 188), (190, 160, 226)], None),
    }
    y, x = grid(h, w)
    for name, (col, m) in marks.items():
        if name == "lethal":                                              # 一劍劈開的盾（不放骷髏）
            q = np.hypot(x - cx, y - cy)
            sh = st(72, 70, q) * st(5, 8, np.abs(x - cx + 8 * np.sin(y * .11) + (y - cy) * .25))
            m = np.maximum(sh * st(4, 6, np.abs(q - 50)), 0)
        elif name == "shock":                                             # 一圈一圈往外震的石環加裂口
            q, an = np.hypot(x - cx, (y - cy) * 1.0), np.arctan2(y - cy, x - cx)
            m = np.maximum(st(20, 18, q), np.maximum(st(7, 5, np.abs(q - 40)), st(8, 6, np.abs(q - 70)) * (np.abs(((an / 6.283 * 6) % 1) - .5) < .36)))
        g = 6 * N.fbm(h, w, 5, 8, 4) + 2.4 * N.fbm(h, w, 40, 60, 2)
        im = ramp(.46 + .9 * (shade(g, 1.0) - .5) + .2 * cavity(g, 5), col)
        im = frame_(im, 22, "gold", .58)
        spine = (x < 40)                                                  # 書脊：皮革加三道金箍
        im = mix(im, paint(6 * N.fbm(h, w, 6, 9, 3) + 6 * np.sin(np.clip(x / 40, 0, 1) * 3.14), "leather", 1.0, .46, .9, .4, 4, 0, False), spine.astype(float))
        im = mix(im, INK, st(4, 1, np.abs(x - 41)) * .9)
        for yy in (60, h / 2, h - 60):
            k = np.abs(y - yy)
            im = mix(im, ramp(.80 - k / 22, "gold"), (spine & (k < 9)).astype(float))
            im = mix(im, INK, (spine & (k >= 9) & (k < 12)).astype(float) * .8)
        for a in (w - 13, 54):
            for b in (13, h - 14):
                im = rivet(im, a, b, 9, "iron")
        save(OUTDIR + "book_%s.png" % name, emboss(im, m, "bone" if name != "lethal" else "iron", .74 if name != "lethal" else .66))


crate(); itembox(); books()
