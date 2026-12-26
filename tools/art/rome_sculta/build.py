"""把 Sculta 做的零件擺進羅馬場地：對貼圖、烘光、拿掉看不到的面、換掉 glb 裡的 Pit 與 Crowd_*。
用法：python build.py <放零件 glb 的資料夾>（stone.glb、monument.glb、crowd.glb，run.sh 會先做好）
座標 Z 朝上、鏡頭在 -Y。場地 glb 裡其他節點（牆、看台、布、火）原封不動，重跑幾次結果都一樣。"""
import os
import sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "style2")]
import glb
import rome_shape as E
from rome_tilemap import TILE

WORK = sys.argv[1]
ROME = os.path.join(HERE, "../../../assets/arena/rome/arena_28_v2.glb")
V = lambda *c: np.array(c, float)
r = np.random.default_rng(28)
unit = lambda x: x / np.maximum(np.linalg.norm(x, axis=-1, keepdims=True), 1e-9)
# 光的方向與強弱跟 rome_build.py、a2_parts.py 一樣，新舊的東西才接得起來
SUN = unit(V(.50, -.46, -.73))
AMB, SUNC, BOUNCE = V(.50, .52, .68), V(1.0, .86, .58), V(.16, .11, .08)
FILL, CROWD_FILL, CAM = V(.34, .28, .20), V(.62, .52, .38), V(0, -.78, .62)
# 一格貼圖橫跨幾公尺（照格子的高）
METRES = dict(marble=.95, mslab=1.1, marblewall=.95, gold=.55, iron=.55, cloth=.9, white=1.0, bone=.5, bars=.42, log=1.0, skin=.6)


def lin(c):
    c = np.asarray(c, float)
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def rotz(deg):
    a = np.radians(deg)
    return np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])


def rotx(deg):
    a = np.radians(deg)
    return np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])


def roty(deg):
    a = np.radians(deg)
    return np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])


# ================= 貼圖座標 =================
def tile_uv(name, uv):
    """格子裡的 0～1 換成整張圖集的座標，四邊各縮 3 像素，遠看才不會吃到隔壁格"""
    x, y, w, h = TILE[name]
    uv = np.clip(uv, 0, 1)
    return np.stack([(x + 3 + uv[..., 0] * (w - 6)) / 2048, (y + 3 + uv[..., 1] * (h - 6)) / 2048], -1)


DIRS = unit(np.array([(0, 0, 1), (0, 0, -1)] + [(np.cos(a), np.sin(a), z) for z in (0, .9) for a in np.arange(8) * np.pi / 4]))


def charts(T, name, fill=False):
    """平面投影：朝向差不多又連在一起的面算一片，一片一片放進格子，比例一致、不拉長。fill＝整片剛好鋪滿一格（石板的頂面），形狀差太多的還是照比例"""
    fn = unit(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]))
    cls = (fn @ DIRS.T).argmax(1)
    _, vid = np.unique(np.round(T.reshape(-1, 3), 4), axis=0, return_inverse=True)
    key = vid.reshape(-1) * len(DIRS) + np.repeat(cls, 3)            # 同一個頂點、同一個朝向才算相連
    uk, k = np.unique(key, return_inverse=True)
    n = len(T)
    _, lab = connected_components(coo_matrix((np.ones(3 * n), (np.repeat(np.arange(n), 3), n + k.reshape(-1))), shape=(n + len(uk),) * 2), False)
    out = np.zeros((n, 3, 2))
    _, _, w, h = TILE[name]
    m = METRES.get(name, 1.0)
    for c in np.unique(lab[:n]):
        i = lab[:n] == c
        d = DIRS[cls[i][0]]
        x = unit(np.cross(V(0, 0, 1), d)) if abs(d[2]) < .95 else V(1, 0, 0)
        y = np.cross(d, x)
        q = np.stack([T[i] @ x / (m * w / h), -(T[i] @ y) / m], -1)
        lo, size = q.min((0, 1)), np.ptp(q, axis=(0, 1))
        q = (q - lo) / max(size.max(), 1)
        if fill and .55 < (size[0] * w / h * m) / max(size[1] * m, 1e-6) / (w / h) < 1.8:
            out[i] = q * max(size.max(), 1) / size
            continue
        size = size / max(size.max(), 1)
        out[i] = q + (1 - size) * r.random(2)
    return tile_uv(name, out)


def around(T, c, tile, reps, v):
    """繞著直立的軸貼一圈。v 是每個角的上下位置（0～1）"""
    a = np.arctan2(T[..., 0] - c[0], T[..., 1] - c[1]) / (2 * np.pi)
    m = np.arctan2(*np.moveaxis(T.mean(1)[:, :2] - c[:2], -1, 0)) / (2 * np.pi)
    a = m[:, None] + (a - m[:, None] + .5) % 1 - .5                  # 同一個三角形不要跨過接縫
    a[np.hypot(T[..., 0] - c[0], T[..., 1] - c[1]) < 1e-3] = np.nan  # 正中心沒有角度，用另外兩個角的平均
    a = np.where(np.isnan(a), np.nanmean(a, 1, keepdims=True), a)
    u = (a + .5) * reps
    return tile_uv(tile, np.stack([u - np.floor(u.mean(1, keepdims=True) + 1e-6), v], -1))


# ================= 零件 =================
class Mesh:
    """一堆三角形：T 位置、N 法線、U 貼圖、K 乘色（線性）、M 材質名"""
    def __init__(s, T, N, U, K, M):
        s.T, s.N, s.U, s.K, s.M = T, N, U, K, M

    def put(s, p=(0, 0, 0), yaw=0.0, z=1.0, tilt=0.0, roll=0.0, tint=1.0):
        R = rotz(yaw) @ rotx(tilt) @ roty(roll)
        return Mesh(s.T * z @ R.T + np.asarray(p, float), s.N @ R.T, s.U, s.K * tint, s.M)

    def __len__(s):
        return len(s.T)


def join(ms):
    return Mesh(*(np.concatenate([getattr(m, k) for m in ms]) for k in "TNUKM"))


def load(name):
    """一個檔案裡的零件。部位名「東西__部位」的合成一個"""
    j, acc = glb.read(os.path.join(WORK, name + ".glb"))
    got = {}
    for nd in j["nodes"]:
        if "mesh" not in nd:
            continue
        for p in j["meshes"][nd["mesh"]]["primitives"]:
            I = acc(p["indices"]).reshape(-1)
            T, N = (glb.to_z(acc(p["attributes"][k]))[I].reshape(-1, 3, 3) for k in ("POSITION", "NORMAL"))
            m = j["materials"][p["material"]]
            tile, _, how = m["name"].partition(":")
            keep = np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1) > 1e-7
            T, N = T[keep], N[keep]
            if tile == "head":
                c = T.reshape(-1, 3)[T[..., 2].argmax()] - V(0, 0, .21)
                U = around(T, c, "head0", 1, np.interp(T[..., 2] - c[2], (-.17, -.10, .02, .11, .2), (1, .84, .48, .22, 0)))
            elif tile == "column":
                U = around(T, V(0, 0, 0), "column", 2, 1 - (T[..., 2] - T[..., 2].min()) / 1.5)
            elif how == "fit":                                       # 整格貼在朝前的那面
                flat = np.abs(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])[:, 1]) > .5 * np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1)
                q = T[flat]
                lo, hi = q.min((0, 1)), q.max((0, 1))
                U = charts(T, "marble")
                U[flat] = tile_uv(tile, np.stack([(q[..., 0] - lo[0]) / (hi - lo)[0], 1 - (q[..., 2] - lo[2]) / (hi - lo)[2]], -1))
            else:
                U = charts(T, tile, True) if how == "fill" else charts(T, {"cloth2": "cloth", "flag": "cloth", "wood": "log"}.get(tile, tile))
            K = np.repeat(np.array(m["pbrMetallicRoughness"].get("baseColorFactor", (1, 1, 1, 1))[:3])[None], len(T), 0)
            what, _, part = nd["name"].partition("__")
            if part == "robe":                                       # 衣褶：橫切面凹進去的那幾條畫暗
                k = np.arctan2(T[..., 1], T[..., 0]) / (2 * np.pi) * (6 if what.endswith("_far") else 8)
                K = K[:, None] * np.where((np.round(k).astype(int) % 2 == 1) & (np.hypot(T[..., 0], T[..., 1]) > .1), .50, 1.0)[..., None]
            elif part == "lap":                                      # 兩腿中間垂下去的布
                K = K[:, None] * np.where(np.abs(T[..., 0]) < .05, .50, 1.0)[..., None]
            else:
                K = np.repeat(K[:, None], 3, 1)
            got.setdefault(nd["name"].split("__")[0], []).append(Mesh(T, N, U, K, np.repeat("robe" if part == "robe" else tile, len(T))))
    return {k: join(v) for k, v in got.items()}


# ================= 光 =================
def hits(O, D, T, far, chunk=400000):
    """每條線有沒有打到東西，回傳最近的距離（沒打到是無限大）"""
    A, e1, e2 = (x.astype(np.float32) for x in (T[:, 0], T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]))
    out = np.full(len(O), np.inf, np.float32)
    step = max(chunk // max(len(T), 1), 1)
    for s in range(0, len(O), step):
        o, d = O[s:s + step, None].astype(np.float32), D[s:s + step, None].astype(np.float32)
        h = np.cross(d, e2[None])
        a = (e1[None] * h).sum(-1)
        with np.errstate(all="ignore"):
            f = 1 / a
            q0 = o - A[None]
            u = f * (q0 * h).sum(-1)
            q = np.cross(q0, e1[None])
            v = f * (d * q).sum(-1)
            t = f * (e2[None] * q).sum(-1)
            ok = (np.abs(a) > 1e-9) & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > .004) & (t < far)
        out[s:s + step] = np.where(ok, t, np.inf).min(1)
    return out


_g = np.random.default_rng(3).normal(size=(40, 3))
HEMI = unit(_g)


def bake(m, block, floor=True, crowd=False, lift=None):
    """每個角的光：天光被遮多少＋太陽＋靠鏡頭那側的補光。block＝會擋光的三角形"""
    P, N = m.T.reshape(-1, 3), unit(m.N.reshape(-1, 3))
    cen = np.repeat(m.T.mean(1), 3, 0)
    O = P + (cen - P) * .08 + N * .02
    key, first, inv = np.unique(np.round(np.c_[O, N], 2), axis=0, return_index=True, return_inverse=True)
    o, n = O[first], N[first]
    k = len(HEMI)
    D = np.repeat(HEMI[None], len(o), 0)
    D = unit(D + n[:, None] * 1.02).reshape(-1, 3)                   # 偏向法線的半球
    h = hits(np.repeat(o, k, 0), D, block, 1.6)
    sky = np.where(np.isinf(h), 1.0, .12 + .5 * np.minimum(h / 1.6, 1))
    if floor:
        sky = np.where(np.repeat(o[:, 2], k) + D[:, 2] * 1.6 < 0, .34, sky)
    sky = sky.reshape(-1, k).mean(1) ** 1.35
    nd = n @ -SUN
    vis = np.zeros(len(o))
    s = nd > 0
    if s.any():
        for j in (-1, 1):
            vis[s] += np.isinf(hits(o[s], np.repeat(unit(-SUN + V(.03 * j, .02 * j, 0))[None], s.sum(), 0), block, 30)) * .5
    if lift is not None:
        vis = vis * lift
    L = AMB * (sky * (.80 + .20 * n[:, 2]))[:, None] + SUNC * (vis * np.where(nd > 0, .22 + .78 * nd, 0))[:, None] + BOUNCE * (np.maximum(-n[:, 2] * .7 + .35, 0) * .6)[:, None]
    L = L + (CROWD_FILL if crowd else FILL) * (np.maximum(n @ CAM, 0) * (.35 + .65 * sky))[:, None]
    if crowd:
        L = L * 1.30 + .07
    return L[inv.reshape(-1)].reshape(-1, 3, 3)


# ================= 看不到的面拿掉 =================
# 鏡頭不會轉方向，永遠從 -Y 往場內看（俯角 42 度、直 35 度橫 68 度的視角）。東西出現在畫面裡時，鏡頭只可能在它的這些方向。
def seen(m):
    """每個三角形取七個點，往每個鏡頭方向射線，被自己擋住或背對的就不用留"""
    x = m.T[..., 0].mean()
    yaws = [a for a in (-40, -20, 0, 20, 40) if not (x < -12.5 and a < 0) and not (x > 12.5 and a > 0)]      # 鏡頭離場中央不會超過 11 公尺，兩側的東西只看得到朝中間那面
    c, n = m.T.mean(1, keepdims=True), unit(np.cross(m.T[:, 1] - m.T[:, 0], m.T[:, 2] - m.T[:, 0]))
    pts = np.concatenate([c, m.T * .94 + c * .06, (m.T + np.roll(m.T, 1, 1)) / 2 * .94 + c * .06], 1) + n[:, None] * .004
    k = np.zeros(len(m), bool)
    for a in np.radians(yaws):
        for e in np.radians((20, 42, 62)):
            d = V(np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e))
            i = np.flatnonzero(~k & (n @ d > .01))
            if len(i):
                o = pts[i].reshape(-1, 3)
                k[i] |= np.isinf(hits(o, np.repeat(d[None], len(o), 0), m.T, 30)).reshape(-1, 7).any(1)
    return Mesh(*(getattr(m, q)[k] for q in "TNUKM"))


# ================= 場內 =================
S, Mo = load("stone"), load("monument")
P1, P2, P3, P4, P5, P6 = V(-6.7, 4.7, 0), V(6.7, 4.7, 0), V(-10.2, -.4, 0), V(10.2, -.4, 0), V(-6.9, -5.4, 0), V(6.9, -5.4, 0)
groups = []


def rocks(p, n, spread, size):
    out = []
    for i in range(n):
        a, q, z = r.uniform(0, 6.28), spread * np.sqrt(r.random()), size * r.uniform(.6, 1.25)
        out.append(S["rock_" + "ab"[i % 2]].put(p + V(np.cos(a) * q, np.sin(a) * q, 0), r.uniform(0, 360), z, tint=r.uniform(.84, 1)))
    return out


def paving(p, yaw, xs, ys, w, d):
    """臺基：幾塊石板拼的，高低深淺差一點。xs、ys 是每塊的中心"""
    out = []
    for i, (x, y) in enumerate((x, y) for y in ys for x in xs):
        m = S["slab_" + "ab"[(i * 2 + i // 3) % 2]]
        m = Mesh(m.T * V(w - .03, d - .03, r.uniform(.82, 1.0)), m.N, m.U, m.K * r.uniform(.86, 1), m.M)
        out.append(m.put(p + rotz(yaw) @ V(x, y, 0), yaw))
    return out


def column(kind, p, yaw, rad=.42):
    return [S["foot"].put(p, yaw, rad / .42), S[kind].put(p, yaw, rad / .42)]


def drum(p, rad, L, yaw):
    """躺在地上的柱鼓"""
    return S["drum"].put(np.asarray(p, float) + V(0, 0, rad * .90), yaw + 90, rad / .42 * .98, tilt=90)


q = lambda p, yaw, x, y, z: p + rotz(yaw) @ V(x, y, z)
# 左上：塌掉的門。兩根矮柱頭還站著，刻字的門楣一頭掛在左邊柱子上、一頭滑下來
groups.append(paving(P1, 6, (-1.67, -.56, .56, 1.67), (-.38, .38), 1.11, .76)
              + column("stump_c", q(P1, 6, -1.45, .12, .16), 14, .42) + column("stump_c", q(P1, 6, 1.42, .12, .16), 200, .36)
              + [S["lintel"].put(q(P1, 6, -.22, .02, .66), 4, .94, roll=9), S["lintel_end"].put(q(P1, 6, 1.02, -.36, .14), -22, .80, tilt=6),
                 S["capital"].put(q(P1, 6, .28, -.42, .36), 30, .46, tilt=-62)] + rocks(P1 + V(1.75, -.72, 0), 4, .42, .34))
# 右上：斷柱，旁邊倒著兩截柱鼓、一個掉下來的柱頭
groups.append(paving(P2, -8, (-.5, .5), (-.5, .5), 1.0, 1.0) + column("stump_a", P2 + V(0, .05, .14), -8, .46)
              + [drum(P2 + V(1.75, -.55, 0), .41, 1.35, 24), drum(P2 + V(-1.55, .75, 0), .38, .85, -50).put(), S["capital"].put(P2 + V(-.62, -.86, .30), 24, .62, tilt=-38)]
              + rocks(P2 + V(.75, -1.05, 0), 4, .45, .34))
# 左右：大頭盔、雄鷹
groups.append([Mo["plinth"].put(P3, 5), Mo["helmet"].put(P3 + V(0, .04, .62), 14, .84, tilt=-20)] + rocks(P3 + V(.95, -.95, 0), 2, .25, .26))
groups.append([Mo["plinth"].put(P4, -5), Mo["perch"].put(P4 + V(0, 0, .67), 0, .92), Mo["eagle"].put(P4 + V(0, 0, 1.08), -14, .92)] + rocks(P4 + V(-.95, -.95, 0), 2, .25, .26))
# 下面兩根矮柱
groups.append(column("stump_a", P5, 12) + [drum(P5 + V(-1.3, .35, 0), .38, 1.1, 66)] + rocks(P5 + V(.72, -.6, 0), 3, .36, .30))
groups.append(column("stump_a", P6, 118) + rocks(P6 + V(-.85, -.42, 0), 3, .36, .30))
# 插在沙裡的青銅盾，位置跟原本的紅盾一樣
for x, y, z, tx, ty in ((-5.2, 1.3, .52, .30, -.15), (5.2, 1.5, .46, -.15, -.35), (8.6, -3.9, .52, .1, -.35), (-13.2, -3.6, .5, .3, -.2)):
    f = unit(V(tx, ty, 1))
    a = np.degrees(np.arctan2(f[1], f[0])) + 90
    groups.append([Mo["shield"].put(V(x, y, z * np.hypot(tx, ty) * .55 - .03), a, z * 2, tilt=np.degrees(np.arccos(f[2])))])

pit, pit_full = [], []
for g in groups:
    m = join(g)
    m.T[..., 2] = np.maximum(m.T[..., 2], -.06)
    print("場內 中心 %s 範圍 %s ～ %s" % (m.T.mean((0, 1)).round(1), m.T.min((0, 1)).round(2), m.T.max((0, 1)).round(2)), end=" ")
    s = seen(m)
    s = Mesh(*(getattr(s, k)[s.T[..., 2].max(1) > 0] for k in "TNUKM"))
    L = bake(s, m.T)
    h = np.clip(s.T[..., 2] / 1.0, 0, 1)
    C = s.K * np.clip(L * (.78 + .30 * h)[..., None], 0, 1.0)      # 下面暗、上面亮
    pit.append((s, C))
    pit_full.append(m.T)
    print("面數 %d → %d" % (len(m), len(s)))

# ================= 觀眾 =================
J, acc = glb.read(ROME)
static = []                                                          # 會在觀眾身上落影子的：牆、柱廊、布
old = {}
for nd in J["nodes"]:
    if "mesh" not in nd:
        continue
    p = J["meshes"][nd["mesh"]]["primitives"][0]
    A = p["attributes"]
    off = nd.get("translation")
    old[nd["name"]] = (off, p["material"], glb.to_z(acc(A["POSITION"])), acc(A["TEXCOORD_0"]), acc(A["COLOR_0"]), acc(p["indices"]).reshape(-1, 3).astype(int))
for n, o in old.items():
    if n.startswith(("Stone", "Awning")):
        static.append(o[2][o[5]])
static = np.concatenate(static)

CR = load("crowd")
AO = {}
CLOTHS = [(1.0, .96, .86), (1.0, .96, .86), (.98, .86, .62), (.90, .46, .30), (.74, .24, .24), (.42, .60, .82), (.96, .74, .30), (.56, .66, .36), (.64, .42, .62), (.86, .80, .70)]
SASH = [(.78, .20, .20), (.96, .72, .24), (.30, .44, .72), (.94, .90, .80), (.46, .30, .52), (.36, .54, .38)]
FLAGS = [(.86, .18, .18), (1.0, .76, .22), (.26, .44, .78), (.96, .92, .82)]
# 衣服往曬舊的麻布色靠：觀眾是背景，不能比場上的人搶眼
FADE, LINEN = .55, (.74, .66, .54)
CLOTHS, SASH, FLAGS = ([tuple(a * (1 - f) + b * f for a, b in zip(c, LINEN)) for c in cs] for cs, f in ((CLOTHS, FADE), (SASH, FADE), (FLAGS, .35)))
SKIN = [(1.0, 1.0, 1.0), (.94, .88, .84), (.80, .68, .62), (1.0, .96, .94)]
HEADS = dict(hood=(2, 6), sit=(0, 1, 3, 3, 5, 7), shout=(1, 4, 5, 7), cheer=(0, 1, 2, 4, 5, 7), point=(1, 3, 5, 7), flag=(0, 4, 5, 7))
people, count = {}, {}


def person(kind, far, p, yaw, z):
    m = CR[kind + "_far" if far and kind + "_far" in CR else kind]
    q = m.put(p, yaw, z * r.uniform(.96, 1.04))
    c = r.integers(len(CLOTHS))
    s_ = r.integers(len(SASH))
    sk = V(*SKIN[r.choice(4, p=(.4, .25, .15, .2))])
    if far and kind in ("sit", "cheer", "flag"):                     # 斜披的布：袍子一側換顏色
        side = r.choice((-1, 1))
        q.M = np.where((m.M == "robe") & (m.T[..., 0].mean(1) * side > .03), "cloth2", m.M)
    tint = dict(cloth=CLOTHS[c], robe=CLOTHS[c], cloth2=SASH[s_], skin=sk, head=sk * .5 + .5, flag=FLAGS[r.integers(len(FLAGS))], wood=(.9, .74, .6))
    q.K = lin(np.array([tint[t] for t in q.M]))[:, None] * m.K / m.K.max((0, 1))
    x0, y0 = TILE["head0"][:2]
    x1, y1 = TILE["head%d" % r.choice(HEADS[kind])][:2]
    q.U = np.where((q.M == "head")[:, None, None], q.U + V(x1 - x0, y1 - y0) / 2048, q.U)
    return q


def seats(d0, dep, z0, rise, n, a0, a1, step, fills, stand, skip, near=False):
    """一排一排的人。跟 rome_build.py 的 seats 同一套：間隔照實際弧長，走道與大門空出來"""
    at = lambda d, a, z=0.0: E.polar(E.R + d, a, z)
    for i in range(n):
        d, z, a = d0 + dep * i + dep - .06, z0 + rise * i, a0 + 1.0
        while a < a1 - 1.0:
            a += step[i] * r.uniform(.84, 1.16) / np.linalg.norm(at(d, a + .5) - at(d, a - .5))
            if r.random() > fills[i] or a > a1 - .8 or any(abs((a - g + 180) % 360 - 180) < w for g, w in skip):
                continue
            up = r.random() < stand[i]
            kind = r.choice(("cheer", "point", "flag"), p=(.60, .24, .16)) if up else r.choice(("sit", "shout", "hood"), p=(.42, .32, .26))
            n_ = E.polar(1, a)
            yaw = np.degrees(np.arctan2(n_[0], -n_[1])) + r.uniform(-16, 16) - (18 * np.sign(n_[0]) if not near else 0)      # 兩側的人稍微轉向鏡頭，看得到臉
            p = at(d - (.34 if up else .06) + r.uniform(-.05, .05), a, z)
            m = person(kind, near or i > 0 or abs(p[0]) < 14 or p[1] > 6, p, yaw, 1.0)
            area = 0 if (p[1] < -5) & (abs(p[0]) < 12.5) else 1 if p[0] > 12.5 else 4 if p[0] < -12.5 else 2 if p[0] > 0 else 3
            people.setdefault(("Near", "Right", "FarR", "FarL", "Left")[area], []).append((m, r.random()))
            count[kind] = count.get(kind, 0) + 1


BOX, GATES, FAR = 11.2, (140, 220), (82, 278)
aisles = [(a, 1.9) for a in (100, 120, 155, 205, 240, 260)] + [(g, 7.6) for g in GATES]
for a0, a1 in ((FAR[0], 180 - BOX), (180 + BOX, FAR[1])):
    seats(.95, .92, 1.86, .50, 4, a0, a1, (.86, .86, .88, .92), (.98, .97, .95, .92), (.35, .3, .3, .5), aisles)
for a0, a1 in ((58, 82), (278, 302)):
    seats(.75, .90, .78, .40, 3, a0, a1, (.88, .90, .92), (.95, .93, .9), (.3, .3, .4), [])
seats(.72, .88, .20, .26, 3, -58, 58, (.96, .98, 1.0), (.86, .86, .82), (.10, .10, .2), [(a, 2.0) for a in (-36, -12, 12, 36)], True)

crowd, full = {}, {}
for area, ms in people.items():
    out = []
    c = np.array([m.T.mean((0, 1)) for m, _ in ms])
    tops = np.array([m.T.reshape(-1, 3)[m.T[..., 2].argmax()] for m, _ in ms])
    # 頭與腰各射兩條往太陽的線：在棚子的影子裡就暗
    sun = np.mean([np.isinf(hits(x + j, np.repeat(-SUN[None], len(ms), 0), static, 30)) for x in (tops, c) for j in (V(.12, 0, .1), V(-.12, 0, .1))], 0)
    for (m, ph), lit in zip(ms, sun):
        s = seen(m)
        L = bake(s, m.T, floor=False, crowd=True, lift=lit)
        z0 = m.T[..., 2].min()
        h = np.clip((s.T[..., 2] - z0) / 1.0, 0, 1)
        C = s.K * np.clip(L * (.50 + .52 * h)[..., None], 0, 1.0)  # 擠在一起，腳邊暗
        out.append((s, C, ph))
    crowd[area] = out
    full[area] = np.concatenate([m.T for m, _ in ms])


# ================= 寫回場地 glb =================
def pack(parts):
    T = np.concatenate([s.T for s, *_ in parts]).reshape(-1, 3)
    U = np.concatenate([s.U for s, *_ in parts]).reshape(-1, 2)
    C = np.concatenate([np.concatenate([c.reshape(-1, 3), np.full((len(c) * 3, 1), a[0] if a else 0)], 1) for _, c, *a in parts])
    return T, U, C, np.arange(len(T)).reshape(-1, 3)


lit = np.load(os.path.join(HERE, "litter.npz"))
T, U, C, I = pack(pit)
new = {"Pit": (np.r_[T, lit["P"]], np.r_[U, lit["U"]], np.r_[C, lit["C"]], np.r_[I, lit["I"].astype(int) + len(T)])}
for area, parts in crowd.items():
    new["Crowd_" + area] = pack(parts)
meshes = [(n, *o) for n, o in old.items() if n != "Pit" and not n.startswith("Crowd")] + [(n, None, 0, *new[n]) for n in sorted(new)]
glb.write(ROME, meshes, J["materials"], {k: J[k] for k in ("textures", "images", "samplers")})
total = {}
for m in meshes:
    total[m[0].split("_")[0]] = total.get(m[0].split("_")[0], 0) + len(m[6])
print("觀眾", sum(count.values()), {str(k): v for k, v in count.items()})
print("面數", sum(total.values()), total)

# 給 rome_ground.py 投影子用（Z 朝上，連看不到的面都算）
z = {}
for n, off, _, P, U, C, I in meshes:
    if n == "Ground":
        continue
    if n == "Pit":
        P = np.concatenate([np.concatenate(pit_full).reshape(-1, 3), lit["P"]])
        k = len(P) - len(lit["P"])
        I = np.r_[np.arange(k).reshape(-1, 3), lit["I"].astype(int) + k]
    elif n.startswith("Crowd"):
        P = full[n[6:]].reshape(-1, 3)
        I = np.arange(len(P)).reshape(-1, 3)
    O = np.zeros(3) if off is None else glb.to_z(np.array([off]))[0]
    z.update({n + "|P": P + (O if n.startswith("Fire") else 0), n + "|I": I, n + "|O": O, n + "|U": np.zeros((len(P), 2)), n + "|C": np.ones((len(P), 4))})
np.savez(os.path.join(WORK, "arena_rome.npz"), **z)
