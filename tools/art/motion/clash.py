"""檢查武器有沒有插進頭盔、羽冠、身體、地裡，手臂有沒有插進頭盔，眼睛有沒有被武器、手、盾擋住。數字＝插進去幾公分（0 = 沒有）。python clash.py 模型.glb [動作…]"""
import sys, numpy as np
import numba as nb
from rig import Rig
@nb.njit(parallel=True, fastmath=True)
def wind(X, A, B, C):
    """點在不在網格裡面（圈數，超過一半就是在裡面；盔有破口也算得出來）。"""
    out = np.zeros(len(X))
    for i in nb.prange(len(X)):
        s = 0.0
        for t in range(len(A)):
            ax, ay, az = A[t, 0] - X[i, 0], A[t, 1] - X[i, 1], A[t, 2] - X[i, 2]; bx, by, bz = B[t, 0] - X[i, 0], B[t, 1] - X[i, 1], B[t, 2] - X[i, 2]; cx, cy, cz = C[t, 0] - X[i, 0], C[t, 1] - X[i, 1], C[t, 2] - X[i, 2]
            la, lb, lc = np.sqrt(ax*ax+ay*ay+az*az), np.sqrt(bx*bx+by*by+bz*bz), np.sqrt(cx*cx+cy*cy+cz*cz)
            s += 2 * np.arctan2(ax*(by*cz-bz*cy) + ay*(bz*cx-bx*cz) + az*(bx*cy-by*cx), la*lb*lc + (ax*bx+ay*by+az*bz)*lc + (bx*cx+by*cy+bz*cz)*la + (cx*ax+cy*ay+cz*az)*lb)
        out[i] = s / 4 / np.pi
    return out
def dense(P, I):
    a, b, c = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]; u = np.array([(i, j) for i in np.linspace(0, 1, 7) for j in np.linspace(0, 1, 7) if i + j <= 1.001]); return (a[:, None] + (b - a)[:, None] * u[None, :, :1] + (c - a)[:, None] * u[None, :, 1:]).reshape(-1, 3)
class Clash:
    def __init__(s, rig):
        s.r = rig; H = rig.meshes["Helmet"]; s.hr = rig.rest["head"]; P = H["POSITION"].astype(float); I = H["I"]; s.H = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
        S = rig.meshes["Sword"]; X = np.unique(np.round(dense(S["POSITION"].astype(float), S["I"]) / .03).astype(int), axis=0) * .03; R, T = rig.rest["handslot.r"]; s.sw = (X - T) @ R; s.along = s.sw @ (rig.tip / np.linalg.norm(rig.tip))
        W = rig.meshes["Body"]; own = np.array(rig.joints)[W["JOINTS_0"][np.arange(len(W["WEIGHTS_0"])), W["WEIGHTS_0"].argmax(1)].astype(int)]; s.arm = np.isin(own, ["lowerarm.r", "hand.r", "lowerarm.l", "hand.l"]); s.I = W["I"]
    def to_head(s, pose, X): R, T = pose["head"]; return (X - T) @ R @ s.hr[0].T + s.hr[1]
    def long(s, hit): return len(np.unique(np.round(s.along[hit] / .03))) * 3
    def helm(s, pose, X): return s.long(wind(s.to_head(pose, X), *s.H) > .5)
    def frame(s, pose):
        """（劍插進盔或羽冠幾公分長, 劍身插進身體幾公分長, 手臂有幾點在盔裡, 眼睛被擋幾成）"""
        R, T = pose["handslot.r"]; X = s.sw @ R.T + T; long = lambda hit: len(np.unique(np.round(s.along[hit] / .03))) * 3
        helm = long(wind(s.to_head(pose, X), *s.H) > .5); B = s.r.skin("Body", pose); t = B[s.I]; blade = s.along > .28; hit = np.zeros(len(X), bool); hit[blade] = wind(X[blade], t[:, 0].copy(), t[:, 1].copy(), t[:, 2].copy()) > .5
        arm = int((wind(s.to_head(pose, B[s.arm]), *s.H) > .5).sum())
        eyes = s.hr[1] + np.array([[x, .17, .26] for x in (-.11, -.07, .07, .11)]); R, T = pose["head"]; E = (eyes - s.hr[1]) @ s.hr[0] @ R.T + T; v = np.array([0, np.sin(np.radians(42)), np.cos(np.radians(42))]); Z = np.r_[X, B[s.arm]] if "Shield" not in s.r.meshes else np.r_[X, B[s.arm], dense(s.r.skin("Shield", pose), s.r.meshes["Shield"]["I"])]; hid = 0
        for e in E: q = Z - e; d = q @ v; off = np.linalg.norm(q - d[:, None] * v, axis=1); hid += ((d > 0) & (off < .05)).any()
        return helm, long(hit), arm, hid / 4
if __name__ == "__main__":
    r = Rig(sys.argv[1]); c = Clash(r)
    for clip, (t, P) in r.clips().items():
        if len(sys.argv) > 2 and clip not in sys.argv[2:]: continue
        F = np.array([c.frame(p) for p in P]); W = lambda i: "%3d（格 %s）" % (F[:, i].max(), ",".join(map(str, np.where(F[:, i] > 6)[0]))[:26]); print("  %-10s 劍進盔 %s　劍進身體 %s　手進盔 %s　眼睛被擋 %d/%d 格" % (clip, W(0), W(1), W(2), (F[:, 3] >= .5).sum(), len(F)) + "（格 %s）　武器最低 %.2f 公尺" % (",".join(map(str, np.where(F[:, 3] >= .5)[0]))[:40], min((c.sw @ p["handslot.r"][0].T + p["handslot.r"][1])[:, 1].min() for p in P)))
