"""大劍客第三步：畫本體與裝備兩張貼圖。先分大塊明暗，再加手繪筆觸、凹痕、刮痕、髒污，最後描亮凸的邊、壓黑凹的縫。

用法：GLAD_WORK=... GLAD_OUT=<assets/gladiator> python hero_3_paint.py
輸出 gladiator_base.png、gladiator_mask.png、gear/gear_base.png、gear/gear_mask.png，都是 1024。
遮罩 R＝隊伍色（貼圖上是灰階），G＝會反光的金屬。
"""
import os
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, distance_transform_edt, map_coordinates
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "elite"))
from elite_common import *
from paint_lib import st, fbm, mix, unit
import s2

HW = WORK + "/hero"
S = int(os.environ.get("PAINT_S", 4096))
hx = lambda s: [(i / 6, tuple(int(c[j:j + 2], 16) for j in (1, 3, 5))) for i, c in enumerate(s.split())]
RAMP = {k: [(i / 6, c) for i, c in enumerate(q)] for k, q in s2.RAMP.items()}
RAMP["fur"] = hx("#120a14 #2a1719 #45261f #633a26 #8a5834 #b98350 #e6bd86")
RAMP["rope"] = hx("#1a1018 #3a2826 #604636 #86684a #ac8c62 #d0b284 #f0dcb4")
RAMP["void"] = hx("#060408 #0c080e #140e16 #1c141e #261c28 #342838 #443648")
GRAY = [(0, (34, 34, 40)), (.2, (66, 66, 74)), (.45, (126, 126, 130)), (.7, (190, 190, 190)), (.88, (238, 238, 236)), (1, (255, 255, 255))]
INK = np.array([18, 10, 20]) / 255


def ramp(t, name):
    stops = RAMP[name] if isinstance(name, str) else name
    t = np.clip(t, 0, 1)
    xs = [q[0] for q in stops]
    cs = np.array([q[1] for q in stops], float) / 255
    return np.stack([np.interp(t, xs, cs[:, i]) for i in range(3)], 1)


def sheet(which, base_png, mask_png):
    T = np.load(HW + "/tris_%s.npz" % which)
    names = [str(n) for n in T["names"]]
    KEYS = [("pos", 3), ("nrm", 3), ("par", 2), ("par2", 2)] + ([("uvold", 2)] if "uvold" in T else [])
    buf = {k: np.zeros((S, S, n), np.float32) for k, n in KEYS}
    mid, grp = -np.ones((S, S), np.int16), -np.ones((S, S), np.int16)
    edg = np.full((S, S), 9.0, np.float32)
    uv = T["uv"].copy()
    uv[..., 1] = 1 - uv[..., 1]
    uv *= S
    TT = {k: T[k] for k in ("pos", "nrm", "par", "par2", "mat", "grp", "edge")}
    if "uvold" in T:
        TT["uvold"] = T["uvold"]
    for i in range(len(uv)):
        a, b, c = uv[i]
        lo = np.floor(np.minimum(np.minimum(a, b), c) - 1.5).astype(int).clip(0, S - 1)
        hi = np.ceil(np.maximum(np.maximum(a, b), c) + 1.5).astype(int).clip(0, S - 1)
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1) + .5, np.arange(lo[1], hi[1] + 1) + .5)
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        w1 = ((xs - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (ys - a[1])) / det
        w2 = ((b[0] - a[0]) * (ys - a[1]) - (xs - a[0]) * (b[1] - a[1])) / det
        w0 = 1 - w1 - w2
        k = (w0 >= -1e-3) & (w1 >= -1e-3) & (w2 >= -1e-3)
        if not k.any():
            continue
        yy, xx = (ys[k] - .5).astype(int), (xs[k] - .5).astype(int)
        W = np.stack([w0[k], w1[k], w2[k]], 1)
        for n, _ in KEYS:
            buf[n][yy, xx] = W @ TT[n][i]
        mid[yy, xx], grp[yy, xx] = TT["mat"][i], TT["grp"][i]
        p = TT["pos"][i]
        ar2 = np.linalg.norm(np.cross(p[1] - p[0], p[2] - p[0]))
        d = np.full(len(W), 9.0)
        for j in range(3):
            if TT["edge"][i][j]:
                d = np.minimum(d, W[:, j] * ar2 / (np.linalg.norm(p[(j + 1) % 3] - p[(j + 2) % 3]) + 1e-9))
        edg[yy, xx] = d
    on = mid >= 0
    print(which, "貼圖使用率 %.0f%%" % (on.mean() * 100))
    P, N = buf["pos"][on].astype(float), buf["nrm"][on].astype(float)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    s_, t_, hw, Ln = buf["par"][on][:, 0], buf["par"][on][:, 1], buf["par2"][on][:, 0], buf["par2"][on][:, 1]
    M, eg = mid[on].astype(int), edg[on]
    node = np.array(names)[grp[on]]
    ao = np.array(Image.open(HW + "/ao_%s.png" % which).convert("L").resize((S, S), Image.BICUBIC), np.float32) / 255
    ao = gaussian_filter(ao, 2.0)[on]
    wpn = np.array([n.lower().startswith("sword") for n in names])[grp[on]]
    lab, cav, cav2 = M.copy(), np.zeros(len(P)), np.zeros(len(P))
    body = node == "Body"
    if "uvold" in buf:
        SRCM = np.load(HW + "/body_src.npz")["m"].astype(np.float32)
        H = SRCM.shape[0]
        uo = buf["uvold"][on][body]
        xy = [(1 - uo[:, 1]) * H - .5, uo[:, 0] * H - .5]
        smp = lambda im, o=1: map_coordinates(im, xy, order=o, mode="nearest")
        N2 = np.stack([smp(SRCM[..., i]) for i in range(3)], 1)
        N[body] = N2 / (np.linalg.norm(N2, axis=1, keepdims=True) + 1e-9)
        cav[body], cav2[body] = smp(SRCM[..., 3]), smp(SRCM[..., 4])
        lab[body] = np.round(smp(SRCM[..., 5], 0)).astype(int)
        OLD = np.asarray(Image.open(HW + "/old/gladiator_base.png").convert("RGB"), np.float32) / 255
        oldc = np.zeros((len(P), 3))
        oldc[body] = np.stack([smp(OLD[..., i]) for i in range(3)], 1)
    del buf

    # ---------------- 共用的明暗與筆觸 ----------------
    ND = np.where(wpn, N @ unit((-.25, .45, .85)), N @ unit((0, -.46, .88)))
    stroke = fbm(P * np.array([42, 42, 15]), 3)
    stroke2 = fbm(P * np.array([16, 60, 60]) + 5, 3)
    blot = fbm(P * 11 + 3, 3)
    patch = fbm(P * 5.5 + 17, 3)
    fine = fbm(P * 95, 2)
    LT = np.clip(.5 + .5 * ND, 0, 1)
    big = np.interp(ND, [-1, -.35, .10, .45, .80, 1], [.06, .11, .27, .50, .68, .78])
    aom = np.clip(.18 + .90 * ao ** 1.3, 0, 1)
    var = .26 * (blot - .5) + .20 * (stroke - .5) + .08 * (fine - .5)
    # 刮痕：兩個方向的細長線，斷斷續續；深的一條旁邊跟一條亮的
    q1 = P @ np.array([[.6, .5, .62]]).T
    scr = np.zeros(len(P))
    scd = np.zeros(len(P))
    for sd, dr in ((9, (.72, .30, .62)), (31, (-.45, .55, .70)), (57, (.20, -.60, .77))):
        d_ = unit(dr)
        a_ = unit(np.cross(d_, (0, 1, .2)))
        b_ = np.cross(d_, a_)
        f_ = lambda off: fbm(np.stack([P @ a_ * 78 + off, P @ b_ * 78, P @ d_ * 7 + sd], 1), 2)
        scr = np.maximum(scr, st(.80, .87, f_(sd)))
        scd = np.maximum(scd, st(.80, .87, f_(sd + .35)))
    pit = st(.70, .78, fbm(P * 34 + 60, 2))  # 坑疤
    grime = st(.50, .74, patch) * st(1.0, .35, ao)  # 髒污積在凹處
    e = np.minimum(np.minimum(hw - np.abs(s_), t_), Ln - t_)

    def edges(c, w, col, amt=.8):
        k = st(w * 1.25, w * .5, eg + .008 * (stroke2 - .5)) * (.35 + .65 * st(.36, .56, fbm(P * 26 + 40, 2)))
        k2 = st(w * 3.4, w * 1.4, eg) * .34
        c = mix(c, INK, k2 * (1 - k))
        return mix(c, np.array(col) / 255, k * amt)

    def line(c, d, w, amt=.9):
        c = mix(c, np.clip(c * 1.5 + .06, 0, 1), st(w * 1.5, w * .5, np.abs(d - w * 1.7)) * .5)
        return mix(c, INK, st(w * 1.1, w * .5, np.abs(d)) * amt)

    def shine(v, lo=.60, amt=.30):
        return v + amt * st(lo, lo + .18, big) * st(.52, .64, stroke2) * st(.42, .56, blot)

    def wear(c, name, amt=1.0):
        """刮痕、坑疤、凹處積的髒"""
        c = mix(c, INK, scd * .55 * amt)
        c = mix(c, ramp(.80 + 0 * scr, name), scr * .55 * amt * st(.12, .4, big))
        c = mix(c, c * .48, pit * .75 * amt)
        return mix(c, np.array([58, 38, 32]) / 255 * (.45 + .8 * LT[:, None]), grime * .55 * amt)

    def metal(name, extra=0., w=.009, col=(250, 252, 255), amt=1.0):
        v = big * aom + .05 + extra + var * 1.35
        v = v - .20 * np.exp(-((ND - .14) / .16) ** 2) + .11 * st(-.3, -.8, ND)
        v = shine(v) - .20 * st(.58, .74, patch)
        return edges(wear(ramp(v, name), name, amt), w, col)

    def studs(c, a, b, r, name="gold"):
        c = mix(c, INK, st(r * 1.8, r * 1.0, np.hypot(a, b - r * .4)) * .85)
        c = mix(c, ramp(np.clip(.52 - b / r * .45 - np.abs(a) / r * .12, 0, 1), name), st(r * 1.08, r * .88, np.hypot(a, b)))
        return mix(c, np.array([255, 246, 214]) / 255, st(r * .40, r * .15, np.hypot(a + r * .25, b + r * .3)) * .7)

    col, team, gloss = np.zeros((len(P), 3)), np.zeros(len(P)), np.zeros(len(P))

    def put(m, c, w=None, g=0.):
        k = (M == MATS[m]) & ~body
        col[k] = c[k]
        if w is not None:
            team[k] = np.broadcast_to(w, len(P))[k]
        gloss[k] = np.broadcast_to(g, len(P))[k]

    gold = metal("gold", -.02, .008, (255, 236, 170), .8)
    iron = metal("iron", -.02, .009, (214, 226, 240))
    bronze = metal("bronze", -.06, .009, (250, 220, 156))
    verd = st(.54, .70, fbm(P * 15 + 21, 3)) * st(.95, .5, ao)  # 銅綠，只在凹處
    bronze = mix(bronze, np.array([64, 98, 82]) / 255 * (.30 + .95 * LT[:, None]), verd * .42)

    def rimmed(c, rim, rw=.018, stud=.09, sn="gold"):
        c = mix(c, c * .34 + np.array([.02, 0, .035]), st(rw + .030, rw, e) * .85)
        c = mix(c, rim, st(rw + .0015, rw - .0015, e))
        c = mix(c, INK, st(.0045, .0015, np.abs(e - rw)) * .95)
        if stud:
            ss = (s_ + stud / 2) % stud - stud / 2
            c = np.where(((np.abs(s_) < hw - .035) & (Ln > .10))[:, None], studs(c, ss, t_ - (Ln - rw * .6 - .002), .0095, sn), c)
        return c

    # ---------------- 甲片 ----------------
    helm = np.isin(node, ["Helmet", "helmet_wall", "helmet_wing"])
    c = rimmed(iron, metal("iron", .16, .008, (236, 244, 252)), .016, .10, "bronze")
    c = line(c, np.where((e > .03) & ~wpn & ~helm, np.abs(s_) - hw * .50, 1), .0045, .8)
    wa = node == "helmet_wall"
    c = np.where(wa[:, None], iron, c)
    dome_ = wa & (Ln == .22) if False else wa & (np.abs(Ln - .22) < 1e-3)
    for a0 in (.11, .25, .37):  # 盔殼的鐵條接縫，兩邊釘釘子
        c = np.where(dome_[:, None], line(c, (s_ - a0) * np.clip(t_ * 4.2, .1, 1), .0055), c)
        c = np.where(dome_[:, None], studs(c, (s_ - a0 - .024) * np.clip(t_ * 4.2, .1, 1), (t_ - .02) % .055 - .0275, .0085, "bronze"), c)
    brim = wa & (np.abs(Ln - .09) < 1e-3)
    c = np.where(brim[:, None], studs(c, (s_ + .035) % .07 - .035, t_ - .045, .010, "bronze"), c)
    put("iron", np.where(wpn[:, None], iron, c), g=.38 * st(.25, .7, big))
    c = rimmed(bronze, gold, .015, .085)
    dm = (node == "Helmet") & (np.abs(Ln - .22) < 1e-3)
    c2 = bronze
    for a0 in (.075, .20, .33):  # 頭盔的稜線
        c2 = line(c2, (s_ - a0) * np.clip(t_ * 5, .1, 1), .005, .85)
    c2 = line(c2, t_ - .150, .005, .85)
    c2 = studs(c2, (s_ + .03) % .06 - .03, t_ - .178, .0085)
    c = np.where(dm[:, None], c2, np.where(wpn[:, None], bronze, c))
    put("bronzeE", c, g=.40 * st(.25, .7, big))
    put("goldR", mix(gold, INK, .30 * grime), g=.55)
    # 亮銅件（飛翼頭盔）：刻羽毛紋
    c = gold
    wg = node == "helmet_wing"
    dw = wg & (np.abs(Ln - .22) < 1e-3)
    ft = np.abs(((t_ * 22 + 1.0 * np.abs(((s_ * 24) % 1) - .5) * 2) % 1) - .5)
    c = np.where(dw[:, None], line(c, np.where(t_ > .05, ft - .46, 1) * .045, .0045, .7), c)
    c = np.where((wg & ~dw & (Ln > .1))[:, None], rimmed(gold, metal("gold", .14, .008, (255, 250, 214)), .013, 0), c)
    put("goldP", c, g=.6)

    # ---------------- 鐵胸甲 ----------------
    x_, z_ = np.abs(P[:, 0]), P[:, 2]
    fr = P[:, 1] < 0
    c = iron
    c = line(c, np.where(fr & (x_ < .25), z_ - 1.325 - 1.2 * (x_ - .115) ** 2, 1), .008)  # 胸肌下緣
    for z0 in (1.165, 1.24):
        c = line(c, np.where(fr & (x_ < .16), z_ - z0 + .25 * x_ ** 2, 1), .006, .85)
    c = line(c, np.where(fr & (z_ < 1.50) | ~fr, x_, 1), .006, .85)
    c = line(c, np.where(fr, 1, np.abs(x_ - .055 - .32 * np.abs(z_ - 1.36))), .006, .7)
    pl_ = np.where(fr, st(.030, .0, np.abs(np.hypot((x_ - .118) / .115, (z_ - 1.405) / .078) - .8)), 0)
    c = mix(c, np.clip(c * 1.35 + .05, 0, 1), pl_ * .4 * st(.3, .6, LT))
    rimc = np.maximum(st(1.140, 1.136, z_), 0)
    c = mix(c, bronze, rimc)
    c = line(c, z_ - 1.141, .005)
    c = np.where((z_ < 1.136)[:, None], studs(c, (s_ + .035) % .07 - .035, z_ - 1.118, .010), c)
    # 胸口斜斜一道舊砍痕
    cut = np.abs((P[:, 0] - .02) * .75 + (z_ - 1.40) * .66) + .004 * (fine - .5)
    c = mix(c, INK, st(.0075, .003, cut) * fr * st(.17, .13, np.abs((P[:, 0] - .02) * .66 - (z_ - 1.40) * .75)) * .9)
    put("steelT", c, g=.38 * st(.25, .7, big))

    # ---------------- 隊伍色：甲片與布 ----------------
    tv = .10 + .96 * big * aom + 1.25 * var - .16 * st(.56, .74, patch)
    tv = shine(tv, .55, .26)
    tg = ramp(tv, GRAY)
    tg = mix(tg, INK + .06, scd * .5)
    tg = mix(tg, tg * .45, pit * .55)
    tg = edges(tg, .008, (255, 255, 255), .6)
    small = helm
    rw = np.where(small, .012, .021)
    c = mix(tg, tg * .38, st(rw + .040, rw, e) * .85)
    d_ = e - rw - .032
    c = mix(c, INK + .05, st(.0055, .0025, np.abs(d_)) * .8 * ~small)
    c = mix(c, np.ones(3), st(.0045, .002, np.abs(d_ - .0072)) * .40 * ~small * st(.3, .6, LT))
    # 掉漆：邊邊露出底下的鐵
    chip = st(.60, .68, fbm(P * 30 + 80, 3) + .22 * st(.030, .0, e - rw) - .05) * (e > rw)
    w = st(rw - .001, rw + .001, e)
    rim = metal("bronze", .02, .008, (255, 232, 170)) if which == "hero" else gold
    c = mix(rim, c, w)
    c = mix(c, INK, st(.005, .002, np.abs(e - rw)) * .95)
    c = mix(c, ramp(.42 + .6 * var + .25 * (LT - .5), "iron"), chip * w * .9)
    scw = scr * w * st(.12, .4, big) * .7
    c = mix(c, ramp(.62 + 0 * var, "iron"), scw)
    pp = .095
    sd = (np.abs(s_) < hw - .035) & ~small & (Ln > .12)
    ss, yy = (s_ + pp / 2) % pp - pp / 2, t_ - (Ln - rw * .55)
    c = np.where(sd[:, None], studs(c, ss, yy, .0105), c)
    put("teamP", c, w * (1 - chip * .9) * (1 - scw) * ~(sd & (np.hypot(ss, yy) < .015)), g=.22 * st(.3, .7, big))
    crest = np.isin(node, ["Helmet"])
    br = fbm(np.stack([t_ * 150, s_ * 4.0, P[:, 0] * 40], 1), 2) * .6 + fbm(np.stack([t_ * 60, s_ * 3, P[:, 0] * 9], 1), 2) * .4
    v = .16 + .52 * (s_ + .5) * (.55 + .45 * LT) + 1.15 * (br - .5) + .08 * LT
    cr = mix(ramp(v, GRAY), INK, st(.40, .30, br) * .6)
    fold = np.cos(s_ / np.maximum(hw, .02) * 7.5 + .8 * np.sin(t_ * 9))
    v = .14 + .66 * big * aom + .22 * fold * (.4 + .6 * st(0, .3, t_)) + .26 * (stroke - .5) - .16 * st(.08, 0, t_) + .08
    cl = ramp(v, GRAY)
    hem = (node == "armor_light")
    hr = st(.050, .046, Ln - t_) * hem
    cl = mix(cl, cl * .4, hem * st(.080, .050, Ln - t_) * .8)
    cl = mix(cl, ramp(np.clip(v + .06, 0, 1), "gold"), hr)
    cl = mix(cl, INK, hem * st(.006, .002, np.abs(Ln - t_ - .050)) * .9)
    c = np.where(crest[:, None], cr, cl)
    put("teamC", mix(c, c * .55, grime * .4), 1 - hr)

    # ---------------- 皮革、纏帶、毛、角、羽毛、黑洞 ----------------
    crk = st(.58, .68, fbm(P * 38 + 2, 3))
    lv = shine(.04 + .80 * big * aom + var * 1.6, .6, .16)
    c = edges(ramp(lv, "leather"), .008, (222, 172, 118), .6)
    c = mix(c, INK, crk * .5)
    c = mix(c, np.array([150, 104, 70]) / 255, scr * .4)
    c = np.where((Ln > .05)[:, None], line(c, np.minimum(hw - np.abs(s_), Ln - t_) - .018, .004, .85), c)
    stitch = (np.abs(np.minimum(hw - np.abs(s_), Ln - t_) - .009) < .0022) & (((s_ + t_) * 60) % 1 > .42) & (Ln > .05)
    c = mix(c, np.array([206, 170, 116]) / 255 * (.4 + .7 * LT[:, None]), stitch * .8)
    c = np.where((((node == "pauldron_rookie") | (node == "Pauldron_L")) & (Ln > .1))[:, None], studs(c, (s_ + .045) % .09 - .045, t_ - Ln * .62, .0115), c)
    c = np.where((Ln > 1.7)[:, None], studs(c, (t_ + .05) % .13 - .065, np.abs(s_) - .040, .0095), c)
    put("leatherE", c)
    ph = ((P[:, 1] + .012 * np.arctan2(P[:, 2], P[:, 0])) / .036) % 1
    c = ramp(.10 + .50 * np.sin(ph * np.pi) * (.45 + .55 * LT) + .34 * (fine - .5) + .10 * (blot - .5) + .06, "leather")
    put("wrapE", mix(c, INK, st(.18, .04, np.minimum(ph, 1 - ph)) * .9))
    hair = fbm(np.stack([s_ * 95, t_ * 7, 0 * s_ + 3], 1), 3) * .6 + fbm(np.stack([s_ * 210, t_ * 12, 0 * s_ + 8], 1), 2) * .4
    tk = np.clip(t_ / np.maximum(Ln, .01), 0, 1)
    c = ramp(.08 + .42 * big * aom + .66 * (hair - .5) + .36 * tk ** 1.5 + .06, "fur")
    put("fur", edges(mix(c, INK, st(.36, .28, hair) * .75), .006, (222, 172, 112), .55))
    rg = np.sin(t_ * 105 + 3 * (blot - .5)) * .5 + .5
    c = ramp(.12 + .52 * big + .22 * (rg - .5) + .26 * (stroke - .5) + .08 + .10 * tk, "bone")
    c = mix(c, INK, st(.10, .02, rg) * .5 * st(.8, .5, tk))
    c = mix(c, c * .40, st(.30, .0, tk) * .8)
    put("horn", edges(c, .006, (255, 246, 214), .6))
    brb = np.sin(t_ * 70 - np.abs(s_) * 6) * .5 + .5
    xf = np.abs(s_)
    v = .30 + .44 * LT * aom + .30 * (brb - .5) + .18 * (stroke - .5) + .12 * np.sign(s_) + .12 * t_
    split = st(.70, .78, fbm(np.stack([t_ * 6, s_ * .6, 0 * s_ + np.round(P[:, 1] * 9)], 1), 2)) * st(.25, .6, xf)
    w = st(.66, .72, t_ + .06 * xf)  # 根部骨白、尖端隊伍色
    c = mix(ramp(v, "bone"), ramp(v + .05, GRAY), w)
    bd = st(.045, .02, np.abs(t_ - .69 + .06 * xf))
    c = mix(c, INK, bd * .85)
    c = mix(c, INK, st(.12, .03, xf) * .75)
    put("featherE", mix(c, INK, split * .65), w * (1 - bd))
    put("void", ramp(.3 + .3 * LT, "void"))

    # ---------------- 鐵臉 ----------------
    az, zz = s_, t_
    c = iron
    c = line(c, np.where(az > 6, az * .0024 - .125 - .30 * (zz + .10), 1), .006, .85)
    eye = np.hypot((az - 27) / 17, (zz + .035 - .0010 * (az - 27)) / .019)
    hole = st(1.12, .94, eye)
    for a0 in (7, 17, 27, 37):  # 嘴的位置一排直的透氣縫
        hole = np.maximum(hole, st(3.4, 2.2, np.abs(az - a0)) * st(-.098, -.104, zz) * st(-.196 + .0008 * a0, -.190 + .0008 * a0, zz))
    c = mix(c, np.clip(c * 1.5 + .10, 0, 1), st(1.75, 1.45, eye) * (1 - st(1.45, 1.15, eye)) * .7)
    c = mix(c, INK * .6, hole)
    c = np.where((az > 60)[:, None], studs(c, (zz + .20) % .058 - .029, (az - 74) * .0024, .0105, "bronze"), c)
    c = mix(c, bronze, st(3.0, 2.0, az) * st(-.085, -.080, zz))
    put("faceE", c, g=.38 * (1 - hole) * st(.25, .7, big))

    # ---------------- 刃：深色劍身、亮刃口、崩口 ----------------
    xf, ty = np.abs(s_), P[:, 1]

    def steel(xb, dark, lite, groove=0., seed=0):
        n1 = fbm(np.stack([P[:, 0] * 14, ty * 5 + seed, 0 * ty], 1), 3)
        n2 = fbm(np.stack([P[:, 0] * 60, ty * 9 + seed, 0 * ty + 4], 1), 3)
        v = dark + .34 * (n1 - .5) + .30 * (n2 - .5) + .07 * np.sign(s_) * st(.03, .1, xf) + .10 * st(.3, 1.4, ty) - .16 * (1 - aom)
        c = ramp(v, "iron")
        rust = st(.58, .74, fbm(np.stack([P[:, 0] * 10, ty * 10 + seed, 0 * ty + 30], 1), 3))
        c = mix(c, ramp(v + .04, "leather"), rust * .55 * st(xb, xb - .25, xf))
        v2 = lite + .50 * (fbm(np.stack([P[:, 0] * 12, ty * 30 + seed, 0 * ty + 4], 1), 3) - .5) + .12 * np.sin(ty * 9 + 1) + .06 * np.sign(s_)
        c = mix(c, ramp(v2, "iron"), st(xb - .012, xb + .012, xf))
        c = mix(c, INK, st(.055, .015, np.abs(xf - xb + .02)) * .85)
        c = mix(c, np.array([232, 242, 250]) / 255, st(.93, .99, xf) * .85 * st(.25, .5, fbm(np.stack([0 * ty, ty * 22, s_], 1), 2)))
        nick = st(.68, .76, fbm(np.stack([0 * ty + seed, ty * 32, np.sign(s_) * 2], 1), 2)) * st(.74, .95, xf)
        c = mix(c, INK, nick * .8)
        c = mix(c, INK, scd * .5)
        c = mix(c, np.array([196, 210, 226]) / 255, scr * .5)
        if groove:
            k = st(.20, .15, xf) * st(groove, groove - .06, ty) * st(.20, .25, ty)
            c = mix(c, INK, k * .82)
            c = mix(c, np.array([150, 166, 188]) / 255, st(.030, .008, np.abs(xf - .205)) * st(groove, groove - .06, ty) * st(.20, .25, ty) * .8)
        return c * (.45 + .55 * st(.10, .30, ty))[:, None], st(xb, xb + .03, xf)

    c, k = steel(.58, .24, .56, 1.12)
    put("bladeE", c, g=.12 + .38 * k)
    c, k = steel(.72, .20, .52, 0, 5)
    rv = np.where((ty > .42) & (ty < 1.2), 1, 0)
    c = np.where(rv[:, None] > 0, studs(c, (ty - .42) % .26 - .13, np.abs(P[:, 0]) - .075, .016, "bronze"), c)
    c = line(c, np.where((ty > .42), xf - .60, 1) * .2, .006, .7)
    put("bladeC", c, g=.10 + .34 * k)
    c, k = steel(.46, .30, .70, 0, 9)
    c = mix(c, ramp(.55 + .6 * var, "gold"), st(.05, .035, np.abs(xf - .22 - .10 * np.sin(ty * 24))) * st(.22, .28, ty) * st(1.02, .92, ty) * (s_ < .5))
    put("bladeS", c, g=.18 + .45 * k)

    # ---------------- 身體 ----------------
    if body.any():
        A = aom
        cavk = np.clip(cav, -2.2, 1.2)
        hand = np.exp(-((np.abs(P) * (1, 0, 1) + P * (0, 1, 0) - np.array(GRIP)) ** 2).sum(1) / .11 ** 2)
        cavk = cavk * (1 - .45 * hand)  # 指縫不要黑成一條一條
        is_ = lambda n: body & (lab == MATS[n])
        v = .02 + .78 * big * A + .115 * cavk + .06 * cav2 + .24 * (stroke - .5) + .16 * (blot - .5)
        v = shine(v, .62, .20)
        c = ramp(v, "skin")
        q = P.copy()
        q[:, 0] = np.abs(q[:, 0])
        red = np.zeros(len(P))
        for cc, r in ((ELBOW, .08), (KNEE, .08), (tuple(v_ for v_ in (np.array(WRIST) + HAND_D * .15)), .08), ((.055, -.09, 1.80), .04), ((0, -.13, 1.80), .022)):
            red += np.exp(-((q - np.array(cc)) ** 2).sum(1) / r ** 2)
        c = mix(c, c * np.array([1.08, .76, .70]), np.clip(red * .7, 0, .7))
        cool = st(.34, .08, big * A)
        c = mix(c, c * np.array([.82, .74, 1.10]), cool * .6)
        dirt = st(.52, .68, fbm(P * 9 + 41, 3) + .16 * st(.75, .15, P[:, 2]))
        c = mix(c, ramp(.12 + .42 * LT * A, "dirt"), dirt * .50)
        for x0, z0, x1, z1, fs in ((.05, 1.50, .17, 1.40, 1), (.02, 1.19, .11, 1.25, 1), (.05, 1.46, .16, 1.30, -1), (.10, 1.30, .02, 1.22, -1)):  # 舊疤
            a_, b_ = np.array([x0, z0]), np.array([x1, z1])
            pz = P[:, [0, 2]] * (1, 1)
            pz[:, 0] = np.abs(pz[:, 0])
            t01 = np.clip(((pz - a_) @ (b_ - a_)) / ((b_ - a_) @ (b_ - a_)), 0, 1)
            dd = np.linalg.norm(pz - a_ - t01[:, None] * (b_ - a_), axis=1) + (fine - .5) * .004
            kk = (P[:, 1] * fs < -.05)
            c = mix(c, c * .50, st(.0085, .004, dd) * kk * .8)
            c = mix(c, np.array([236, 168, 138]) / 255 * (.35 + .7 * LT[:, None]), st(.0042, .002, dd) * kk * .8)
        face = is_("skin") & (P[:, 2] > 1.70)
        c = mix(c, np.clip((oldc - .5) * 1.2 + .42, 0, 1), face * .55)
        SK = c
        # 綁帶：一圈一圈，髒
        ph = (P[:, 2] + .035 * np.sin(np.arctan2(P[:, 1], q[:, 0] - .18))) / .040
        ed = np.minimum(ph % 1, 1 - ph % 1)
        v = .04 + .72 * big * A + .28 * (stroke2 - .5) + .16 * (fine - .5) + .16 * ((ph % 1) - .5) + .08
        c = mix(ramp(v, "rope"), INK, st(.17, .03, ed) * .85)
        c = mix(c, ramp(.10 + .45 * LT * A, "dirt"), st(.44, .62, blot + .22 * st(.34, .10, P[:, 2])) * .7)
        SK = np.where(is_("wrap")[:, None], c, SK)
        v = .02 + .74 * big * A + .08 * cavk + 1.2 * var
        c = mix(ramp(v, "leather"), INK, crk * .4)
        SK = np.where(is_("sandal")[:, None], c, SK)
        hs = fbm(np.stack([np.arctan2(P[:, 0], P[:, 2] - 1.80) * 22, P[:, 1] * 10, P[:, 2] * 14], 1), 3)
        SK = np.where(is_("hair")[:, None], ramp(.04 + .44 * big * A + .10 * cavk + .70 * (hs - .5) + .06, "fur"), SK)
        v = .10 + .74 * big * A + .16 * cavk + .10 * cav2 + .30 * (stroke2 - .5)
        SK = np.where(is_("scarf")[:, None], ramp(v, GRAY), SK)
        # 皮帶、扣環、皮條、裡布、護腕、斜背帶、前後布
        lea = edges(ramp(shine(.02 + .80 * big * A + var * 1.6, .6, .14), "leather"), .007, (214, 164, 110), .55)
        lea = mix(lea, INK, crk * .45)
        c = line(lea, np.abs(s_) - .046, .004)
        c = studs(c, np.where(t_ > .06, (t_ + .03) % .075 - .0375, 1), s_, .0145)
        SK = np.where(is_("belt")[:, None], c, SK)
        r_ = np.abs(s_)
        x0, z0 = P[:, 0], P[:, 2] - 1.036
        c = line(gold, r_ - .055, .005)
        ray = st(.25, .55, np.cos(np.arctan2(x0, z0) * 8)) * st(.050, .045, r_) * st(.016, .021, r_)
        SK = np.where(is_("buckle")[:, None], mix(c, INK, ray * .7), SK)
        e2 = np.minimum(hw - np.abs(s_), Ln - t_)
        c = line(lea, e2 - .012, .004)
        c = mix(c, c * .45, st(.10, .0, t_) * .6)
        c = studs(c, s_, np.where((t_ > .03) & (t_ < .27), (t_ - .035) % .075 - .0375, 1), .0135)
        c = mix(c, gold, st(Ln - .056, Ln - .050, t_))
        c = mix(c, INK, st(.004, .001, np.abs(t_ - (Ln - .054))) * .9)
        SK = np.where(is_("strip")[:, None], c, SK)
        SK = np.where(is_("under")[:, None], ramp(.02 + .34 * big * A + .3 * (stroke - .5) + .08, "leather"), SK)
        flen = float(np.linalg.norm(np.array(WRIST) - np.array(ELBOW)))
        tt = t_ / flen
        c = lea
        for z1 in (.36, .55, .74):
            c = line(c, (tt - z1) * flen, .005)
        pe = np.minimum(.115 - np.abs(s_), np.minimum(tt - .20, .90 - tt) * flen)
        plate = mix(iron, metal("bronze", .04, .008, (255, 232, 170)), st(.017, .015, pe))
        plate = line(plate, pe - .019, .0035)
        plate = line(plate, np.where(pe > .024, np.abs(((tt * 3.2 + np.abs(s_) * 5) % 1) - .5) * .09, 1), .005, .7)
        plate = studs(plate, np.abs(s_) - .098, ((tt - .30) % .28 - .14) * flen, .0085)
        c = mix(c, INK, st(-.012, .0, pe) * .8)
        c = mix(c, plate, st(-.001, .001, pe))
        en = np.maximum(st(.245, .235, tt), st(.865, .875, tt))
        c = mix(c, metal("bronze", .02), en)
        c = line(c, np.minimum(np.abs(tt - .25), np.abs(tt - .86)) * flen, .003)
        SK = np.where(is_("bracer")[:, None], c, SK)
        c = line(lea, .034 - np.abs(s_) - .009, .003)
        c = studs(c, t_ % .14 - .07, s_, .0125)
        SK = np.where(is_("strap")[:, None], c, SK)
        fold = np.cos(np.abs(s_) / np.maximum(hw, .02) * 7.5 + .6 * np.sin(t_ * 9)) * (.35 + .65 * st(0, .3, t_))
        v = .20 + .40 * big * A + .20 * fold + .32 * (stroke - .5) - .16 * st(.10, 0, t_) + .06
        e3 = np.minimum(hw - np.abs(s_), Ln + .005 - t_)
        tr = st(.0165, .0150, e3)
        c = ramp(v, GRAY)
        c = mix(c, c * .45, st(.028, .016, e3) * .8)
        c = mix(c, ramp(np.clip(v + .02, 0, 1), "gold"), tr)
        c = mix(c, INK, st(.0035, .001, np.abs(e3 - .0165)) * .9)
        c = mix(c, c * .52, .7 * st(.34, .5, t_) * st(.42, .60, blot))
        SK = np.where(is_("cloth")[:, None], c, SK)
        # 由上往下慢慢變暗變冷，視線才會停在頭和肩膀
        fd = st(.80, .05, P[:, 2]) * .34 + st(.16, .06, P[:, 2]) * .16
        SK = SK * (1 - fd[:, None] * np.array([1., .95, .72]))
        col[body] = SK[body]
        team[body] = (is_("scarf") + is_("cloth") * (1 - tr))[body]
        gloss[body] = ((is_("bracer") & (pe > 0)) * .32 + is_("buckle") * .5)[body]

    # ---------------- 收尾 ----------------
    nt = team < .5
    lum = col @ np.array([.3, .59, .11])
    col[nt] = np.clip(lum[nt, None] + (col[nt] - lum[nt, None]) * 1.10, 0, 1)
    cool = st(.26, .03, lum)[:, None] * .5
    col = np.where(nt[:, None], col * (1 - cool) + (lum[:, None] * np.array([.95, .80, 1.40])) * cool, col)
    _, (iy, ix) = distance_transform_edt(~on, return_indices=True)

    def out(arr, path, mode):
        im = np.zeros((S, S, 3), np.float32)
        im[on] = arr
        Image.fromarray((np.clip(im[iy, ix], 0, 1) * 255 + .5).astype(np.uint8)).resize((1024, 1024), mode).save(path)

    out(col, base_png, Image.LANCZOS)
    out(np.stack([team, gloss * (1 - team), 0 * team], 1), mask_png, Image.BOX)


os.makedirs(OUT + "/gear", exist_ok=True)
which = sys.argv[1:] or ["hero", "gear"]
if "hero" in which:
    sheet("hero", OUT + "/gladiator_base.png", OUT + "/gladiator_mask.png")
if "gear" in which:
    sheet("gear", OUT + "/gear/gear_base.png", OUT + "/gear/gear_mask.png")
print("HERO PAINT DONE")
