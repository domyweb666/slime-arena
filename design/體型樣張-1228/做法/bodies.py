# 三個體型：骨頭改比例 → 捏肚子、胸、脖子 → 捏臉畫臉、重畫身體 → 素體_名字.glb、骨架.json（裝備要照它對位置）。
# python bodies.py [名字…]
import json, os, sys
import numpy as np, numba as nb, cv2
sys.stdout.reconfigure(encoding="utf8"); sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import warp as w, face as fc
from warp import ss, rot, D, B
from face import Face, nose, jaw, cheeks, bump, rgb, tone, turn, flesh, tex, P, N, UV, I, head, ball, flat, vi, ba, on, clean
S = tex.shape[0]; ONLY = sys.argv[1:]
HEAD = w.W0[:, [B["Head"], B["HeadTop_End"]]].sum(1)
# ---------- 整個身體每個貼圖點在哪裡 ----------
@nb.njit
def raster(uv, tri, S, V, L):
    for f in range(len(tri)):
        q = uv[tri[f]]*S-.5; d = (q[1, 0]-q[0, 0])*(q[2, 1]-q[0, 1])-(q[2, 0]-q[0, 0])*(q[1, 1]-q[0, 1])
        if abs(d) < 1e-9: continue
        pad = 2.5/max(np.sqrt(abs(d)), 1)
        for y in range(int(q[:, 1].min())-3, int(q[:, 1].max())+4):
            for x in range(int(q[:, 0].min())-3, int(q[:, 0].max())+4):
                b1 = ((x-q[0, 0])*(q[2, 1]-q[0, 1])-(y-q[0, 1])*(q[2, 0]-q[0, 0]))/d; b2 = ((q[1, 0]-q[0, 0])*(y-q[0, 1])-(q[1, 1]-q[0, 1])*(x-q[0, 0]))/d; b0 = 1-b1-b2; m = min(b0, b1, b2)
                Y, X = y % S, x % S
                if m < -pad or (V[Y, X, 0] >= 0 and min(L[Y, X, 0], L[Y, X, 1], L[Y, X, 2]) >= m): continue
                V[Y, X] = tri[f]; L[Y, X, 0] = b0; L[Y, X, 1] = b1; L[Y, X, 2] = b2
BV, BL = np.full((S, S, 3), -1, np.int64), np.zeros((S, S, 3)); raster(UV, I, S, BV, BL); BON = BV[..., 0] >= 0; BI, BB = BV[BON], BL[BON]
def at(v): return np.einsum("ij,ij...->i...", BB, v[BI])
class Skin:
    """身體的畫布：p 是原本素體上的位置，q 是捏完的位置，c 是顏色，s 是「這裡是皮膚」。"""
    def __init__(s, img, Q, W): s.p, s.q, s.c, s.s, s.w = at(P), at(Q), img[BON].copy(), flesh[BON].astype(float), at(W); s.body = s.s*(at(HEAD) < .3)
    def mix(s, a, color): a = (np.clip(a, 0, 1)*s.body)[:, None]; s.c = s.c*(1-a)+np.array(color)*a
    def mul(s, a, color): a = (np.clip(a, 0, 1)*s.body)[:, None]; s.c = s.c*(1-a+a*np.array(color))
    def line(s, pts, wide, soft=.003):
        """pts：(x, y, z) 折線（捏完的位置），wide：半寬。"""
        t = np.linspace(0, 1, 24); k = np.linspace(0, 1, len(pts)); from scipy.interpolate import PchipInterpolator as C
        pts = np.array(pts, float); p = C(k, pts)(t); r = np.interp(t, np.linspace(0, 1, len(wide)), wide); best = np.full(len(s.q), 9.0)
        near = np.linalg.norm(s.q-p.mean(0), axis=1) < np.linalg.norm(p-p.mean(0), axis=1).max()+.05; g = s.q[near]; b = best[near]
        for i in range(len(p)-1): d = p[i+1]-p[i]; u = np.clip((g-p[i])@d/max(d@d, 1e-12), 0, 1); b = np.minimum(b, np.linalg.norm(g-p[i]-u[:, None]*d, axis=1)-(r[i]+(r[i+1]-r[i])*u))
        best[near] = b; return 1-ss(-soft, soft, best)
PARTS = [[i for i, n in enumerate(w.NAMES) if any(k in n for k in g)] for g in (("LeftHand", "RightHand"), ("ForeArm",), ("LeftArm", "RightArm"), ("UpLeg",), ("LeftLeg", "RightLeg"), ("Foot", "Toe"))]
def even(a, skin, k=.8):
    """原本的貼圖手掌、膝蓋偏深偏橘，每一段拉回同一個膚色，明暗細節留著。"""
    m = a.body > .9; gain = np.zeros_like(a.c); rest = np.ones(len(a.c)); base = np.median(a.c[m & (a.w[:, [B["Spine1"], B["Spine2"]]].sum(1) > .5)], 0)
    for g in PARTS: x = a.w[:, g].sum(1); mean = np.median(a.c[m & (x > .6)], 0); gain += x[:, None]*np.clip(base/mean, .7, 1.6)**k; rest -= x
    gain += np.clip(rest, 0, 1)[:, None]; a.c = np.clip(a.c*(1+(gain-1)*a.body[:, None]), 0, 1)
FRAMES = json.load(open(D+"骨架.json", encoding="utf8")) if os.path.exists(D+"骨架.json") else {}
def build(who, cfg, body, shape, skin, paint, eyes, sat=1.0, dress=None, weights=None, long=.055, zone=None):
    if ONLY and who not in ONLY: return
    # 臉先在原本的位置捏好（heads.py 的做法），再跟著頭骨一起搬。
    G = flat.copy(); G[ball > 0] = P[ball > 0]; G = np.where(head[:, None], shape(G.copy()), G); info = {}
    for side in (1, 2):
        m = ball == side; o = P[m]; c0 = np.array([(o[:, 0].min()+o[:, 0].max())/2, o[:, 1].max(), (o[:, 2].min()+o[:, 2].max())/2]); r0 = np.array([.027, .027, .028]); c, r, yaw = eyes[side]; G[m] = ((o-c0)/r0*np.array(r))@turn(yaw).T+np.array(c); info[side] = (c, r, yaw)
        d = ((G-np.array(c))@turn(yaw))/np.array(r); e = np.hypot(d[:, 0], d[:, 2]); deep = np.sqrt(np.clip(1-np.minimum(e, 1)**2, 0, 1)); hit = (ball == 0) & (e < .97) & (d[:, 1] < -.25) & head; d[hit, 1] = np.maximum(d[hit, 1], np.minimum(-.10, -deep[hit]*.55)); G[hit] = (d[hit]*np.array(r))@turn(yaw).T+np.array(c)
    pos, lin = w.frames(cfg); low = None
    m = w.Mesh(P, N, UV, I, w.W0, ball); off = np.zeros_like(P); off[:] = G-P
    def moved(m, off): return body(w.skin(m.P+off, m.W, pos, lin), m.P, m.W, pos)
    for _ in range(4):        # 拉長的地方切細
        Q = moved(m, off); ok = (m.tag == 0) & (m.W[:, [B["Head"], B["HeadTop_End"]]].sum(1) < .5) & (zone(m.P) if zone else True); count = len(m.P); before = m.P.copy(); I0 = m.I.copy()
        if not m.split(Q, ok, long): break
        off = np.r_[off, np.zeros((len(m.P)-count, 3))]
    Q = moved(m, off); Wn = weights(m.P, m.W.copy(), Q) if weights else m.W; Wn /= Wn.sum(1, keepdims=True); drop = Q[:, 2].min(); Q[:, 2] -= drop; pos[:, 2] -= drop
    M = m.turned(Q); img = tex*(1-flesh[..., None])+tone(tex, skin, sat)*flesh[..., None]
    a = Skin(img, Q[:len(P)], m.W[:len(P)]); even(a, skin); (dress(a, pos) if dress else None); img[BON] = np.clip(a.c, 0, 1)
    n0 = w.Mesh(P, N, UV, I, w.W0, ball).turned(G); f = Face(np.einsum("ij,ijk->ik", ba, G[vi]), np.einsum("ij,ijk->ik", ba, n0[vi]), tone(clean, skin, sat)); f.neck = None; paint(f)
    for side in (1, 2): f.eyeball(side, *info[side], **eyes[side+2], skin=np.array(skin)*.94)
    k = np.einsum("ij,ij->i", ba, HEAD[vi])[:, None]*0+ss(.25, .55, np.einsum("ij,ij->i", ba, HEAD[vi]))[:, None]; img[on] = img[on]*(1-k)+f.c*k
    FRAMES[who] = {"骨頭": {w.NAMES[i]: {"舊": w.JP[i].round(5).tolist(), "新": pos[i].round(5).tolist(), "變": lin[i].round(5).tolist()} for i in range(len(pos))}, "眼眶": [[*map(float, info[s][0]), *map(float, info[s][1]), float(info[s][2])] for s in (1, 2)], "膚色": list(map(float, skin))}
    json.dump(FRAMES, open(D+"骨架.json", "w", encoding="utf8"), ensure_ascii=False); w.save(D+"素體_%s.glb" % who, m, Q, M, Wn, pos, img); print(who, "點", len(Q), "面", len(m.I), "高 %.3f 寬 %.3f" % (Q[:, 2].max(), np.ptp(Q[:, 0])))
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "角色.py"), encoding="utf8").read())
