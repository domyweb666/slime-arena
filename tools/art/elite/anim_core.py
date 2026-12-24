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


def body_keys(name):
    out = []
    for k in CLIPS[name]["keys"]:
        d = dict(BASE)
        d.update({c: k[c] for c in CH})
        d["t"] = k["t"]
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


def arm(M, qc, side, grip, hdl):
    """手到握把：回傳誤差與各段旋轉"""
    sx = 1 if side == ".l" else -1
    f = (lambda a: Vv(a)) if sx > 0 else (lambda a: MIR(Vv(a)))
    l1, l2 = (Vv(ELBOW) - Vv(UPPERARM)).length, (Vv(WRIST) - Vv(ELBOW)).length
    base = M["chest"] @ REST["chest"].inverted()
    rel = qc.inverted() @ (grip - (base @ f(UPPERARM)))
    lift = 32 * max(0, min(1, (rel.z + .12) / .6))
    fwd = 16 * max(0, min(1, (-rel.y - .15) / .4))
    q_sh = qc @ Quaternion((0, 1, 0), D2R(-lift * sx)) @ Quaternion((0, 0, 1), D2R(-fwd * sx))
    a = base @ REST["shoulder" + side].translation + q_sh @ (f(UPPERARM) - f(SHOULDER_IN))
    pole = qc @ Vector((.75 * sx, .35, -.62 + .55 * max(0, min(1, rel.z / .5))))
    fd = (grip - a).normalized()
    for _ in range(8):
        d0 = fd - hdl * fd.dot(hdl)
        if d0.length < 1e-3:
            d0 = qc @ Vector((0, -1, 0))
            d0 = d0 - hdl * d0.dot(hdl)
        d0.normalize()
        beta = d0.angle(fd)
        tau = min(D2R(42), beta * .60)
        ax = d0.cross(fd)
        qt = Quaternion(ax.normalized(), tau) if ax.length > 1e-5 else Quaternion()
        q_hand = frame_from(qt @ d0, qt @ hdl, side)
        wrist = grip - q_hand @ (f(GRIP) - f(WRIST))
        e, wr, miss = two_bone(a, wrist, l1, l2, pole)
        fd = (wr - e).normalized()
    return miss, q_sh, a, e, wr, q_hand, pole


def solve2(p, clip):
    M = {}

    def place(name, q, head=None):
        r = REST[name]
        if head is None:
            head = M[PARENT[name]] @ REST[PARENT[name]].inverted() @ r.translation
        M[name] = Matrix.Translation(head) @ q.to_matrix().to_4x4() @ r.to_3x3().to_4x4()

    I = Quaternion()
    place("root", I, Vector((0, 0, 0)))
    qh = rot(*p["hr"])
    place("hips", qh, Vv(HIPS) + Vector(p["hip"]))
    qs = qh @ rot(*p["sp"])
    place("spine", qs)
    qc = qs @ rot(*p["ch"])
    place("chest", qc)
    place("head", qc @ rot(*p["hd"]))
    R, L = p["R"], p["L"]
    sd = R["q"] @ Vector((0, 1, 0))
    for side in (".r", ".l"):
        sx = 1 if side == ".l" else -1
        f = (lambda a: Vv(a)) if sx > 0 else (lambda a: MIR(Vv(a)))
        if side == ".r":
            best = arm(M, qc, side, R["g"], sd)
            hdl = sd
        else:
            w = max(0, min(1, L["w"]))
            best = None
            for sl in ([.25, .235, .22, .205, .19, .265, .28] if L["sl"] is None else [L["sl"]]):
                on = R["g"] - sd * sl
                grip = on.lerp(L["g"], 1 - w)
                lq = L["q"] @ Vector((0, 1, 0))
                hdl = (sd * w + lq * (1 - w)).normalized() if 0 < w < 1 else (sd if w >= 1 else lq)
                r_ = arm(M, qc, side, grip, hdl)
                if best is None or r_[0] < best[0] - .004:
                    best = r_
        miss, q_sh, a, e, wr, q_hand, pole = best
        if miss > .02:
            WARN[clip + side] = max(WARN.get(clip + side, 0), miss)
        place("shoulder" + side, q_sh)
        rd1, rd2 = f(ELBOW) - f(UPPERARM), f(WRIST) - f(ELBOW)
        bn = (e - a).cross(wr - e)
        if bn.length < 1e-4:
            bn = pole.cross(wr - a) * -1
        bn.normalize()
        rn = Vector((0, 1, 0)).cross(rd1).normalized()
        rn = rn if rn.dot(rd1.cross(Vector((0, -1, 0)))) > 0 else -rn
        q_ua = align(rd1, e - a, rn, bn)
        place("upperarm" + side, q_ua, a)
        q0 = align(rd2, wr - e, rn, bn)
        h = q0.inverted() @ q_hand
        ax = rd2.normalized()
        tw = 2 * math.atan2(h.x * ax.x + h.y * ax.y + h.z * ax.z, h.w)
        tw = (tw + math.pi) % (2 * math.pi) - math.pi
        place("lowerarm" + side, q0 @ Quaternion(ax, tw * .6), e)
        place("wrist" + side, q_hand)
        place("hand" + side, q_hand)
        held = M["hand" + side] @ REST["hand" + side].inverted() @ f(GRIP)
        if side == ".r":
            M["handslot.r"] = Matrix.Translation(held) @ R["q"].to_matrix().to_4x4()
        elif LEFT_ITEM:
            M["handslot.l"] = Matrix.Translation(held) @ L["q"].to_matrix().to_4x4()
        else:
            place("handslot.l", q_hand)
        place("pauldron" + side, q_sh @ I.slerp(q_sh.inverted() @ q_ua, .30))
    for side, sx, fk in ((".l", 1, "fl"), (".r", -1, "fr")):
        f = (lambda a: Vv(a)) if sx > 0 else (lambda a: MIR(Vv(a)))
        x, y, z_, yaw, pit = p[fk]
        qf = Quaternion((0, 0, 1), D2R(yaw)) @ Quaternion((1, 0, 0), D2R(pit))
        ank = f(ANKLE) + Vector((x, y, z_))
        if pit > 0:
            ank = f(BALL) + Vector((x, y, z_)) + qf @ (f(ANKLE) - f(BALL))
        hp = M["hips"] @ REST["hips"].inverted() @ f(UPPERLEG)
        l1, l2 = (Vv(KNEE) - Vv(UPPERLEG)).length, (Vv(ANKLE) - Vv(KNEE)).length
        pole = Quaternion((0, 0, 1), D2R(p["hr"][0] * .5 + yaw * .5)) @ Vector((.16 * sx, -1, .9 if clip == "death" else .25))
        kn, an, miss = two_bone(hp, ank, l1, l2, pole)
        if miss > .02:
            WARN[clip + fk] = max(WARN.get(clip + fk, 0), miss)
        rd1, rd2 = f(KNEE) - f(UPPERLEG), f(ANKLE) - f(KNEE)
        kd = kn - (hp + an) / 2
        if kd.length < 1e-3:
            kd = pole
        place("upperleg" + side, align(rd1, kn - hp, Vector((0, -1, 0)), kd), hp)
        place("lowerleg" + side, align(rd2, an - kn, Vector((0, -1, 0)), kd), kn)
        place("foot" + side, qf, an)
        place("toes" + side, Quaternion((0, 0, 1), D2R(yaw)) @ Quaternion((1, 0, 0), D2R(pit * .25 if pit > 0 and z_ < .06 else pit)))
        tv = qh.inverted() @ (kn - hp)
        p["thigh" + side] = math.degrees(math.atan2(-tv.y, -tv.z))
    p["qh"] = qh
    return M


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


def bake(rig, name, c, k):
    """把一段動作寫進骨架，k＝整隻放大倍率（位移要一起乘）"""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    loop = c.get("loop")
    frames, mats = [], []
    for i in range(c["n"] + 1):
        u = i / c["n"]
        p = c["fn"](u % 1.0 if loop else u) if "fn" in c else sample2(c, u)
        if "rootfn" in c:
            p["ry"] = (c["rootfn"](u),)
        mats.append(solve2(p, name))
        frames.append(p)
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
