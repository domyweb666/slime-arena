"""Tripo 加好骨架的身體 → 素體_X.glb（修骨頭權重）＋骨架.json（骨頭位置，裝備要用）。python bodies.py [--raw]：--raw 不修，拿來比。"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb import *
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); out = {}
ss = lambda a, b, x: (lambda t: t*t*(3-2*t))(np.clip((x-a)/(b-a), 0, 1))
# 腋下（左右, 高）、肩膀頂（左右, 高）：這條線外面是手臂。腋下以下，離中線超過「縫」的才是手臂（腋下那裡、再低 10 公分以下、低於多高就一定不是手臂）。
CUT = {"大塊頭": dict(腋下=(.265, .515), 肩頂=(.175, .73), 縫=(.280, .318, .24)), "瘋牛": dict(腋下=(.195, .53), 肩頂=(.185, .77), 縫=(.205, .225, .25))}

class Fix:
    """權重修理。W 是每個點對每根骨頭的份量，一次改一群骨頭。"""
    def __init__(s, b):
        s.b, s.k = b, b.weld(); e = s.k[b.I]; s.e = np.unique(np.sort(np.r_[e[:, :2], e[:, 1:], e[:, [2, 0]]], 1), axis=0); s.n = s.k.max()+1; s.head = [b.id[n] for n in ("Head", "HeadTop_End", "Neck")]
        px = np.clip((b.UV*[b.tex.shape[1], b.tex.shape[0]]).astype(int), 0, b.tex.shape[0]-1); s.rgb = b.tex[px[:, 1], px[:, 0]]/255.
    def ids(s, *keys): return [i for i, n in enumerate(s.b.names) if any(k in n for k in keys)]
    def move(s, frm, to, keep):
        """frm 這群骨頭的份量只留 keep 成，其餘給 to（{骨頭: 份量}）。"""
        take = s.b.W[:, frm]*(1-np.broadcast_to(keep, len(s.b.P)))[:, None]; s.b.W[:, frm] -= take
        for n, w in to.items(): s.b.W[:, s.b.id[n]] += take.sum(1)*w
    def smooth(s, on, times=2, bones=None):
        """on（0～1）的地方跟鄰居平均。接縫兩邊的點一起算，不會裂開。"""
        w = np.zeros((s.n, s.b.W.shape[1])); c = np.bincount(s.k, minlength=s.n); np.add.at(w, s.k, s.b.W); w /= c[:, None]; o = np.zeros(s.n); np.maximum.at(o, s.k, on*1.0); d = np.bincount(s.e.reshape(-1), minlength=s.n)
        for _ in range(times): a = np.zeros_like(w); np.add.at(a, s.e[:, 0], w[s.e[:, 1]]); np.add.at(a, s.e[:, 1], w[s.e[:, 0]]); w += (a/np.maximum(d, 1)[:, None]-w)*(o*.6)[:, None]
        s.b.W = w[s.k]
    def arms(s, 腋下, 肩頂, 縫):
        """手臂與身體側面切開：身體側面、裙子不准被手臂帶著走。"""
        b = s.b; x, y = abs(b.P[:, 0]), b.P[:, 1]; a, t = np.array(腋下), np.array(肩頂); d = (t-a)/np.linalg.norm(t-a); far = (x-a[0])*d[1]-(y-a[1])*d[0]; far = np.where(y > t[1], np.minimum(far, (x-t[0])*d[1]), far); w = .012+.32*np.clip(y-a[1], 0, .16)
        edge = np.interp(y, [a[1]-.10, a[1]], [縫[1], 縫[0]]); s.arm = np.where(y < a[1], (x > edge)*(y > 縫[2])*1.0, ss(-w, w*1.15, far))*(b.W[:, s.head].sum(1) < .35)
        for side, on in (("Left", b.P[:, 0] > 0), ("Right", b.P[:, 0] < 0)):
            chain = s.ids(side+"Arm", side+"ForeArm", side+"Hand"); rest = [i for i in range(len(b.names)) if i not in chain]; k = s.arm*on; A = b.W[:, chain]; R = b.W[:, rest]; sa, sr = A.sum(1), R.sum(1)
            A = np.where(sa[:, None] > 1e-3, A/np.maximum(sa, 1e-3)[:, None], np.eye(len(chain))[chain.index(b.id[side+"Arm"])]); full = np.zeros((len(rest), 2)); up = ss(.40, .62, y); base = np.zeros((len(y), len(rest))); base[:, rest.index(b.id["Spine"])] = 1-up; base[:, rest.index(b.id["Spine2"])] = up
            R = np.where(sr[:, None] > .08, R/np.maximum(sr, .08)[:, None], base); b.W[:, chain] = A*k[:, None]; b.W[:, rest] = R*(1-k)[:, None]
def big(f):
    b = f.b; x, y, z = b.P.T; brown = (f.rgb[:, 0] < .56) & (f.rgb.min(1) < .36); LEG = f.ids("UpLeg", "Leg", "Foot", "Toe"); f.arms(**CUT["大塊頭"])
    belly = ~brown & (f.arm < .5) & ((y > .30) | ((z > .10) & (y > .22))); f.move(LEG, {"Spine": .7, "Hips": .3}, 1-belly*1.0)      # 肚子不跟大腿跑
    belt = brown & (y > .20) & (f.arm < .5); f.move(LEG, {"Hips": 1}, np.where(belt, 1-ss(.27, .40, y), 1))                      # 皮帶跟骨盆，裙片下半截才跟大腿
    f.move(f.ids("Shoulder"), {"Spine1": 1}, ss(.44, .62, y)); f.smooth((f.arm < .98)*(y > .20)*(b.W[:, f.head].sum(1) < .3)*.8, 3)
def parts(b):
    """不相連的塊各自編號。"""
    import scipy.sparse as sp, scipy.sparse.csgraph as g; k = b.weld(); n = k.max()+1; e = k[b.I]; return g.connected_components(sp.coo_matrix((np.ones(len(e)*2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 2]])), shape=(n, n)), False)[1][k]
def skirt(f, on, top, low, leg):
    """裙片：上緣（top）跟骨盆，越往下越跟大腿，最下緣（low）留 leg 成。"""
    f.move(f.ids("UpLeg", "Leg"), {"Hips": 1}, np.where(on, leg*(1-ss(low, top, f.b.P[:, 1])), 1))
def monkey(f):
    b = f.b; y, z = b.P[:, 1], b.P[:, 2]; no = parts(b); tail = no == no[z.argmin()]; loose = (no != no[y.argmax()]) & ~tail & (y < .45); skirt(f, loose, .43, .31, .75)
    # 尾巴：自己三節骨頭，跟骨盆走
    import scipy.sparse as sp, scipy.sparse.csgraph as g
    root = np.where(tail)[0][z[tail].argmax()]; a = f.e; w = np.zeros((f.n, 3)); w[f.k] = b.P; far = g.dijkstra(sp.coo_matrix((np.linalg.norm(w[a[:, 0]]-w[a[:, 1]], axis=1), (a[:, 0], a[:, 1])), shape=(f.n, f.n)), False, f.k[root])[f.k]; s = np.where(tail, far/far[tail].max(), 0)
    b.W[tail] = 0; knots = (.0, .30, .58); up = "Hips"
    for i, t in enumerate(knots): m = tail & (abs(s-t) < .05); b.add_bone("Tail%d" % (i+1), up, b.P[m].mean(0)); up = "Tail%d" % (i+1)
    T1 = 1-ss(.18, .42, s); T3 = ss(.46, .70, s); base = 1-ss(0, .10, s)
    for n, v in (("Hips", base), ("Tail1", T1-base), ("Tail2", 1-T1-T3), ("Tail3", T3)): b.W[tail, b.id[n]] = np.clip(v, 0, 1)[tail]
    # 頭巾底下的頭髮往裡收，不要戳出來。數字跟 gear.sculta 的 monkey_band__cap 一樣
    c = json.load(open(D+"/角色表.json", encoding="utf8"))["瘦猴"]["零件"]["monkey_band"]; t = np.radians(c.get("低頭", 0)); R = np.array([[1, 0, 0], [0, np.cos(t), -np.sin(t)], [0, np.sin(t), np.cos(t)]]); k = np.array(c["倍率"]); mid = np.array([0, .906, -.026]); r = np.array([.112, .120, .124])
    q = ((b.P-c["放到"])@R)/k+c["原點"]; u = (q-mid)/r; l = np.linalg.norm(u, axis=1); on = ss(.925, .945, q[:, 1])*(b.W[:, f.head].sum(1) > .5); g2 = np.minimum(l, .90); q = q+((mid+u/np.maximum(l, 1e-6)[:, None]*g2[:, None]*r)-q)*on[:, None]; b.P = np.where(on[:, None] > 0, ((q-c["原點"])*k)@R.T+c["放到"], b.P)
def bull(f):
    b = f.b; x, y, z = abs(b.P[:, 0]), b.P[:, 1], b.P[:, 2]; c = f.rgb; horn = (z > .04) & (((c.min(1) > .38) & (y > .866) & (x > .05)) | ((x > .088) & (y > .876)))      # 原本的小牛角拿掉，洞被新牛角的根蓋住
    f.arms(**CUT["瘋牛"]); hair = (c[:, 0] < .50) & (y > .60) & (b.W[:, f.head].sum(1) < .9); f.move(f.ids("Shoulder", "Arm", "Hand"), {"Spine2": 1}, 1-hair*.85)                                       # 鬃毛跟胸口，不跟手臂
    skirt(f, (y < .47) & (y > .22) & (f.arm < .5) & (abs(c[:, 0]-c[:, 1]) < .33) & (c[:, 0] < .60), .43, .27, .8); f.move(f.ids("Shoulder"), {"Spine1": 1}, ss(.44, .62, y)); f.smooth((f.arm < .98)*(y > .45)*(b.W[:, f.head].sum(1) < .3)*.8, 3); b.drop(horn[b.I].all(1))
DO = {"大塊頭": big, "瘦猴": monkey, "瘋牛": bull}
MOVE = {"大塊頭": (0, 0, .030), "瘦猴": (0, 0, -.084), "瘋牛": (0, 0, 0)}      # 讓骨盆在正中間，轉身才不會甩
for who in ("大塊頭", "瘦猴", "瘋牛"):
    f = D+"/tripo/%s_原始.glb" % who
    if not os.path.exists(f): continue
    b = Body(f)
    b.shift(MOVE[who]); out[who] = {n: p.round(4).tolist() for n, p in b.at.items()}
    if "--raw" not in sys.argv and who in DO: DO[who](Fix(b))
    b.save(D+"/素體_%s.glb" % who); print(who, len(b.I), "面")
json.dump(out, open(D+"/骨架.json", "w", encoding="utf8"), ensure_ascii=False)
