# 動作解算的共用段：沿用 ../gladiator/4_anim.py 的姿勢表與反向運動工具，加上左手獨立持物、整隻轉圈、布條。
# 由 3_anim.py 執行，不單獨跑。
_src = open(os.path.join(HERE_E, "..", "gladiator", "4_anim.py"), encoding="utf8").read()
_src = _src[_src.index("FPS = 30"):_src.index("for pb in rig.pose.bones:")].replace('bpy.ops.wm.open_mainfile(filepath=WORK + "/model.blend")', "")
exec(_src)

QF = Quaternion((0.92, 0.25, -0.2, 0.1)).normalized()


def fist(d):
    """空手：拳頭握把方向"""
    d = Vector(d).normalized()
    x = Vector((0, 0, 1)).cross(d) if abs(d.z) < .95 else Vector((1, 0, 0))
    x = (x - d * x.dot(d)).normalized()
    return Matrix((x, d, x.cross(d))).transposed().to_quaternion()


FIST = (-.35, -.55, .75)
Lw = lambda sl=.23: dict(w=1.0, sl=sl, g=Vector((.35, -.3, 1.05)), q=fist(FIST))  # 左手也握在右手那把武器上，sl 正＝往柄尾
Lh = lambda x, y, z_, d=FIST: dict(w=0.0, sl=.23, g=Vector((x, y, z_)), q=fist(d))  # 左手空著


def Lf(*a, **k):  # 左手自己拿一把
    s = S(*a, **k)
    return dict(w=0.0, sl=.23, g=s["g"], q=s["q"])


def Sh(gaz, r, h, naz, nel, roll=0):  # 盾牌：位置、盾面朝向
    r += .09  # 離身體遠一點，肩甲才不會從盾面穿出來
    n, up = dirv(naz, nel), dirv(naz, nel + 90)
    q = Matrix((up.cross(n), up, n)).transposed().to_quaternion() @ Quaternion((0, 0, 1), D2R(roll))
    return dict(w=0.0, sl=.23, g=Vector((sin(D2R(gaz)) * r, -cos(D2R(gaz)) * r, h)), q=q)


def Rh(x, y, z_, d=(.35, -.55, .75)):  # 右手空著
    return dict(g=Vector((x, y, z_)), q=fist(d))


sin, cos = math.sin, math.cos
BODY = CH + ["ry", "rib"]
BASE = dict(STANCE)
BASE.pop("s")
BASE.update(ry=(0,), rib=(0,))


def conv(s):
    """原本的單一握法換成左右手分開"""
    return (dict(g=s["g"], q=s["q"]), dict(w=float(s["lh"]), sl=None, g=s["lpos"] or Vector((.35, -.3, 1.05)), q=fist(s.get("lhd") or FIST)))


def body_keys(name, yaw=1.0):
    """yaw：往左轉身的幅度乘多少。長兵器刺出去時身體不轉過頭，左手才搆得到柄"""
    out = []
    for k in CLIPS[name]["keys"]:
        d = dict(BASE)
        d.update({c: k[c] for c in CH})
        d["t"] = k["t"]
        if yaw != 1.0 and d["hr"][0] > -10:
            for c in ("hr", "sp", "ch", "hd"):
                d[c] = (d[c][0] * yaw, *d[c][1:])
            d["hr"] = (d["hr"][0] - 14 * (1 - yaw), *d["hr"][1:])
            d["hd"] = (d["hd"][0] + 14 * (1 - yaw), *d["hd"][1:])
        out.append(d)
    return out


def X(t, R, L, **kw):
    d = dict(BASE)
    d.update(kw)
    d.update(t=t, R=R, L=L)
    return d


def mixq(ts, qs, u):
    a = []
    for q in qs:
        q = q.copy()
        if a and q.dot(a[-1]) < 0:
            q.negate()
        a.append(q)
    q = Quaternion([pchip(ts, [x[i] for x in a], u, False) for i in range(4)])
    q.normalize()
    return q


def vec(ts, vs, u):
    return Vector([pchip(ts, [x[i] for x in vs], u, False) for i in range(3)])


def sample2(c, u):
    ks, hs = c["keys"], c.get("hands") or c["keys"]
    out = {}
    ts = [k["t"] for k in ks]
    for ch in BODY:
        out[ch] = tuple(pchip(ts, [k[ch][i] for k in ks], u, False) for i in range(len(ks[0][ch])))
    ts = [k["t"] for k in hs]
    out["R"] = dict(g=vec(ts, [k["R"]["g"] for k in hs], u), q=mixq(ts, [k["R"]["q"] for k in hs], u))
    sls = [k["L"]["sl"] for k in hs]  # None＝自己找搆得到的位置
    sl = None if all(x is None for x in sls) else pchip(ts, [.23 if x is None else x for x in sls], u, False)
    out["L"] = dict(w=pchip(ts, [k["L"]["w"] for k in hs], u, False), sl=sl, g=vec(ts, [k["L"]["g"] for k in hs], u), q=mixq(ts, [k["L"]["q"] for k in hs], u))
    return out


def shoulder_of(M, qc, side, grip):
    """手舉高、往前伸時鎖骨跟著動。回傳鎖骨旋轉、上臂起點、手肘要朝哪"""
    sx = 1 if side == ".l" else -1
    f = SIDE[side]
    base = M["chest"] @ REST["chest"].inverted()
    rel = qc.inverted() @ (grip - (base @ f(UPPERARM)))
    lift = 32 * max(0, min(1, (rel.z + .12) / .6))
    fwd = 16 * max(0, min(1, (-rel.y - .15) / .4))
    q_sh = qc @ Quaternion((0, 1, 0), D2R(-lift * sx)) @ Quaternion((0, 0, 1), D2R(-fwd * sx))
    a = base @ REST["shoulder" + side].translation + q_sh @ (f(UPPERARM) - f(SHOULDER_IN))
    pole = qc @ Vector((.75 * sx, .35, -.62 + .55 * max(0, min(1, rel.z / .5))))
    return q_sh, a, pole


SIDE = {".l": lambda a: Vv(a), ".r": lambda a: MIR(Vv(a))}
L1, L2 = (Vv(ELBOW) - Vv(UPPERARM)).length, (Vv(WRIST) - Vv(ELBOW)).length
# 每格要試的解：手掌繞握把的角度、斜握幾度、手肘往外往內轉幾度
NPHI, TAUS, SWV = 40, (-42, -21, 0, 21, 42), (-35, 0, 35)
CAND = [(2 * math.pi / NPHI * a, D2R(t), D2R(w)) for a in range(NPHI) for t in TAUS for w in SWV]
CPHI = np.array([c[0] for c in CAND])
CEXT = np.array([(c[2] / D2R(35)) ** 2 * .25 + (c[1] / D2R(42)) ** 2 * .06 for c in CAND])


def hold(sh, side, grip, hdl, d0, tau=0.0, swv=0.0):
    """手掌繞著握把的方向 d0 定了以後，解出整條手臂。
    回傳 搆不到幾公尺、手肘、手腕、手的旋轉、上臂旋轉、前臂旋轉（還沒扭）、前臂扭角、手腕折角"""
    q_sh, a, pole = sh
    f = SIDE[side]
    ax = d0.cross(hdl)
    qt = Quaternion(ax, tau)  # 斜握：手掌可以往握把方向偏一點，手腕少折一點
    q_hand = frame_from(qt @ d0, qt @ hdl, side)
    wt = grip - q_hand @ (f(GRIP) - f(WRIST))
    if swv:
        pole = Quaternion((wt - a).normalized(), swv) @ pole
    e, wr, miss = two_bone(a, wt, L1, L2, pole)
    fd = (wr - e).normalized()
    rd1, rd2 = f(ELBOW) - f(UPPERARM), f(WRIST) - f(ELBOW)
    bn = (e - a).cross(wr - e)
    if bn.length < 1e-4:
        bn = pole.cross(wr - a) * -1
    bn.normalize()
    rn = Vector((0, 1, 0)).cross(rd1).normalized()
    rn = rn if rn.dot(rd1.cross(Vector((0, -1, 0)))) > 0 else -rn
    q_ua, q0 = align(rd1, e - a, rn, bn), align(rd2, wr - e, rn, bn)
    h, x = q0.inverted() @ q_hand, rd2.normalized()
    tw = 2 * math.atan2(h.x * x.x + h.y * x.y + h.z * x.z, h.w)
    tw = (tw + math.pi) % (2 * math.pi) - math.pi
    return miss, e, wr, q_hand, q_ua, q0, tw, math.degrees((q_hand @ f(HAND_D)).angle(fd))


def cost(r):
    """手腕折超過 25 度、前臂扭超過 85 度開始扣分，搆不到扣最重"""
    return (max(0, r[0]) / .008) ** 2 + (max(0, r[7] - 25) / 22) ** 2 + (max(0, abs(math.degrees(r[6])) - 85) / 18) ** 2 + (r[7] / 90) ** 2


PINS = {}


def arm_path(Ms, qcs, side, grips, hdls, loop):
    """整段動作一起挑手掌繞握把的角度：每格都不折手腕，前後格又接得順。
    頭尾如果是別段動作用過的同一個姿勢（例如 idle），就用同一個解，切動作才不會跳"""
    n = len(grips)
    sh = [shoulder_of(M, q, side, g) for M, q, g in zip(Ms, qcs, grips)]
    refs = []
    for i, h in enumerate(hdls):
        r = refs[-1] if refs else qcs[0] @ Vector((0, -1, 0))
        r = r - h * r.dot(h)
        if r.length < .05:
            r = qcs[i] @ Vector((1, 0, 0))
            r = r - h * r.dot(h)
        refs.append(r.normalized())
    D = lambda i, phi: Quaternion(hdls[i], phi) @ refs[i]
    key = lambda i: (side, tuple(round(x, 2) for v_ in (grips[i], hdls[i], sh[i][1]) for x in v_))
    N = len(CAND)
    C, Q = np.zeros((n, N)), np.zeros((n, N, 4))
    for i in range(n):
        for j, (phi, tau, swv) in enumerate(CAND):
            r = hold(sh[i], side, grips[i], hdls[i], D(i, phi), tau, swv)
            C[i, j], Q[i, j] = cost(r), tuple(r[3])
        C[i] += CEXT
    pin = {}
    for i in (0, n - 1):
        if key(i) in PINS:
            d, tau, swv = PINS[key(i)]
            phi = math.atan2(hdls[i].dot(refs[i].cross(d)), refs[i].dot(d)) % (2 * math.pi)
            pin[i] = (phi, tau, swv)
            df = np.abs(CPHI - phi)
            C[i] += 60 * np.minimum(df, 2 * math.pi - df) ** 2 + 8 * np.array([(c[1] - tau) ** 2 + (c[2] - swv) ** 2 for c in CAND])
    turn = lambda A_, B_: (np.maximum(0, 2 * np.degrees(np.arccos(np.clip(np.abs(A_ @ B_.T), 0, 1))) - 22) / 42) ** 2
    if loop and 0 not in pin:
        C[0] += 1e4 * (np.arange(N) != int(np.argmin(C.sum(0) if hdls[0].dot(hdls[n // 2]) > .97 else C[0])))
    tot, back = C[0].copy(), []
    for i in range(1, n):
        if loop and i == n - 1:
            C[i] += 50 * turn(Q[i], Q[0][[int(np.argmin(C[0]))]])[:, 0]
        t = tot[:, None] + turn(Q[i - 1], Q[i])
        back.append(t.argmin(0))
        tot = t.min(0) + C[i]
    p = [int(tot.argmin())]
    for b in reversed(back):
        p.append(int(b[p[-1]]))
    path = np.array([CAND[j] for j in p[::-1]])
    path[:, 0] = np.unwrap(path[:, 0])
    for i, v_ in pin.items():
        path[i] = (path[i, 0] + (v_[0] - path[i, 0] + math.pi) % (2 * math.pi) - math.pi, v_[1], v_[2])
    for _ in range(3):  # 格點是一格一格的，抹平
        if n > 2:
            path[1:-1] = path[:-2] * .25 + path[1:-1] * .5 + path[2:] * .25
    out = []
    for i in range(n):
        d = D(i, path[i, 0])
        if i in (0, n - 1):
            PINS.setdefault(key(i), (d, path[i, 1], path[i, 2]))
        out.append((sh[i], hold(sh[i], side, grips[i], hdls[i], d, path[i, 1], path[i, 2])))
    return out


def slide(Ms, qcs, held, sd, L):
    """左手沿著柄滑到搆得到的地方：先照動作表寫的位置，不行就往旁邊找最近的。跟右手至少隔 .155"""
    want, got = [], []
    for M, qc, o, d, l in zip(Ms, qcs, held, sd, L):
        w0 = .235 if l["sl"] is None else l["sl"]
        best = None
        for ds in sorted((x * .015 for x in range(-16, 17)), key=abs):
            sl = w0 + ds
            if abs(sl) < .155 or sl * w0 < 0 or not SLIDE[0] <= -sl <= SLIDE[1]:
                continue
            g = o - d * sl
            sh = shoulder_of(M, qc, ".l", g)
            r0 = qc @ Vector((0, -1, 0))
            r0 = r0 - d * r0.dot(d)
            r0 = r0.normalized() if r0.length > .05 else d.orthogonal().normalized()
            m = min(hold(sh, ".l", g, d, Quaternion(d, k * math.pi / 6) @ r0)[0] for k in range(12))
            if best is None or m < best[0] - .003:
                best = (m, sl)
            if m < .002:
                break
        got.append(best[1])
    for _ in range(4):
        got = [got[0]] + [got[i - 1] * .25 + got[i] * .5 + got[i + 1] * .25 for i in range(1, len(got) - 1)] + [got[-1]]
    return got


def solve_all(P, name, loop):
    """一段動作所有格一起解，回傳每格的骨頭矩陣"""
    Ms, qcs = [], []

    def place(M, nm, q, head=None):
        r = REST[nm]
        if head is None:
            head = M[PARENT[nm]] @ REST[PARENT[nm]].inverted() @ r.translation
        M[nm] = Matrix.Translation(head) @ q.to_matrix().to_4x4() @ r.to_3x3().to_4x4()

    I = Quaternion()
    for p in P:
        M = {}
        place(M, "root", I, Vector((0, 0, 0)))
        qh = rot(*p["hr"])
        place(M, "hips", qh, Vv(HIPS) + Vector(p["hip"]))
        qs = qh @ rot(*p["sp"])
        place(M, "spine", qs)
        qc = qs @ rot(*p["ch"])
        place(M, "chest", qc)
        place(M, "head", qc @ rot(*p["hd"]))
        p["qh"] = qh
        Ms.append(M)
        qcs.append(qc)
    Y = Vector((0, 1, 0))
    sd = [(p["R"]["q"] @ Y).normalized() for p in P]
    for side in (".r", ".l"):
        f = SIDE[side]
        if side == ".r":
            grips, hdls = [p["R"]["g"] for p in P], sd
        else:
            ws = [max(0, min(1, p["L"]["w"])) for p in P]
            sl = slide(Ms, qcs, held, sd, [p["L"] for p in P]) if max(ws) > 0 else [.23] * len(P)
            grips, hdls = [], []
            for p, w, o, d, s_ in zip(P, ws, held, sd, sl):
                lq = (p["L"]["q"] @ Y).normalized()
                if 0 < w < 1 and lq.dot(d) < 0:  # 換手的時候虎口走近的那一邊
                    h = (d * w + lq * (1 - w))
                    h = h.normalized() if h.length > .2 else d
                else:
                    h = (d * w + lq * (1 - w)).normalized()
                grips.append((o - d * s_).lerp(p["L"]["g"], 1 - w))
                hdls.append(h)
        path = arm_path(Ms, qcs, side, grips, hdls, loop)
        held = []
        for i, (M, p, ((q_sh, a, _), r)) in enumerate(zip(Ms, P, path)):
            miss, e, wr, q_hand, q_ua, q0, tw, bend = r
            if side == ".l" and not LEFT_ITEM and bend > 30:  # 空著的手不必對準什麼，手腕放直一點
                hd_ = q_hand @ f(HAND_D)
                ax = hd_.cross(wr - e)
                if ax.length > 1e-4:
                    q_hand = Quaternion(ax.normalized(), D2R((bend - 30) * (1 - ws[i]))) @ q_hand
            if miss > .005:
                WARN[name + side] = max(WARN.get(name + side, 0), miss)
            place(M, "shoulder" + side, q_sh)
            place(M, "upperarm" + side, q_ua, a)
            place(M, "lowerarm" + side, q0 @ Quaternion((f(WRIST) - f(ELBOW)).normalized(), tw * .6), e)
            place(M, "wrist" + side, q_hand)
            place(M, "hand" + side, q_hand)
            at = M["hand" + side] @ REST["hand" + side].inverted() @ f(GRIP)
            held.append(at)
            if side == ".r":
                M["handslot.r"] = Matrix.Translation(at) @ p["R"]["q"].to_matrix().to_4x4()
            elif LEFT_ITEM:
                M["handslot.l"] = Matrix.Translation(at) @ p["L"]["q"].to_matrix().to_4x4()
            else:
                place(M, "handslot.l", q_hand)
            place(M, "pauldron" + side, q_sh @ I.slerp(q_sh.inverted() @ q_ua, .30))
    for M, p in zip(Ms, P):
        for side, sx, fk in ((".l", 1, "fl"), (".r", -1, "fr")):
            up = 0.0
            for _ in range(3):
                leg(M, p, name, side, sx, fk, place, up)
                low = min((M[b] @ REST[b].inverted() @ q).z for b, q in FOOT_PTS[side])
                if low > -.002:
                    break
                up -= low  # 腳底陷進地面就把腳踝抬高
    if loop:
        Ms[-1] = Ms[0]
    return Ms


def leg(M, p, name, side, sx, fk, place, up):
    f = SIDE[side]
    x, y, z_, yaw, pit = p[fk]
    qf = Quaternion((0, 0, 1), D2R(yaw)) @ Quaternion((1, 0, 0), D2R(pit))
    ank = f(ANKLE) + Vector((x, y, z_))
    if pit > 0:
        ank = f(BALL) + Vector((x, y, z_)) + qf @ (f(ANKLE) - f(BALL))
    ank.z += up
    hp = M["hips"] @ REST["hips"].inverted() @ f(UPPERLEG)
    l1, l2 = (Vv(KNEE) - Vv(UPPERLEG)).length, (Vv(ANKLE) - Vv(KNEE)).length
    pole = Quaternion((0, 0, 1), D2R(p["hr"][0] * .5 + yaw * .5)) @ Vector((.16 * sx, -1, .9 if name == "death" else .25))
    kn, an, miss = two_bone(hp, ank, l1, l2, pole)
    if miss > .02:
        WARN[name + fk] = max(WARN.get(name + fk, 0), miss)
    rd1, rd2 = f(KNEE) - f(UPPERLEG), f(ANKLE) - f(KNEE)
    kd = kn - (hp + an) / 2
    if kd.length < 1e-3:
        kd = pole
    place(M, "upperleg" + side, align(rd1, kn - hp, Vector((0, -1, 0)), kd), hp)
    place(M, "lowerleg" + side, align(rd2, an - kn, Vector((0, -1, 0)), kd), kn)
    place(M, "foot" + side, qf, an)
    place(M, "toes" + side, Quaternion((0, 0, 1), D2R(yaw)) @ Quaternion((1, 0, 0), D2R(pit * .25 if pit > 0 and z_ < .06 else pit)))
    tv = p["qh"].inverted() @ (kn - hp)
    p["thigh" + side] = math.degrees(math.atan2(-tv.y, -tv.z))


def ribbons(frames, loop):
    """六條布條往外張幾度：站著垂著、腿頂到會讓開、轉得越快張得越開"""
    n = len(frames)
    out = [[0] * 6 for _ in range(n)]
    x = [12.0] * 6
    for rep in range(3 if loop else 1):
        for i, p in enumerate(frames):
            j = i - 1 if i else (n - 2 if loop else 0)
            sp_ = abs(p["ry"][0] - frames[j]["ry"][0])
            sp_ = min(sp_, abs(360 - sp_))
            for k in range(6):
                a = D2R(30 + 60 * k)
                th = p["thigh.l"] if k < 3 else p["thigh.r"]
                t = 12 + max(0, th * cos(a)) * .85 + p["hr"][1] * cos(a) * .6 - max(0, p["hr"][1]) * .1 + min(64, sp_ * 2.7) + p["rib"][0]
                x[k] += (max(2, min(82, t)) - x[k]) * (.38 if rep or i else 1)
                out[i][k] = x[k]
    if loop:
        out[-1] = out[0]
    return out


GRIP_W = {}


def bake(rig, name, c, k):
    """把一段動作寫進骨架，k＝整隻放大倍率（位移要一起乘）"""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    loop = c.get("loop")
    frames = []
    for i in range(c["n"] + 1):
        u = i / c["n"]
        p = c["fn"](u % 1.0 if loop else u) if "fn" in c else sample2(c, u)
        if "rootfn" in c:
            p["ry"] = (c["rootfn"](u),)
        frames.append(p)
    mats = solve_all(frames, name, loop)
    GRIP_W[name] = [0 if LEFT_ITEM else round(p["L"]["w"], 4) for p in frames]
    cl = cloth(frames, loop)
    if loop:
        cl[-1] = cl[0]
    rb = ribbons(frames, loop) if "ribbon.1" in REST else None
    last = {}
    for i, (M, p) in enumerate(zip(mats, frames)):
        qh = p["qh"]
        for nm, ang in (("cloth_f", cl[i][0]), ("cloth_b", -cl[i][1])):
            r = REST[nm]
            M[nm] = Matrix.Translation(M["hips"] @ REST["hips"].inverted() @ r.translation) @ (qh @ Quaternion((1, 0, 0), D2R(-ang))).to_matrix().to_4x4() @ r.to_3x3().to_4x4()
        if rb:
            for j in range(6):
                a = D2R(30 + 60 * j)
                d = Vector((sin(a), -cos(a), 0))
                r = REST["ribbon.%d" % (j + 1)]
                q = qh @ Quaternion(Vector((0, 0, -1)).cross(d).normalized(), D2R(rb[i][j] - 8))
                M["ribbon.%d" % (j + 1)] = Matrix.Translation(M["hips"] @ REST["hips"].inverted() @ r.translation) @ q.to_matrix().to_4x4() @ r.to_3x3().to_4x4()
        for nm in ORDER:
            par, pb = PARENT[nm], rig.pose.bones[nm]
            loc = REST[nm] if par is None else M[par] @ REST[par].inverted() @ REST[nm]
            basis = loc.inverted() @ M[nm]
            q = basis.to_quaternion()
            if nm == "root":
                q = REST[nm].to_quaternion().inverted() @ Quaternion((0, 0, 1), D2R(p["ry"][0])) @ REST[nm].to_quaternion()
            if nm in last and q.dot(last[nm]) < 0:
                q.negate()
            last[nm] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=i, group=nm)
            if nm in ("hips", "handslot.r") or (nm == "handslot.l" and LEFT_ITEM):
                pb.location = basis.translation * k
                pb.keyframe_insert("location", frame=i, group=nm)
    act.frame_range = (0, c["n"])
    act.use_frame_range = True
    act.use_cyclic = bool(loop)
