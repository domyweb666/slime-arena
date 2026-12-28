"""陀螺的裝備（照 design/七隻重畫-1228/設計圖_陀螺.png）：粉紫白頭巾、從頭頂甩出來的辮子加鐵球、條紋大裙、護腕、兩手鋸齒環。
身體是 Tripo 素體，t 是 tripo.Skin，座標是靜止姿勢的公尺。素體自己的皮裙和皮帶整個拿掉，換成大裙。"""
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from shape import *
from gear import IRON, STEEL, X, Y, Z, around, dot, sleeve, solid, yaw
PINK, DEEP, GOLD, GEM, HAIR, HAIR2 = rgb("e0309f"), rgb("9c1f78"), rgb("f2b632", .5), rgb("ff5cc8", .5), rgb("2b1a17"), rgb("49302a")
WAIST, HEM = (.24, .86), (.70, .42)
ROWS = [(.215, .90), (.27, .825), (.365, .725), (.475, .62), (.595, .515), (.70, .43)]      # 裙子的（半徑, 高）
def white(shade): return solid(rgb("ffffff") * [shade, shade, shade * 1.02, 1])
def fit(hands, wide, down, ring=False):
    """手的位置從舊身體（手長、肩高）換算到素體。ring：圓刃的握把在圓面裡轉九十度，拳頭才握得住、手腕不會折。"""
    def aim(k):
        if not ring: return tuple(k[2:])
        a = np.cross(k[3], k[2]); a = unit(a); return (tuple(a * (1 if a[1] + .5 * a[2] > 0 else -1)), k[3])
    return {c: {s: [(k[0], (k[1][0] * wide, k[1][1] - down, k[1][2] * wide)) + aim(k) for k in keys] for s, keys in plan.items()} for c, plan in hands.items()}
def pieces(t, top):
    """高度 top 以下、跟身體不相連的小塊（裙片、鉚釘、皮帶、扣子）是哪些面。"""
    K = t.key[t.I]; e = np.vstack([K[:, :2], K[:, 1:]]); n = t.key.max() + 1; lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), False)[1][K[:, 0]]; size = np.bincount(lab); high = np.full(len(size), -9.); np.maximum.at(high, lab, t.P[t.I][:, :, 1].max(1)); return (size[lab] < size.max()) & (high[lab] < top)
def swirl(rows, seg, turn_, wave, sx, sz, shift, first, shades, wide):
    P, F, C = [], [], []
    for i, (r, y) in enumerate(rows):
        for k in range(seg): a = 2 * np.pi * k / seg + i * turn_; P.append((np.sin(a) * r * sx, y + wave(2 * np.pi * k / seg, r), np.cos(a) * r * sz + shift))
    for i in range(len(rows) - 1):
        for k in range(seg): j = (k + 1) % seg; F.append((i * seg + k, i * seg + j, (i + 1) * seg + j, (i + 1) * seg + k)); C.append(first if i == 0 and first is not None else PINK if (k // wide) % 2 == 0 else white(shades[i]))
    return np.array(P), F, C

def braid_path(n):
    """從頭頂的金環往上拱、往左邊甩出去再垂下來。第一點在頭上，最後一點是鐵球。"""
    return curve([(0, 2.38, -.04), (.03, 2.52, -.06), (.20, 2.62, -.12), (.42, 2.57, -.18), (.58, 2.40, -.23), (.66, 2.18, -.26), (.68, 1.97, -.27)], n)

def spinner(t):
    t.gone |= pieces(t, 1.0); under = (t.R[:, 1] > np.where(t.R[:, 2] > .03, .45, .60)) & (t.R[:, 1] < .85) & (sum(t.W[b] for b in ("hips", "upperleg.l", "upperleg.r")) > .6); t.gone |= under[t.I].all(1)      # 大裙底下的骨盆與大腿根：抬腿時會穿出裙面
    seg = 48; P, F, C = swirl(ROWS, seg, -.13, lambda a, r: .032 * (r / .70) ** 3 * np.sin(8 * a), 1, 1, -.01, None, (.78, .80, .84, .90, .95), 3); skirt = Bag().add(P, [f[::-1] for f in F], C)
    many = len(ROWS) - 1; inner = P[seg:] - [0, .034, 0]; skirt.add(inner, [(i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k) for i in range(many - 1) for k in range(seg)], DEEP)      # 內襯：半徑跟外層一樣，骨頭權重才一樣，裙子收起來時不會穿出去
    rim = P[-seg:]; skirt.join(tube(np.r_[rim, rim[:1]], .024, GOLD, 4, cap=False))
    for k in range(3, seg, 6): skirt.join(dot(.040, GOLD).move(t=rim[k] + [0, -.045, 0]))
    sash = sleeve(t, (0, .85, -.01), Y, ["hips", "spine", "chest"], [(0, .0, DEEP), (-.005, .040, DEEP), (.025, .052, PINK), (.085, .050, DEEP), (.115, .036, DEEP), (.12, -.01, DEEP)], 20)
    front = t.on((0, .905), .035); sash.join(lathe([(.082, 0, GOLD), (.086, .025, GOLD), (.056, .040, GEM), (.048, .058, GEM), (.004, .070, GEM)], GOLD, 14).move(spin(X, 90), front))
    # 頭巾：斜條紋一圈圈繞上去，下緣壓在髮線上，眉毛全露
    P, F, C = swirl([(.330, 1.985), (.392, 2.01), (.430, 2.08), (.432, 2.18), (.375, 2.285), (.255, 2.355), (.10, 2.39), (.06, 2.395)], 30, .20, lambda a, r: .010 * np.cos(5 * a), .92, 1.0, -.03, DEEP, (0, .88, .93, .97, 1, 1, 1), 5); wrap = Bag().add(P, F, C)
    wrap.join(lathe([(.33, 1.985), (.36, 2.10), (.20, 2.30), (.004, 2.34)], DEEP, 14, sx=.92).move(t=(0, 0, -.03)))
    wrap.warp(lambda p: (p - [0, 2.0, -.03]) @ spin(X, -4).T + [0, 1.995, -.03])
    f = np.array([0, 2.10, .400]); wrap.join(lathe([(.062, 0, GOLD), (.064, .02, GOLD), (.042, .032, GEM), (.034, .046, GEM), (.004, .054, GEM)], GOLD, 12).move(spin(X, 78), f)); path = braid_path(20)
    wrap.join(lathe([(.075, -.05, GOLD), (.092, -.03, GOLD), (.082, 0, GOLD), (.092, .03, GOLD), (.07, .05, GOLD)], GOLD, 12).move(t=(0, 2.40, -.045)))
    # 辮子：三股互相繞
    m = 44; line = curve(path, m); fat = np.linspace(.058, .042, m); tail = Bag(); d = np.gradient(line, axis=0)
    for q in range(3):
        a = np.arange(m) * .78 + q * 2 * np.pi / 3; p = []
        for i in range(m): w = unit(d[i]); s = unit(np.cross(w, Z)); u = np.cross(s, w); p.append(line[i] + fat[i] * .78 * (np.cos(a[i]) * s + np.sin(a[i]) * u))
        tail.join(tube(np.array(p), fat, HAIR if q else HAIR2, 5))
    end = path[-1] + [0, -.10, 0]; tail.join(lathe([(.062, -.05, GOLD), (.078, -.03, GOLD), (.068, .02, GOLD), (.078, .05, GOLD), (.06, .07, GOLD)], GOLD, 10).move(t=path[-1] + [0, .03, 0])); tail.join(ball(.135, color=IRON, seg=12, rings=7).move(t=end))
    for e, many, o in ((.55, 5, 0), (-.05, 6, .5), (-.75, 5, .2)):
        for g in (np.arange(many) + o) * 2 * np.pi / many: v = np.array([np.cos(g) * np.cos(e), np.sin(e), np.sin(g) * np.cos(e)]); tail.join(spike(.036, .085, STEEL, 5).move(swing(Y, v), end + v * .120))
    tail.join(spike(.036, .085, STEEL, 5).move(spin(X, 180), end - [0, .12, 0]))
    out = {"Helmet": [("head", wrap), ("braid", tail)], "Skirt": [("skirt", skirt), ("hips", sash)], "Sword": [("hold", ring())], "Sword_L": [("hold_l", ring())]}
    for side in "lr":
        e, h = t.rest["lowerarm." + side][1], t.rest["wrist." + side][1]; L = np.linalg.norm(h - e); W = white(.94)
        out["Cuff_" + side.upper()] = [("lowerarm." + side, sleeve(t, e, h - e, ["lowerarm." + side, "wrist." + side], [(L * .28, .002, PINK), (L * .28, .024, PINK), (L * .46, .026, W), (L * .64, .024, PINK), (L * .82, .024, GOLD), (L * .82, .036, GOLD), (L * 1.0, .034, GOLD), (L * 1.0, .0, GOLD)], 12, least=.045))]
    return out

def ring():
    """鋸齒圓刃：握在正中間的紫色橫把，金色內圈，外圈一輪朝同一個方向彎的尖齒。圓面跟 +Y、+X 同一面。"""
    b = Bag(); n = 16; r0, r1, r2 = .225, .335, .425; P, F, C = [], [], []; steel, pt = rgb("e9eef6", .5), lambda a, r, z: (np.cos(a) * r, np.sin(a) * r, z)
    for z in (.018, -.018):
        for r in (r0, r1): P += [pt(2 * np.pi * k / n, r, z) for k in range(n)]
    for s, o in ((1, 0), (-1, n * 2)):
        for k in range(n):
            j = (k + 1) % n; F.append((o + k, o + n + k, o + n + j, o + j)[::s]); C.append(steel); g = len(P); P += [pt(2 * np.pi * (k + 1.25) / n, r2, 0), pt(2 * np.pi * (k + .55) / n, r2 - .035, .006 * s)]
            F += [(o + n + k, g + 1, o + n + j)[::s], (g + 1, g, o + n + j)[::s]]; C += [STEEL, STEEL]
    b.add(P, F, C); a = np.linspace(0, 2 * np.pi, 21); b.join(tube(np.c_[np.cos(a) * r0, np.sin(a) * r0, a * 0], .032, GOLD, 6, up=(0, 0, 1), cap=False)); b.join(tube([(0, -.225, 0), (0, -.13, 0), (0, .13, 0), (0, .225, 0)], [.024, .034, .034, .024], DEEP, 7, up=(0, 0, 1))); return b
