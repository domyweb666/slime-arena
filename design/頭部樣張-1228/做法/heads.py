# base.npz（乾淨的臉）→ 每個人的素體：捏形狀、換膚色、畫眼睛嘴巴，存 素體_名字.glb。骨架、權重、身體形狀都沒動。
import json, struct, io, sys
import numpy as np, cv2
from PIL import Image
sys.stdout.reconfigure(encoding="utf8")
SRC, D = "design/裝備系統樣張-1228/素體.glb", "design/頭部樣張-1228/"
Z = np.load(".autotest/heads/base.npz"); P, N, UV, I, head, ball, flat, inv, tex, on, vi, ba, clean, eye = (Z[k] for k in "P N UV I head ball flat inv tex on vi ba clean eye".split())
S = tex.shape[0]
def ss(a, b, x): t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)
def bump(q, c, r): d = (((q-np.array(c))/np.array(r))**2).sum(1); return np.exp(-d*1.6)
def rgb(*c): return np.array(c, float)
# ---------- 身體膚色：夠橘、夠亮的地方才算皮膚，皮帶裙子不動 ----------
h = cv2.cvtColor(tex, cv2.COLOR_RGB2HSV); flesh = ss(.44, .58, h[..., 2])*ss(.26, .36, h[..., 1])*(1-ss(33, 40, h[..., 0]))*(1-ss(.80, .88, h[..., 1])); flesh = cv2.GaussianBlur(flesh.astype(np.float32), (0, 0), 1.5)
MEAN = np.array([.88, .58, .42])
def tone(c, to, sat=1.0):
    """把原本的膚色（平均 MEAN）換成 to，明暗照舊。"""
    l = c@[.35, .45, .20]; m = MEAN@[.35, .45, .20]; g = (c/MEAN); g = g.mean(-1, keepdims=True)*(1-sat)+g*sat
    return np.clip(np.array(to)*g, 0, 1)
def turn(a): a = np.radians(a); return np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
class Face:
    """一張臉的畫布：每個貼圖點有捏完以後的位置 q，照正面的 x、z 畫上去。"""
    def __init__(s, q, n, col): s.q, s.n, s.c = q, n, col.copy(); s.x, s.y, s.z = q.T; s.skin = eye == 0; s.front = s.skin & (s.y < -.02)
    def mix(s, a, color): a = np.clip(a, 0, 1)[:, None]; s.c = s.c*(1-a)+np.array(color)*a
    def mul(s, a, color): a = np.clip(a, 0, 1)[:, None]; s.c = s.c*(1-a+a*np.array(color))
    def oval(s, cx, cz, rx, rz, soft=.15, turn=0):
        a = np.radians(turn); u, w = s.x-cx, s.z-cz; u, w = u*np.cos(a)+w*np.sin(a), w*np.cos(a)-u*np.sin(a); return (1-ss(1-soft, 1+soft, np.hypot(u/rx, w/rz)))*s.front
    def line(s, pts, wide, soft=.0015):
        """pts：(x, z) 折線，wide：每一點的半寬。"""
        t = np.linspace(0, 1, 40); k = np.linspace(0, 1, len(pts)); from scipy.interpolate import PchipInterpolator as C
        p = C(k, np.array(pts, float))(t); w = np.interp(t, np.linspace(0, 1, len(wide)), wide); best = np.full(len(s.x), 9.0)
        for i in range(len(p)-1):
            d = p[i+1]-p[i]; u = np.clip(((s.x-p[i, 0])*d[0]+(s.z-p[i, 1])*d[1])/max(d@d, 1e-12), 0, 1)
            best = np.minimum(best, np.hypot(s.x-p[i, 0]-u*d[0], s.z-p[i, 1]-u*d[1])-(w[i]+(w[i+1]-w[i])*u))
        return (1-ss(-soft, soft, best))*s.front
    def inside(s, up, lo, soft=.0012):
        """上下兩條 (x, z) 曲線夾住的區域。"""
        from scipy.interpolate import PchipInterpolator as C
        up, lo = np.array(sorted(up)), np.array(sorted(lo)); x0, x1 = up[0, 0], up[-1, 0]; x = np.clip(s.x, x0, x1); a, b = C(up[:, 0], up[:, 1])(x), C(lo[:, 0], lo[:, 1])(x)
        return ss(-soft, soft, a-s.z)*ss(-soft, soft, s.z-b)*ss(-soft, soft, s.x-x0)*ss(-soft, soft, x1-s.x)*s.front
    def scalp(s, front, color, streak=0.0, ear=.100):
        """頭皮塗成頭髮的顏色（跟主角的鬍子一樣先畫底），立體的髮片蓋在上面，露縫也看不出來。"""
        a = np.degrees(np.arctan2(abs(s.x), -(s.y-.022))); edge = np.interp(a, [0, 40, 58, 72, 100, 125, 180], [front, front+.012, front-.012, .895, .880, .845, .838]); m = ss(-.004, .004, s.z-edge)*s.skin*(1-ss(ear, ear+.004, abs(s.x))*(s.z < .925))
        s.mix(m, np.array(color)); s.mul(m*streak*(.5+.5*np.sin(s.x*520)), (.62, .60, .58))
    def eyeball(s, side, cen, r, yaw, iris, gaze=(0, 0), size=.46, pupil=.24, lid=(.62, 0), low=-.86, skin=(.8, .5, .36), white=(.95, .95, .93), shine=1.0):
        """side 1＝左眼（+X）2＝右眼。gaze：往左手邊、往上看多少。lid：上眼皮蓋到多高、外側往下斜多少。"""
        m = eye == side; t = turn(yaw); d = ((s.q[m]-np.array(cen))@t)/np.array(r); d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-6); u, w = d[:, 0], d[:, 2]; out = u*(1 if side == 1 else -1)
        c = np.array(white)*(1-.34*ss(-.1, 1, w))[:, None]*(1-.10*ss(.5, 1, abs(u)))[:, None]; a = np.hypot(u-gaze[0], w-gaze[1]); f = lambda r, e=.035: (1-ss(r-e, r+e, a))[:, None]*(d[:, 1] < .15)[:, None]
        c = c*(1-f(size))+np.array(iris)*.42*f(size); k = f(size-.07); c = c*(1-k)+np.array(iris)*(1.05-.45*ss(-.25, .35, w-gaze[1]))[:, None]*k; c = c*(1-f(pupil))+np.array([.035, .025, .03])*f(pupil)
        b = 1-ss(.075, .125, np.hypot(u-gaze[0]+.16, w-gaze[1]-.17)); b = np.maximum(b, .55*(1-ss(.03, .07, np.hypot(u-gaze[0]-.15, w-gaze[1]+.16))))*shine; c = c*(1-b[:, None])+b[:, None]
        e = lid[0]-lid[1]*out; line = ss(e-.17, e-.12, w)[:, None]; c = c*(1-line)+np.array([.10, .055, .05])*line; up = ss(e-.02, e+.03, w)[:, None]; sk = np.array(skin)*(1.02-.25*ss(e, 1, w))[:, None]; c = c*(1-up)+sk*up
        rim = .45-.13*out/np.maximum(np.hypot(u, w), .3); ring = ss(-rim-.01, -rim+.05, d[:, 1])[:, None]; c = c*(1-ring)+np.array(skin)*ring
        dn = (1-ss(low-.02, low+.04, w))[:, None]; c = c*(1-dn)+np.array(skin)*.86*dn; s.c[m] = c
def build(who, shape, skin, paint, eyes, sat=1.0):
    Q = flat.copy(); Q[ball > 0] = P[ball > 0]; Q = shape(Q); info = {}
    for side in (1, 2):
        m = ball == side; o = P[m]; c0 = np.array([(o[:, 0].min()+o[:, 0].max())/2, o[:, 1].max(), (o[:, 2].min()+o[:, 2].max())/2]); r0 = np.array([.027, .027, .028]); c, r, yaw = eyes[side]; Q[m] = ((o-c0)/r0*np.array(r))@turn(yaw).T+np.array(c); info[side] = (c, r, yaw)
        d = ((Q-np.array(c))@turn(yaw))/np.array(r); e = np.hypot(d[:, 0], d[:, 2]); deep = np.sqrt(np.clip(1-np.minimum(e, 1)**2, 0, 1)); hit = (ball == 0) & (e < .97) & (d[:, 1] < -.25) & head; d[hit, 1] = np.maximum(d[hit, 1], np.minimum(-.10, -deep[hit]*.55)); Q[hit] = (d[hit]*np.array(r))@turn(yaw).T+np.array(c)
    # 法線：跟著面轉多少就轉多少，沒動的地方一點都不變
    def vn(v): F = np.cross(v[I[:, 1]]-v[I[:, 0]], v[I[:, 2]]-v[I[:, 0]]); a = np.zeros((inv.max()+1, 3)); [np.add.at(a, inv[I[:, k]], F) for k in range(3)]; a = a[inv]; return a/np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-12)
    a, b = vn(P), vn(Q); moved = np.linalg.norm(a-b, axis=1) > 1e-6; M = np.where(moved[:, None], b, N); M /= np.linalg.norm(M, axis=1, keepdims=True)
    out = tex*(1-flesh[..., None])+tone(tex, skin, sat)*flesh[..., None]
    f = Face(np.einsum("ij,ijk->ik", ba, Q[vi]), np.einsum("ij,ijk->ik", ba, M[vi]), tone(clean, skin, sat)); paint(f)
    for side in (1, 2): f.eyeball(side, *info[side], **eyes[side+2], skin=np.array(skin)*.94)
    RIMS[who] = [[*map(float, info[s][0]), *map(float, info[s][1]), float(info[s][2])] for s in (1, 2)]; json.dump(RIMS, open(D+'做法/眼眶.json', 'w', encoding='utf8'), ensure_ascii=False, indent=1); out[on] = f.c; save(who, Q, M, np.clip(out, 0, 1)); print(who, "素體做好，最遠移動 %.3f" % np.linalg.norm(Q-P, axis=1).max())
RIMS = json.load(open(D+'做法/眼眶.json', encoding='utf8')) if __import__('os').path.exists(D+'做法/眼眶.json') else {}
def save(who, Q, M, img):
    b = open(SRC, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20+n]); buf = bytearray(b[28+n:]); back = lambda v: np.c_[-v[:, 1], v[:, 2], -v[:, 0]].astype("<f4"); at = j["meshes"][0]["primitives"][0]["attributes"]
    for k, v in (("POSITION", back(Q)), ("NORMAL", back(M))): o = j["bufferViews"][j["accessors"][at[k]]["bufferView"]].get("byteOffset", 0); buf[o:o+v.nbytes] = v.tobytes()
    a = j["accessors"][at["POSITION"]]; v = back(Q); a["min"], a["max"] = v.min(0).tolist(), v.max(0).tolist(); s = io.BytesIO(); Image.fromarray((img*255).round().astype(np.uint8)).save(s, "JPEG", quality=93, subsampling=0); s = s.getvalue()
    views = j["bufferViews"]; new = b""
    for i, w in enumerate(views): d = s if i == j["images"][0]["bufferView"] else bytes(buf[w.get("byteOffset", 0):w.get("byteOffset", 0)+w["byteLength"]]); w["byteOffset"], w["byteLength"] = len(new), len(d); new += d; new += b"\0"*(-len(new) % 4)
    j["buffers"][0]["byteLength"] = len(new); t = json.dumps(j).encode(); t += b" "*(-len(t) % 4); open(D+"素體_%s.glb" % who, "wb").write(struct.pack("<III", 0x46546C67, 2, 28+len(t)+len(new))+struct.pack("<II", len(t), 0x4E4F534A)+t+struct.pack("<II", len(new), 0x004E4942)+new)

# 鼻子中心大約 (0, -.112, .842)，嘴 z .803，下巴 z .73，眼 z .872、x ±.038
NOSE = (0, -.105, .843)
def nose(q, side=1.0, out=0.0, down=0.0, z=1.0, r=(.030, .040, .026)):
    w = bump(q, NOSE, r)[:, None]; g = q.copy(); g[:, 0] *= side; g[:, 1] -= out*np.clip((-.085-q[:, 1])/.035, 0, 1.3); g[:, 2] = NOSE[2]+(q[:, 2]-NOSE[2])*z-down*np.clip((-.085-q[:, 1])/.035, 0, 1.3)
    return q+(g-q)*np.clip(w*1.35, 0, 1)
only = sys.argv[1:]
def made(who): return not only or who in only

def side(e): return 1 if e > 0 else -1
def cheeks(q, z0, z1, amount):
    w = ss(z0-.03, z0, q[:, 2])*(1-ss(z1, z1+.04, q[:, 2]))*ss(.03, .08, abs(q[:, 0]))*(1-ss(-.02, .02, q[:, 1]))*head; q[:, 0] += np.sign(q[:, 0])*w*amount; q[:, 1] -= w*amount*.5; return q
def jaw(q, k, top=.80, low=.735, drop=0.0, fwd=0.0):
    """下巴那一段放寬 k 倍、往下拉、往前伸；只動臉，不動脖子。"""
    w = (1-ss(low, top, q[:, 2]))*ss(.086, .104, np.hypot(q[:, 0], q[:, 1]-.04))*(1-ss(.0, .06, q[:, 1]))*head; q[:, 0] *= 1+(k-1)*w; q[:, 2] -= drop*w; q[:, 1] -= fwd*w; return q

# ================ 新兵：圓臉、大眼、小鼻子、緊張 ================
if made("新兵"):
    def shape(q):
        q = nose(q, .62, -.018, 0, .70); q = jaw(q, .80, .840, .755, -.010); return cheeks(q, .81, .84, .012)
    SK = rgb(.89, .585, .43)
    def paint(f):
        for s in (1, -1): f.mix(f.oval(s*.066, .820, .026, .018, .9)*.55, (.95, .38, .30))
        for s in (1, -1):
            for x, z in ((.056, .826), (.068, .829), (.061, .817)): f.mix(f.oval(s*x, z, .0026, .0024, .3)*.6, (.66, .32, .19))
        f.mix(f.oval(0, .842, .016, .012, .8)*.35, (.98, .44, .34))
        f.scalp(.962, (.70, .40, .12), .5)
        # 咬緊的波浪嘴
        f.mix(f.line([(-.030, .786), (-.018, .796), (-.006, .788), (.006, .796), (.018, .788), (.030, .796)], [.0016, .0034, .0034, .0034, .0034, .0016]), (.36, .11, .09)); f.mul(f.oval(0, .772, .020, .005, .8), (.82, .72, .70))
    e = dict(iris=(.30, .62, .86), size=.42, pupil=.19, lid=(.95, 0), low=-1.2)
    build("新兵", shape, SK, paint, {1: ((.044, -.038, .872), (.039, .054, .042), 20), 2: ((-.044, -.038, .872), (.039, .054, .042), -20), 3: dict(e, gaze=(-.30, .02)), 4: dict(e, gaze=(.30, .02))})

# ================ 盾兵：寬方下巴、灰白鬍子、頑固 ================
if made("盾兵"):
    def shape(q):
        q = nose(q, 1.25, .004, .004, 1.15); return jaw(q, 1.26, .835, .775, .004, .010)
    SK = rgb(.80, .43, .30)
    def paint(f):
        f.mix(f.oval(0, .842, .030, .020, .8)*.55, (.80, .25, .18))
        for s in (1, -1):
            f.mix(f.line([(s*.030, .846), (s*.044, .838), (s*.058, .842)], [.0006, .0016, .0006]), (.42, .17, .11)); f.mix(f.line([(s*.036, .828), (s*.056, .812), (s*.060, .795)], [.0006, .0018, .0008])*.8, (.44, .18, .11))
            f.mix(f.line([(s*.010, .925), (s*.034, .930), (s*.060, .924)], [.0005, .0016, .0005])*.8, (.44, .18, .11))
        f.mix(f.line([(-.040, .776), (0, .783), (.040, .776)], [.0012, .0030, .0012]), (.30, .10, .08))
        # 臉頰一道舊疤
        f.mix(f.line([(.066, .862), (.074, .835), (.072, .812)], [.0006, .0022, .0006])*.9, (.96, .66, .55))
        d = f.skin & (f.y > -.03) & (f.z > .84) & (f.z < .915); f.mix(d*.0, (.7, .7, .7))
    e = dict(iris=(.42, .50, .56), size=.46, pupil=.22, lid=(.34, -.10), low=-.62)
    build("盾兵", shape, SK, paint, {1: ((.040, -.046, .869), (.028, .036, .027), 12), 2: ((-.040, -.046, .869), (.028, .036, .027), -12), 3: dict(e, gaze=(-.16, -.04)), 4: dict(e, gaze=(.16, -.04))})

# ================ 矛兵：瘦長臉、長尖鼻、很跩 ================
if made("矛兵"):
    def shape(q):
        q = nose(q, .66, .060, .034, .84); w = ss(.74, .80, q[:, 2]) if False else head*ss(.755, .80, np.maximum(q[:, 2], (q[:, 1] < -.05)*.9)); q[:, 0] *= 1-.17*w; q[:, 2] += w*.16*np.clip(q[:, 2]-.86, 0, 1)
        q = jaw(q, .66, .815, .735, .012, .012); cheek = bump(np.c_[abs(q[:, 0]), q[:, 1:]], (.07, -.055, .805), (.022, .04, .020))*head; q[:, 0] -= np.sign(q[:, 0])*cheek*.008; return q
    SK = rgb(.75, .47, .275)
    def paint(f):
        for s in (1, -1): f.mul(f.oval(s*.060, .806, .012, .028, .9, s*18)*.55, (.66, .52, .46)); f.mix(f.oval(s*.034, .905, .022, .006, .9)*.0, (0, 0, 0))
        f.scalp(.965, (.20, .11, .065), .5, .082)
        # 歪一邊的冷笑
        f.mix(f.line([(-.022, .786), (0, .786), (.020, .792), (.034, .806)], [.0010, .0028, .0030, .0010]), (.27, .08, .06)); f.mix(f.line([(.036, .814), (.041, .806), (.039, .797)], [.0004, .0014, .0004])*.8, (.36, .16, .09)); f.mul(f.oval(0, .775, .016, .004, .8), (.75, .66, .62))
        f.mix(f.inside([(-.030, .790-.028), (0, .770), (.030, .762)], [(-.030, .70), (0, .69), (.030, .70)], .004)*(1-ss(-.090, -.075, f.y)), (.13, .07, .05))
    e = dict(iris=(.45, .70, .28), size=.50, pupil=.24, lid=(.24, .10), low=-.80)
    build("矛兵", shape, SK, paint, {1: ((.038, -.050, .878), (.031, .040, .031), 14), 2: ((-.038, -.050, .878), (.031, .040, .031), -14), 3: dict(e, gaze=(.02, -.02)), 4: dict(e, gaze=(.34, -.02), lid=(.10, .10))})

# ================ 炸彈兵：大小眼、咧嘴笑、煤灰 ================
if made("炸彈兵"):
    def shape(q): q = nose(q, 1.05, .006, 0, .95); return jaw(q, .95)
    SK = rgb(.90, .56, .36)
    def paint(f):
        # 鬍子底色（跟主角一樣畫在臉上），上面再加立體的
        b = np.clip(ss(.812, .800, f.z)*0+(1-ss(.806, .814, f.z))+ss(.070, .078, abs(f.x)-(f.z-.80)*.25)*(1-ss(.825, .850, f.z)), 0, 1)*f.skin*(1-ss(-.022, -.008, f.y))*(1-ss(.71, .70, f.z)); f.mix(b, np.array([.80, .27, .06]))
        # 咧嘴：黑底、兩排牙
        U = [(-.060, .823), (-.040, .812), (0, .806), (.040, .812), (.060, .823)]; L = [(-.060, .823), (-.044, .786), (0, .768), (.044, .786), (.060, .823)]; f.mix(f.inside([(x*1.07, z+.004) for x, z in U], [(x*1.07, z-.005) for x, z in L]), (.42, .10, .05)); f.mix(f.inside(U, L), (.10, .02, .03))
        m = [(x, (a+dict(L)[x])/2) if x in dict(L) else (x, a-.018) for x, a in U]
        teeth = f.inside([(x*.95, z-.002) for x, z in U], [(x*.95, z+.004) for x, z in L], .0010); gap = np.minimum(abs((f.x/.0165+.5) % 1-.5), .5); mid = .798+f.x**2*6.5-.008*0; seam = ss(.0008, .0018, abs(f.z-(.789+8.5*f.x**2))); t = teeth*ss(.05, .10, gap)*seam; f.mix(t, (.98, .94, .80)); f.mul(teeth*(1-ss(.782, .800, f.z))*.4, (.80, .70, .60))
        hole = teeth*(f.x > .0085)*(f.x < .0245)*(f.z > .789+8.5*f.x**2); f.mix(hole, (.10, .02, .03))
        # 煤灰
        for x, z, a, c, r, o in ((.064, .832, .034, .016, 25, .85), (-.042, .866, .044, .036, -10, .80), (-.030, .930, .034, .014, 12, .7), (.050, .945, .022, .010, -25, .6), (.004, .848, .013, .008, 10, .75)):
            f.mix(f.oval(x, z, a, c, .75, r)*o, (.09, .07, .07))
        for x, z in ((.050, .826), (.084, .85), (-.050, .826), (-.074, .85), (.004, .935), (-.070, .92)): f.mix(f.oval(x, z, .0040, .0034, .3)*.7, (.13, .10, .10))
    e = dict(iris=(.96, .74, .12), low=-1.3, lid=(1.2, 0))
    build("炸彈兵", shape, SK, paint, {1: ((.046, -.034, .872), (.045, .066, .047), 22), 2: ((-.040, -.046, .868), (.026, .040, .026), -12), 3: dict(e, size=.30, pupil=.13, gaze=(-.36, .0)), 4: dict(e, size=.42, pupil=.18, gaze=(.18, .02))})
