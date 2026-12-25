"""後製：遠景推遠、火光暈開、筆觸、主角提亮。讀 算圖/，寫完成圖到上一層。用法：python post.py [start promote free]"""
import os, sys, numpy as np, cv2
HERE = os.path.dirname(os.path.abspath(__file__)); D = os.environ.get("STORY_TMP", HERE + "/算圖") + "/"; OUT = os.environ.get("STORY_OUT", os.path.dirname(HERE)) + "/"
hx = lambda h: np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], "f") / 255
blur = lambda a, s: cv2.GaussianBlur(a, (0, 0), s)
screen = lambda a, b: 1 - (1 - a) * (1 - np.clip(b, 0, 1))
rd = lambda p: cv2.imdecode(np.fromfile(p, np.uint8), cv2.IMREAD_UNCHANGED)[..., 2::-1].astype("f") / 65535
over = lambda a, b, m: a * (1 - m[..., None]) + b * m[..., None]


def kuwahara(img, r):
    """八個扇形，挑最平的那塊的平均：像筆刷，邊緣不會起方塊"""
    y, x = np.mgrid[-r:r + 1, -r:r + 1].astype("f"); d, a = np.hypot(x, y), np.arctan2(y, x)
    num, den = 0, 0
    for k in range(8):
        w = np.exp(-d * d / (2 * (r * .6) ** 2)) * np.clip(1 - np.abs((a - k * np.pi / 4 + np.pi) % (2 * np.pi) - np.pi) / .7, 0, 1) * (d <= r + .3)
        w[r, r] = 1; w = (w / w.sum()).astype("f")
        m = cv2.filter2D(img, -1, w); v = np.clip(cv2.filter2D(img * img, -1, w) - m * m, 0, None).sum(-1)[..., None]
        q = 1 / (1e-4 + v) ** 2; num, den = num + m * q, den + q
    return num / den


def rays(h, w, cx, cy, n, seed, reach):
    y, x = np.mgrid[0:h, 0:w].astype("f"); x, y = x / h - cx, y / h - cy
    a, r, v = np.arctan2(y, x), np.random.default_rng(seed), np.zeros((h, w), "f")
    for _ in range(n):
        d = np.abs((a - r.uniform(-np.pi, np.pi) + np.pi) % (2 * np.pi) - np.pi); v = np.maximum(v, np.clip(1 - d / r.uniform(.03, .10), 0, 1) * r.uniform(.4, 1))
    return blur(v, h / 200) * np.clip(1 - np.hypot(x, y) / reach, 0, 1) ** 1.3


# 遠景色、從幾公尺開始淡、最多淡多少、整體亮度、光束（中心、長度、顏色、強度）、主角提亮
SET = dict(start=("f0a872", 7, .26, 1.08, (1.24, .62, 1.0, "ffb868", .12), 1.10),
           promote=("ffe2b0", 12, .26, 1.0, (1.42, .60, 1.2, "ffe09a", .26), 1.26),
           free=("cfe0ea", 9, .22, 1.04, None, 1.08))


def run(n):
    c, k = rd(D + n + ".png"), rd(D + n + "_mask.png")
    h, w = c.shape[:2]; u = h / 1170
    hero, men, z = k[..., 0], np.clip(k[..., 0] + k[..., 1], 0, 1), k[..., 2] * 60
    hz, z0, hm, gain, ray, hg = SET[n]
    c = np.clip(c * gain, 0, 1)
    bg = over(c, np.broadcast_to(hx(hz), c.shape), np.clip((z - z0) / 26, 0, 1) ** .7 * hm * (z < 58))
    c = over(bg, c, hero * .85)
    lum = c @ np.array([.3, .59, .11], "f")
    if n == "promote":  # 門洞裡面整片亮起來
        y, x = np.mgrid[0:h, 0:w].astype("f") / h
        c = over(c, screen(c, np.broadcast_to(hx("ffd98c"), c.shape) * .75), np.clip((z - 16) / 2.5, 0, 1) * np.clip(1.25 - np.hypot((x - 1.415) / .26, (y - .62) / .42), 0, 1) * (1 - hero))
    if ray:
        c = screen(c, (rays(h, w, ray[0], ray[1], 22, 5, ray[2]) * ray[4] * (1 - .75 * hero))[..., None] * hx(ray[3]))
    p = over(kuwahara(c, max(1, round(5 * u))), kuwahara(c, max(1, round(3 * u))), blur(men, 1.5 * u))
    m = (.80 - .30 * blur(men, 1.5 * u))[..., None]
    c = c * (1 - m) + p * m
    # 主角：背後一圈柔光、邊上一條細暗線、整個亮一點
    c = screen(c, (np.clip(blur(hero, 40 * u) - hero, 0, 1) * .16)[..., None] * hx(hz))
    e = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * max(1, round(u)) + 1,) * 2)
    c = over(c, np.broadcast_to(hx("1c0d0a"), c.shape), np.clip(blur(cv2.dilate(hero, e), .9 * u) - hero, 0, 1) * .55)
    c = over(c, 1 - (1 - np.clip(c, 0, 1)) ** hg, hero)
    c = np.clip(c + .30 * (c - blur(c, 1.6 * u)) * (.35 + .65 * men[..., None]) + .08 * (c - blur(c, 30 * u)), 0, 1)
    c = screen(c, blur(np.clip(c - .82, 0, 1) * 2, 14 * u) * .4 * hx("ffd9a0"))
    # 花的地方少存幾階（看不出來，檔案小很多），天空這種平的地方不動
    g = c.mean(-1); g = g - blur(g, 5 * u); v = np.sqrt(blur(g * g, 5 * u))
    q = np.where(v > .03, 4, np.where(v > .014, 3, np.where(v > .007, 2, 1)))
    q = q[..., None]; im = np.clip(np.round(c * 255 / q) * q, 0, 255).astype("u1")
    cv2.imencode(".png", im[..., ::-1], [cv2.IMWRITE_PNG_COMPRESSION, 9])[1].tofile(OUT + "story_" + n + ".png")
    print(n, w, h, os.path.getsize(OUT + "story_" + n + ".png"))


for n in sys.argv[1:] or SET:
    run(n)
