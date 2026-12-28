"""不開 Godot 擺姿勢：樣張 final_puppet.gd 的手臂、武器、貼地、尾巴照抄成 numpy。build.py 用它逐格烘動作，也能直接出圖看，還會量武器露出幾成、有沒有砸在前面、插進地或身體多深。
python puppet.py 出圖.png 角色 [秒,秒…] [轉幾度,俯角;…] [動作]
角色：big、monkey、bull，數字都在 cast.json。身體動作來自 moves_hero.glb（主角「很誇張」那一份），招式動作（crack_*、bull_*…）來自 assets/foes 的舊模型。
試手勢不用改檔：TRY='{"leap_slam": [[秒,…]]}' 蓋掉 cast.json 裡的。"""
import sys, os, json; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import numpy as np, cv2
from PIL import Image
from glb import Body
from rig import Rig, unit, turn, logv, expv, between, mix
from view import shot, load, raster
from scipy.spatial import cKDTree
D = HERE+"/"; SIZE = 2.04; T = np.array([[0, 0, -1.], [0, 1, 0], [1, 0, 0]]); Ti = T.T; UP = np.array([0, 1., 0]); CHEST = np.array([0, .645, .03])
MAP = {"Hips": ("hips",), "Spine": ("spine",), "Spine1": ("spine", "chest", .5), "Spine2": ("chest",), "Neck": ("chest", "head", .5), "Head": ("head",)}
for S, s in (("Left", "l"), ("Right", "r")): MAP.update({S+a: (b+"."+s,) for a, b in (("Shoulder", "shoulder"), ("Arm", "upperarm"), ("ForeArm", "lowerarm"), ("Hand", "hand"), ("UpLeg", "upperleg"), ("Leg", "lowerleg"), ("Foot", "foot"), ("ToeBase", "toes"))})
LIMBS = [(S+a, S+b, c+"."+s, d+"."+s) for S, s in (("Left", "l"), ("Right", "r")) for a, b, c, d in (("Arm", "ForeArm", "upperarm", "lowerarm"), ("ForeArm", "Hand", "lowerarm", "wrist"), ("UpLeg", "Leg", "upperleg", "lowerleg"), ("Leg", "Foot", "lowerleg", "foot"))]
HEAD = {"big_hammer": .22, "monkey_knife": .10, "bull_axe": .34}      # 武器頭從握把往上多高算起
SNORT = ("bull_ready", "bull_charge")
PLANT = {"leap_slam": (0, .1, .42, .6), "attack_3": (.2, .333, .467, .667), "crack_slam": (.05, .13, 9, 10), "crack_stuck": (-2, -1, .75, 1.), "intro_crack": (.2, .33, .55, .8)}      # 開始轉正、砸到、開始收、收完（秒）
rot = lambda axis, deg: turn(axis, deg); lerp = lambda a, b, k: a+(b-a)*k
def frame(along, up): y = unit(along); x = unit(np.cross(y, up)); return np.stack([x, y, np.cross(x, y)], 1)
class Puppet:
    def __init__(s, who):
        s.who = who; s.look = json.load(open(D+"cast.json", encoding="utf8"))[who]; s.b = Body(D+s.look["素體"]); s.open_eyes();
        s.hero = Rig(D+"moves_hero.glb"); s.clips = s.hero.clips(); s.borrow(D+"../../../assets/foes/%s.glb" % who); s.gear = load(D+"parts.glb"); b = s.b; s.par = {n: (p if p in b.id else None) for n, p in b.par.items()}
        s.rest = {n: m.copy() for n, m in b.rest.items()}; arm = b.world(next(i for i, x in enumerate(b.j["nodes"]) if x.get("name") == "Armature"))[:3, 3]; s.arm = T@arm
        for m in s.rest.values(): m[:3, 3] -= arm            # Godot 的骨頭座標不含 Armature 那一截位移（素體整隻搬過）
        for m in s.rest.values(): m[:3, :3] /= np.linalg.norm(m[:3, :3], axis=0)
        s.loc = {n: s.rest[n] if s.par[n] is None else np.linalg.inv(s.rest[s.par[n]])@s.rest[n] for n in b.names}; s.kids = {n: [k for k in b.names if s.par[k] == n] for n in b.names}
        o = lambda n: s.hero.rest[n][1]; p = lambda n: s.rest[n][:3, 3]; R, t = s.hero.rest["handslot.r"]; V = s.hero.meshes["Sword"]["POSITION"]; blade = unit(R.T@(V[np.argmax(np.linalg.norm(V-t, axis=1))]-t))
        s.fix = {a: between(T@(p(c)-p(a)), o(d)-o(e)) for a, c, e, d in LIMBS}
        for S, q in (("Left", "l"), ("Right", "r")): s.fix[S+"Hand"] = frame(o("wrist."+q)-o("lowerarm."+q), s.hero.rest["handslot."+q][0]@blade)@frame(T@(p(S+"Hand")-p(S+"ForeArm")), T@(p(S+"HandIndex1")-p(S+"HandPinky1"))).T
        s.left = np.array(s.look["左手放"]); s.weapon = {}; keys = s.look["手勢"]; s.look["手勢"] = {}; s.pose("idle", .3); s.look["手勢"] = keys
        M = np.eye(4); M[:3, :3] = Ti@s.old["handslot.r"][0]; M[:3, 3] = s.grip("Right"); s.weapon["Right"] = np.linalg.inv(s.g["RightHand"])@M
        if s.look["左手"]:
            f = np.diag([1, 1, -1.]); h = s.rest["RightHand"]@s.weapon["Right"]; q = np.eye(4); q[:3, :3] = f@h[:3, :3]@f; q[:3, 3] = f@h[:3, 3]; s.weapon["Left"] = np.linalg.inv(s.rest["LeftHand"])@q
        s.mesh = {k: s.gear[s.look["右手" if k == "Right" else "左手"]] for k in s.weapon}; s.hull = {k: np.unique(np.round(m["P"]/.03)*.03, axis=0) for k, m in s.mesh.items()}
    def open_eyes(s):
        """眉毛往上、往後挪一點，俯角下眼睛多露一些。cast.json 的「睜眼」：[眼睛離中線, 眼睛高, 眉毛往上, 往後, 下眼皮往下]。"""
        if "睜眼" not in s.look: return
        x, y, up, back, down = s.look["睜眼"]; P = s.b.P; u = P[:, 1]-y; near = np.exp(-((abs(P[:, 0])-x)/.034)**2)*(P[:, 2] > .08); top = np.clip(u/.012, 0, 1)*np.clip((.085-u)/.055, 0, 1); low = np.clip(-u/.010, 0, 1)*np.clip((.045+u)/.03, 0, 1)
        P[:, 1] += near*(top*up-low*down); P[:, 2] -= near*top*back
    def borrow(s, path):
        """舊模型自己的招式動作搬到主角的骨架上：只拿轉多少，骨盆的位移照腿長縮。"""
        r = Rig(path); k = s.hero.rest["hips"][1][1]/r.rest["hips"][1][1]; s.old_model = r; s.borrowed = []
        for name, (times, poses) in r.clips().items():
            if name in s.clips: assert abs(times[-1]-s.clips[name][0][-1]) < 1e-4, name; continue
            up = r.up; s.borrowed.append(name); s.clips[name] = (times, s.bigger([({n: p[n][0] if up[n] is None else p[up[n]][0].T@p[n][0] for n in r.bones}, p[up["hips"]][0].T@(p["hips"][1]-p[up["hips"]][1])*k) for p in poses], s.look.get("加大", {}).get(name, {})))
    def bigger(s, rows, how):
        """招式動作加大（cast.json 的「加大」）：腿繞著中間的姿勢甩開「跨步」倍、骨盆上下「起伏」倍、上半身再往前倒「前傾」度。"""
        for n in ("upperleg.l", "upperleg.r", "lowerleg.l", "lowerleg.r"):
            mid = rows[0][0][n]@expv(np.mean([logv(rows[0][0][n].T@r[n]) for r, _ in rows], 0))
            for r, _ in rows: r[n] = mix(mid, r[n], how.get("跨步", 1.))
        mean = np.mean([h for _, h in rows], 0); out = []
        for r, h in rows:
            h = mean+(h-mean)*[1, how.get("起伏", 1.), 1]; w = s.hero.world(r, {"hips": h}); lean = rot([1, 0, 0], how.get("前傾", 0.)); r["spine"] = w["hips"][0].T@lean@w["spine"][0]; out.append(s.hero.world(r, {"hips": h}))
        return out
    # ---- 骨頭 ----
    def put(s, n, m):
        """set_bone_global_pose：小孩跟著走。"""
        s.l[n] = m if s.par[n] is None else np.linalg.inv(s.g[s.par[n]])@m; s.flow(n)
    def flow(s, n):
        s.g[n] = s.l[n] if s.par[n] is None else s.g[s.par[n]]@s.l[n]
        for k in s.kids[n]: s.flow(k)
    def grip(s, S): return (s.g[S+"HandMiddle2"][:3, 3]+s.g[S+"HandMiddle4"][:3, 3]+s.g[S+"HandThumb2"][:3, 3])/3
    def spin(s, n, R): m = s.g[n].copy(); m[:3, :3] = R@m[:3, :3]; s.put(n, m)
    def upright(s):
        c = s.g["Spine2"]@np.linalg.inv(s.rest["Spine2"]); lean = T@c[:3, :3]@Ti; f = lean[:, 2]; w = 1-s.planted(); k = mix(rot(UP, np.degrees(np.arctan2(f[0], f[2]))*w), lean, .3*w); return Ti@k, (c@np.r_[Ti@CHEST, 1])[:3]
    def planted(s):
        if s.clip not in PLANT or s.clip not in s.look["手勢"]: return 0.
        a, b, c, d = PLANT[s.clip]; return np.clip((s.at-a)/(b-a), 0, 1)-np.clip((s.at-c)/(d-c), 0, 1)
    def flat(s, S):
        """橫掃時把斧面轉平（cast.json 的「翻刃」：開始轉、轉好、開始收、收完幾秒），俯角下才看得到寬的那一面。"""
        if s.clip not in s.look.get("翻刃", {}): return
        a, b, c, d = s.look["翻刃"][s.clip]; w = np.clip((s.at-a)/(b-a), 0, 1)-np.clip((s.at-c)/(d-c), 0, 1); m = (s.g[S+"Hand"]@s.weapon[S])[:3, :3]; y, z = unit(m[:, 1]), unit(m[:, 2]); want = UP+Ti@[0, 0, .5]; want = unit(want-y*(want@y))
        s.spin(S+"Hand", rot(y, ((np.degrees(np.arctan2(np.cross(z, want)@y, z@want))+90)%180-90)*w))
    def roll(s, S):
        w = s.planted()
        if w <= 0: return
        a = np.radians(s.look.get("砸地翻", 0.)); m = (s.g[S+"Hand"]@s.weapon[S])[:3, :3]; y, x = unit(m[:, 1]), unit(m[:, 0]); want = Ti@[np.sin(a)*(1 if S == "Left" else -1), -np.cos(a), 0]; want = unit(want-y*(want@y))
        d = np.degrees(np.arctan2(np.cross(x, want)@y, x@want)); d = (d+90)%180-90; s.spin(S+"Hand", rot(y, d*w))
    # ---- 動作 ----
    def old_pose(s, clip, at):
        times, poses = s.clips[clip]; x = np.clip(at*30, 0, len(poses)-1); i = int(min(x, len(poses)-2)); k = x-i; a, b = poses[i], poses[i+1]
        if k < 1e-6: return a
        up = s.hero.up; r, t = {}, {}
        for n in s.hero.bones: q = [(p[n] if up[n] is None else (p[up[n]][0].T@p[n][0], p[up[n]][0].T@(p[n][1]-p[up[n]][1]))) for p in (a, b)]; r[n] = mix(q[0][0], q[1][0], k); t[n] = lerp(q[0][1], q[1][1], k)
        return s.hero.world(r, t)
    def pose(s, clip, at):
        s.clip, s.at = clip, at; s.old = s.old_pose(clip, at); s.phase = np.sin(2*np.pi*at/s.clips[clip][0][-1]); s.l = {n: m.copy() for n, m in s.loc.items()}; s.g = {}
        for n in s.b.names:
            if s.par[n] is None: s.flow(n)
        moved = lambda n: s.old[n][0]@s.hero.rest[n][0].T; s.ratio = s.rest["LeftUpLeg"][1, 3]*SIZE/s.hero.rest["upperleg.l"][1][1]
        for n, f in MAP.items():
            q = moved(f[0]); q = mix(q, moved(f[1]), f[2]) if len(f) > 1 else q; m = s.g[n].copy(); m[:3, :3] = Ti@q@s.fix.get(n, np.eye(3))@T@s.rest[n][:3, :3]
            if n == "Hips": m[:3, 3] = s.rest[n][:3, 3]+Ti@(s.old["hips"][1]-s.hero.rest["hips"][1])*s.ratio/SIZE
            s.put(n, m)
        s.arms(); s.ground()
        for S in s.weapon: s.off_floor(S)
        s.wag(); return s
    def wag(s):
        """尾巴自己甩。照動作的時間算，循環的動作頭尾接得起來。"""
        if "Tail1" not in s.b.id: return
        side = {"idle": 10., "run": 22., "victory": 20.}.get(s.clip, 5.); up = {"run": 14., "leap_start": -8., "leap_air": 30., "leap_slam": 34., "hit": 24., "victory": 22., "death": 10.}.get(s.clip, 0.); a = 2*np.pi*s.at/s.clips[s.clip][0][-1]*(2 if s.clip == "victory" else 1)
        for i in range(3): s.spin("Tail%d" % (i+1), rot(UP, side*np.sin(a-.9*i))@rot([0, 0, 1], -(up*(.55 if i == 0 else .35)+5*np.sin(a+1.2-.9*i))))
    def lift(s, n, deg): side = unit(s.g[n][:3, :3]@s.rest[n][:3, :3].T@Ti@[1, 0, 0]); s.spin(n, rot(side, -deg))
    def key(s, rows):
        a = b = rows[0]
        for r in rows:
            b = r
            if r[0] >= s.at: break
            a = r
        k = 0 if a is b else np.clip((s.at-a[0])/(b[0]-a[0]), 0, 1); k = k*k*(3-2*k); f = lambda r, i: np.array(r[i:i+3], float) if len(r) > i else UP
        return lerp(f(a, 1), f(b, 1), k), unit(lerp(f(a, 4), f(b, 4), k))
    def point(s, S, way):
        if S in s.weapon: h = s.g[S+"Hand"]; s.spin(S+"Hand", between(unit((h@s.weapon[S])[:3, 1]), unit(way)))
    def aim(s, S): return unit((s.g[S+"Hand"]@s.weapon[S])[:3, 1])
    def arms(s):
        c, k = s.clip, s.look["手勢"]; f = s.look.get("抬頭倍", {}).get(c, .3 if c == "victory" else -.7 if c == "hit" else 1.); s.lift("Neck", s.look["抬頭"][0]*f); s.lift("Head", s.look["抬頭"][1]*f); B, o = s.upright()
        if c == "death": B = Ti@(T@s.g["Spine2"][:3, :3]@s.rest["Spine2"][:3, :3].T@Ti)
        swing = np.array([0, 0, s.look["甩手"]*s.phase]) if c == "run" else np.zeros(3); chest = T@s.rest["Spine2"][:3, 3]; flip = np.array([-1, 1, 1]); two = bool(s.look["左手"])
        if c in k:
            p, w = s.key(k[c]); s.two(("Right"), o+B@(p-swing+chest-CHEST)); s.point("Right", B@w)
            if two: s.two("Left", o+B@(p*flip+swing+chest-CHEST)); s.point("Left", B@(w*flip))
        else: s.spin("RightArm", Ti@rot(UP, -s.look["右臂張開"])@T)
        if not two or c not in k: s.two("Left", o+B@((s.key(k[c+"_左"])[0] if c+"_左" in k else s.left-chest)+swing+chest-CHEST))
        if "肚子" in s.look:
            s.clear("Right", -1); s.clear("Left", 1)
            if c in k: s.point("Right", B@w)
    def swing(s, n, a, b): s.spin(n, between(a, b))
    def two(s, S, goal):
        for n in ("Arm", "ForeArm", "Hand"): s.l[S+n] = s.loc[S+n].copy()
        s.flow(S+"Arm"); a, e, h = (s.g[S+n][:3, 3].copy() for n in ("Arm", "ForeArm", "Hand")); U, L = np.linalg.norm(e-a), np.linalg.norm(h-e); fist = np.linalg.norm(s.grip(S)-h); way = goal-a; r = np.clip(np.linalg.norm(way)-fist*.8, abs(U-L)+.001, (U+L)*.985); way = unit(way)
        out = s.upright()[0]@[.75 if S == "Left" else -.75, -.25, -.6]; pole = unit(out-way*(out@way)); x = (U*U-L*L+r*r)/(2*r); elbow = a+way*x+pole*np.sqrt(max(U*U-x*x, 0))
        s.swing(S+"Arm", e-a, elbow-a); s.swing(S+"ForeArm", s.g[S+"Hand"][:3, 3]-s.g[S+"ForeArm"][:3, 3], a+way*r-elbow)
    def clear(s, S, way):
        b, fat = s.look["肚子"], s.look["臂粗"]; mid = s.rest["Spine"][:3, 3]+Ti@[b[0], b[2], -b[1]]; mv = s.g["Spine"]@np.linalg.inv(s.rest["Spine"]); inv = np.linalg.inv(mv); r = np.array([b[4], b[5], b[3]])+fat; f = unit(mv[:3, 0])
        for _ in range(40):
            e, h = s.g[S+"ForeArm"][:3, 3], s.grip(S)
            if min(np.linalg.norm(((inv@np.r_[lerp(e, h, k*.25), 1])[:3]-mid)/r) for k in range(5)) >= 1: return
            s.spin(S+"Arm", rot(f, 3.*way))
    def ground(s):
        low = want = 9.
        for S, q in (("Left", "l"), ("Right", "r")):
            for a, p, x, y in (("Foot", "Foot", "foot.", "foot."), ("ToeBase", "ToeBase", "toes.", "toes."), ("Foot", "ToeBase", "foot.", "toes."), ("ToeBase", "Toe_End", "toes.", "toes.")):
                v = np.r_[s.rest[S+p][:3, 3], 1]; v[1] = 0; low = min(low, (s.g[S+a]@np.linalg.inv(s.rest[S+a])@v)[1]); u = s.hero.rest[y+q][1].copy(); u[1] = 0; (R, t), (R0, t0) = s.old[x+q], s.hero.rest[x+q]; want = min(want, (R@R0.T@(u-t0)+t)[1]/SIZE)
        s.seat = max(want, 0)*s.ratio-low
    def lowest(s, S): h = s.g[S+"Hand"]@s.weapon[S]; return (s.hull[S]@h[:3, :3].T+h[:3, 3])[:, 1].min()
    def off_floor(s, S):
        fl = -s.seat; fist = s.grip(S); least = fl+s.look.get("拳頭離地", .1)
        if fist[1] < least and s.clip != "death": w = s.aim(S); s.two(S, np.array([fist[0], least, fist[2]])); s.point(S, w)
        f = s.upright()[0]@[0, 0, 1]; f[1] = 0; f = unit(f); a = s.aim(S)
        if s.planted() > 0 and a[1] < .2 and a@f < .6: s.point(S, unit(f-UP*.45))
        s.roll(S); s.flat(S)
        for _ in range(90):
            if s.lowest(S) >= fl-.008: return
            x = np.cross(s.aim(S), UP)
            if np.linalg.norm(x) < .01: return
            s.spin(S+"Hand", rot(x, 2.))
    # ---- 看與量 ----
    def parts(s):
        """[(名字, 零件)]，遊戲方向、公尺（含大小與貼地）。"""
        k = SIZE*s.look["大小"]; L = np.eye(4); L[:3, :3] = T; Li = L.T; out = []
        A = np.eye(4); A[:3, 3] = -s.arm; P, N = s.b.skin({n: L@s.g[n]@np.linalg.inv(s.rest[n])@Li@A for n in s.b.names}); out.append(("body", dict(P=P, N=N, UV=s.b.UV, C=None, I=s.b.I, tex=s.b.tex[::2, ::2]/255.)))
        def add(name, m, M): out.append((name, dict(m, P=m["P"]@M[:3, :3].T+M[:3, 3], N=m["N"]@M[:3, :3].T, tex=None)))
        for n, q in s.look["零件"].items():
            if n != "bull_snort" or s.clip in SNORT: add("gear", s.gear[n.replace("@", "_")], L@s.g[q["骨"]]@np.linalg.inv(s.rest[q["骨"]])@Li)
        for S in s.weapon: add(S, s.mesh[S], L@s.g[S+"Hand"]@s.weapon[S])
        for _, m in out: m["P"] = (m["P"]+[0, s.seat, 0])*k
        return out
    def facts(s, views):
        """各個方向武器頭露出幾成；武器頭中心在身體前面幾公尺、最低離地幾公尺、插進身體的點佔幾成與最深幾公尺。"""
        ps = s.parts(); body = ps[0][1]; out = {}; tree = cKDTree(body["P"]); hip = (T@s.g["Hips"][:3, 3])*SIZE*s.look["大小"]
        for S in s.weapon:
            m = dict(ps)[S]; top = s.mesh[S]["P"][:, 1] > HEAD[s.look["右手"]]; d, i = tree.query(m["P"][top], 6); deep = ((m["P"][top][:, None]-body["P"][i])*body["N"][i]).sum(-1).max(1); inside = (deep < 0) & (d[:, 0] < .35)
            see = [s.seen(ps, S, top, *v) for v in views]; c = m["P"][top].mean(0)-hip; out[S] = dict(露出=[round(float(x), 2) for x in see], 前=round(float(c[2]), 2), 旁=round(float(c[0]), 2), 最低=round(float(m["P"][:, 1].min()), 3), 插身=(round(float(inside.mean()), 2), round(float(-deep[inside].min()), 2) if inside.any() else 0.))
        return out
    def seen(s, ps, S, top, yaw, el, H=300):
        az, el = np.radians(-yaw), np.radians(el); v = np.array([np.sin(az)*np.cos(el), np.sin(el), np.cos(az)*np.cos(el)]); r = np.array([np.cos(az), 0, -np.sin(az)]); u = np.cross(v, r); k = H/6.; res = []
        for alone in (True, False):
            zb = np.full((H, H), -1e9); buf = np.zeros((H, H, 9))
            for n, m in ps:
                if alone and n != S: continue
                p = np.stack([H/2+m["P"]@r*k, H*.6-m["P"]@u*k, m["P"]@v], -1); a = np.zeros((len(p), 9)); a[:, 0] = (top if n == S else 0)*1.; raster(p[m["I"]], a[m["I"]], zb, buf)
            res.append((buf[..., 0] > .5).sum())
        return res[1]/max(res[0], 1)
    def picture(s, yaw, el, high, size=360, up=None):
        ps = [m for _, m in s.parts()]; ps = ps[1:]+[ps[0]]; mid = np.array([0, high*.2 if up is None else up, 0]); return (shot(ps, -yaw, el, mid, high, size, s.look["隊伍色"])*255).astype(np.uint8).copy()
if __name__ == "__main__":
    TRY = json.loads(os.environ.get("TRY", "{}"))      # 試手勢用：TRY='{"leap_slam": [[秒,…]]}' 蓋掉角色表裡的
    A = sys.argv[1:]; p = Puppet(A[1]); p.look["砸地翻"] = TRY.pop("砸地翻", p.look.get("砸地翻", 0.)); p.look["手勢"].update(TRY)
    clip = A[4] if len(A) > 4 else "leap_slam"; ts = [float(x) for x in (A[2] if len(A) > 2 else "0.033,0.067,0.1,0.167,0.25,0.333,0.42,0.5").split(",")]; V = [tuple(map(float, v.split(","))) for v in (A[3] if len(A) > 3 else "28,42;0,42;90,42;-90,42;180,42").split(";")]; rows = [[] for _ in V]; high = 5.6*p.look["大小"]/1.18
    for t in ts:
        p.pose(clip, t); f = p.facts(V); print("%s %s %.2f" % (A[1], clip, t), " ".join("%s:%s" % (S, " ".join("%s=%s" % x for x in q.items())) for S, q in f.items()))
        for r, v in zip(rows, V): im = p.picture(*v, high); cv2.putText(im, "%.2f yaw%d el%d" % (t, *v), (6, 18), 0, .5, (200, 0, 0), 1); r.append(im)
    Image.fromarray(np.vstack([np.hstack(r) for r in rows])).save(A[0])
