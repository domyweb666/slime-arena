# 臉的畫布與捏臉工具，抄自 頭部樣張-1228/做法/heads.py，只改讀檔位置。
import json, struct, io, sys
import numpy as np, cv2
from PIL import Image
sys.stdout.reconfigure(encoding="utf8")
SRC, D = "design/裝備系統樣張-1228/素體.glb", "design/體型樣張-1228/"
Z = np.load(".autotest/bodies/base.npz"); P, N, UV, I, head, ball, flat, inv, tex, on, vi, ba, clean, eye = (Z[k] for k in "P N UV I head ball flat inv tex on vi ba clean eye".split())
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
# 鼻子中心大約 (0, -.112, .842)，嘴 z .803，下巴 z .73，眼 z .872、x ±.038
NOSE = (0, -.105, .843)
def nose(q, side=1.0, out=0.0, down=0.0, z=1.0, r=(.030, .040, .026)):
    w = bump(q, NOSE, r)[:, None]; g = q.copy(); g[:, 0] *= side; g[:, 1] -= out*np.clip((-.085-q[:, 1])/.035, 0, 1.3); g[:, 2] = NOSE[2]+(q[:, 2]-NOSE[2])*z-down*np.clip((-.085-q[:, 1])/.035, 0, 1.3)
    return q+(g-q)*np.clip(w*1.35, 0, 1)
def cheeks(q, z0, z1, amount):
    w = ss(z0-.03, z0, q[:, 2])*(1-ss(z1, z1+.04, q[:, 2]))*ss(.03, .08, abs(q[:, 0]))*(1-ss(-.02, .02, q[:, 1]))*head; q[:, 0] += np.sign(q[:, 0])*w*amount; q[:, 1] -= w*amount*.5; return q
def jaw(q, k, top=.80, low=.735, drop=0.0, fwd=0.0):
    """下巴那一段放寬 k 倍、往下拉、往前伸；只動臉，不動脖子。"""
    w = (1-ss(low, top, q[:, 2]))*ss(.086, .104, np.hypot(q[:, 0], q[:, 1]-.04))*(1-ss(.0, .06, q[:, 1]))*head; q[:, 0] *= 1+(k-1)*w; q[:, 2] -= drop*w; q[:, 1] -= fwd*w; return q
