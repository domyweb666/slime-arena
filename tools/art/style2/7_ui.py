"""第七步：戰鬥介面的石頭與金屬。九宮格石牌、圓鈕的鐵框、寶石面（灰階，程式乘上按鈕色）。用法：python 7_ui.py"""
from s2 import *

N = Noise(31)


def alpha(im, a):
    return np.dstack([np.clip(im, 0, 1), np.clip(a, 0, 1)])


def slab():
    """144×144，邊 40：外圈生鐵、內線亮銅、角上包鐵尖、中間深色石板"""
    n = 288
    y, x = np.mgrid[0:n, 0:n] + .5
    u, v = np.abs(x - n / 2), np.abs(y - n / 2)
    cut = 26
    d = np.minimum(np.minimum(n / 2 - 3 - u, n / 2 - 3 - v), (n - 6 - cut - u - v) / 1.414)     # 切角，正的＝裡面
    g = 5 * N.fbm(n, n, 7, 7, 4) + 2.5 * N.fbm(n, n, 34, 34, 2)
    stone = paint(g, "stone", 1.0, .16, .55, .22, 6, .05 * (1 - y / n)) * (1.02, .94, .96)
    bev = 13 * np.clip(d / 9, 0, 1) - 13 * np.clip((d - 13) / 7, 0, 1)
    iron = paint(bev + .35 * g, "iron", .8, .40, .95, .25, 4, .10 * (1 - 2 * y / n), False) * (1.0, .95, .90)
    im = mix(stone * (1 - .55 * st(44, 20, d))[..., None], iron, st(20.5, 19.5, d))
    gold = ramp(.62 + .4 * (shade(6 * np.exp(-((d - 21) / 2.6) ** 2), 1.0, False) - .5) * 2, "gold")
    im = mix(im, gold, st(4, 2.6, np.abs(d - 21.5)))
    im = mix(im, np.array((8, 6, 12)) / 255, st(2.6, .6, np.abs(d - 26.5)) * .8)
    corner = st(66, 60, (n - 6 - u - v) / 1.414 + 14) * st(9, 11, d + 9)                          # 角上的包鐵
    im = mix(im, iron * 1.18, corner * st(34, 30, d))
    for sx in (-1, 1):
        for sy in (-1, 1):
            a, b = x - n / 2 - sx * (n / 2 - 25), y - n / 2 - sy * (n / 2 - 25)
            q = np.hypot(a, b)
            im = mix(im, np.array((10, 6, 12)) / 255, st(9, 7, q))
            im = mix(im, ramp(.55 - .05 * (a + b * 1.3) / 2, "gold"), st(7, 5.6, q))
    im = mix(im, np.array((8, 6, 12)) / 255, st(3, 0, d))
    a = st(-.8, .8, d)
    save("assets/ui/style2/slab.png", np.asarray(Image.fromarray((alpha(im, a) * 255).astype(np.uint8)).resize((144, 144), Image.LANCZOS)) / 255.)


def rounds():
    n = 512
    y, x = (np.mgrid[0:n, 0:n] + .5 - n / 2) / (n / 2)
    q, a = np.hypot(x, y), np.arctan2(y, x)
    g = 5 * N.fbm(n, n, 9, 9, 4) + 2 * N.fbm(n, n, 50, 50, 2)
    # 鐵框：八顆尖釘、內圈亮銅
    pr = 26 * st(.98, .90, q) * st(.74, .82, q)
    iron = paint(pr + .4 * g, "iron", .55, .40, 1.0, .25, 5, 0, False) * (1.0, .95, .90)
    k = ((a / (2 * np.pi) * 8 + .5) % 1 - .5) * 2 * np.pi / 8 * q
    r = np.hypot(k, q - .865)
    im = mix(iron, np.array((10, 6, 12)) / 255, st(.062, .046, r))
    ca, sa = np.cos(a), np.sin(a)
    im = mix(im, ramp(.58 - 7 * ((q - .865) * (ca * .6 + sa * .75)) * 1.0 + 5 * k * (sa * .6 - ca * .75), "gold"), st(.046, .038, r))
    lip = np.exp(-((q - .762) / .016) ** 2)
    im = mix(im, ramp(.58 - .30 * (x * .6 + y * .8) / np.maximum(q, .01), "gold"), st(.35, .6, lip))
    im = mix(im, np.array((8, 6, 12)) / 255, np.maximum(st(.965, .985, q), st(.752, .738, q)))
    al = st(.995, .98, q) * st(.725, .74, q)
    save("assets/ui/style2/frame.png", np.asarray(Image.fromarray((alpha(im, al) * 255).astype(np.uint8)).resize((256, 256), Image.LANCZOS)) / 255.)
    # 寶石：中間深、下緣透光、左上一塊高光；乘按鈕色
    z = q / .76
    t = .42 + .50 * st(.2, 1.0, y / .76 * .8 + .35) * st(1.02, .6, z) + .10 * (N.fbm(n, n, 5, 5, 3) - .5) * 2
    t *= 1 - .72 * st(.80, 1.0, z)
    gl = np.exp(-(((x + .20) / .34) ** 2 + ((y + .40) / .15) ** 2)) * .75 + np.exp(-(((x + .33) / .07) ** 2 + ((y + .36) / .05) ** 2)) * .4
    im = np.repeat(np.clip(t + gl, 0, 1.0)[..., None], 3, 2)
    save("assets/ui/style2/gem.png", np.asarray(Image.fromarray((alpha(im, st(.775, .76, q)) * 255).astype(np.uint8)).resize((256, 256), Image.LANCZOS)) / 255.)


slab()
rounds()
