"""把素體原本的頭換成另外生的整顆頭（heads/<名字>_head.glb：Tripo 生的，面向 +X，含頭髮、鬍子、脖子）。build.py 用。
做的事：兩邊的脖子各切一刀、把新脖子的切口貼到身體的切口上再補一圈皮；調膚色髮色；壓扁會刺穿頭盔的頭髮；身體與頭併成一張貼圖，臉分到最大塊。
座標都是素體自己的：面向 +X、Y 朝上、總高 1。"""
import heapq
import numba as nb
import numpy as np
from PIL import Image
from scipy import fft
from scipy.ndimage import binary_dilation, distance_transform_edt, gaussian_filter1d
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra

ATLAS, CELL, FACE_PART = 1024, 4, .28          # 貼圖邊長；排版的格子幾像素；臉佔整張的幾成（.25 就是 512 見方）
BACK, THROAT, GAP = (-.11, .790), (.03, .725), .010   # 切脖子的斜面：後頸高、喉嚨低；補的那圈皮多寬
FIT, SHADE, STIFF = .075, .085, .055           # 離切口多遠以內：形狀慢慢貼過去、顏色慢慢接過去、骨頭權重慢慢變成只跟頭


def ease(x): x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)
def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)
def linear(c): return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
def screen(c): return np.where(c <= .0031308, c * 12.92, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - .055)
def weld(P): return np.unique(np.round(P / 2e-5).astype(np.int64), axis=0, return_inverse=True)[1].reshape(-1)
def groups(I, n): return connected_components(coo_matrix((np.ones(3 * len(I)), (I.reshape(-1), np.roll(I, -1, 1).reshape(-1))), (n, n)), False)[1]
def over(P): return P[:, 1] - (BACK[1] + (P[:, 0] - BACK[0]) * (THROAT[1] - BACK[1]) / (THROAT[0] - BACK[0])) - .8 * np.maximum(np.abs(P[:, 2]) - .10, 0)


def slice_(V, I, f):
    """沿著 f = 0 把三角形切開，兩邊都留著。回傳（頂點, 三角形, 每片在哪一邊, 新切出來的點從第幾個開始）。"""
    f = np.where(np.abs(f) < 1e-6, 1e-6, f); V = list(V); T, side, made, first = [], [], {}, len(V)
    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in made: t = f[k[0]] / (f[k[0]] - f[k[1]]); made[k] = len(V); V.append(V[k[0]] * (1 - t) + V[k[1]] * t)
        return made[k]
    for t in I:
        s = f[t] > 0
        if s.all() or not s.any(): T.append(t); side.append(s[0]); continue
        k = int(np.argmax(s if s.sum() == 1 else ~s)); a, b, c = t[k], t[(k + 1) % 3], t[(k + 2) % 3]; ab, ac = mid(a, b), mid(a, c)
        T += [(a, ab, ac), (ab, b, c), (ab, c, ac)]; side += [s[k], ~s[k], ~s[k]]
    return np.array(V), np.array(T), np.array(side, bool), first


def ring(V, T, gone, first):
    """丟掉的跟留下的共用的切口。"""
    both = np.intersect1d(T[gone], T[~gone]); return both[both >= first]


def around(P, mid): return np.arctan2(P[:, 2] - mid[2], P[:, 0] - mid[0])
def loop_of(angle, X, at):
    """切口上的值照角度內插。"""
    k = np.argsort(angle); a, x = angle[k], X[k]; a, x = np.r_[a - 2 * np.pi, a, a + 2 * np.pi], np.r_[x, x, x]
    return np.stack([np.interp(at, a, x[:, i]) for i in range(x.shape[1])], 1)


def sample(img, uv):
    h, w = img.shape[:2]; x, y = uv[:, 0] * w - .5, uv[:, 1] * h - .5; i, j = np.floor(x).astype(int), np.floor(y).astype(int); a, b = (x - i)[:, None], (y - j)[:, None]
    g = lambda r, c: img[np.clip(r, 0, h - 1), np.clip(c, 0, w - 1)]
    return (g(j, i) * (1 - a) + g(j, i + 1) * a) * (1 - b) + (g(j + 1, i) * (1 - a) + g(j + 1, i + 1) * a) * b


def tone(img, look):
    """照顏色分成皮膚、毛髮、眼白牙齒…，各自調到 look["tone"] 寫的樣子：(貼圖裡原本的顏色, 要變成的顏色)，中間的顏色照距離混。"""
    c = np.asarray(img, float) / 255; flat = c.reshape(-1, 3); keys = np.array([k for k, _ in look["tone"]], float) / 255; to = np.array([t for _, t in look["tone"]], float) / 255
    hue = lambda x: np.c_[(x - x.mean(1, keepdims=True)) * 3.4, x.mean(1) * .55]
    d = ((hue(flat)[:, None] - hue(keys)[None]) ** 2).sum(2); w = 1 / (d + .0012) ** 2; w /= w.sum(1, keepdims=True)
    gain = np.exp(w @ np.log(linear(to) / linear(keys))); out = linear(flat) * gain
    skin = linear(to[0]); pale = np.clip((skin[0] / skin[2]) / np.maximum(out[:, 0] / np.maximum(out[:, 2], 1e-5), 1e-5) - 1, 0, 1) * w[:, 0]; pale = np.minimum(pale * 2.5, .85)[:, None]   # 皮膚上灰灰紫紫的陰影拉回膚色
    out = out * (1 - pale) + skin * ((out @ [.299, .587, .114]) / (skin @ [.299, .587, .114]))[:, None] * pale
    grey = out @ [.299, .587, .114]; out = np.maximum(grey[:, None] + (out - grey[:, None]) * look.get("rich", 1.0), 0)
    lift = look.get("lift", 1.0); g = np.maximum(out @ [.299, .587, .114], 1e-5); out *= (g ** (lift - 1))[:, None]      # lift < 1：烤在貼圖裡的陰影拉淡
    return np.clip(out, 0, 1).reshape(c.shape)


def squash(P, look, helmet):
    """盔裡面的頭髮：從頭中心往外看，超過盔殼就壓回去。只看朝外的面（盔底那片封口、內側的面不算），所以 room 要含盔殼的厚度。"""
    A, B, C = (helmet[0][helmet[1][:, k]] for k in range(3)); mid = np.array(look.get("core", (-.02, .90, 0))); way = P - mid; far = np.linalg.norm(way, axis=1); way = way / far[:, None]; wall = np.full(len(P), np.inf)
    e1, e2 = B - A, C - A; out = unit(np.cross(e1, e2))
    for v, d in enumerate(way):
        h = np.cross(d, e2); a = (e1 * h).sum(1); ok = out @ d > .05; a = np.where(ok, a, 1); s = mid - A; u = (s * h).sum(1) / a; q = np.cross(s, e1); w = q @ d / a; t = (e2 * q).sum(1) / a
        t = t[ok & (u >= -1e-4) & (w >= -1e-4) & (u + w <= 1.0001) & (t > .03)]
        if len(t): wall[v] = t.min()
    wall[P[:, 1] < look.get("under", .90)] = np.inf; room = np.where(np.isfinite(wall), wall, 9) - look.get("room", .024); soft = .82 * room; k = np.where(far > soft, (soft + (room - soft) * (1 - np.exp(-np.maximum(far - soft, 0) / np.maximum(room - soft, 1e-6)))) / far, 1.0); return k


@nb.njit(parallel=True, fastmath=True)
def seen(P, I, N):
    """每片從外面看不看得到：從三個角往外射一把光，全部被擋住就是藏在裡面（眼球背面、嘴巴深處、鬍子根）。"""
    out = np.zeros(len(I), nb.boolean); many = 160
    for f in nb.prange(len(I)):
        hits = 0
        for c in range(4):
            if out[f]: break
            w = (1 / 3, 1 / 3, 1 / 3) if c == 3 else ((.9, .05, .05), (.05, .9, .05), (.05, .05, .9))[c]
            ox, oy, oz = [w[0] * P[I[f, 0], k] + w[1] * P[I[f, 1], k] + w[2] * P[I[f, 2], k] + N[f, k] * 2e-4 for k in range(3)]
            for r in range(many):
                y = 1 - 2 * (r + .5) / many; q = np.sqrt(1 - y * y); a = r * 2.399963; dx, dy, dz = q * np.cos(a), y, q * np.sin(a)
                if dx * N[f, 0] + dy * N[f, 1] + dz * N[f, 2] < .04: continue
                free = True
                for t in range(len(I)):
                    if t == f: continue
                    A, B, C = I[t]; e1x, e1y, e1z = P[B, 0] - P[A, 0], P[B, 1] - P[A, 1], P[B, 2] - P[A, 2]; e2x, e2y, e2z = P[C, 0] - P[A, 0], P[C, 1] - P[A, 1], P[C, 2] - P[A, 2]
                    hx, hy, hz = dy * e2z - dz * e2y, dz * e2x - dx * e2z, dx * e2y - dy * e2x; d = e1x * hx + e1y * hy + e1z * hz
                    if abs(d) < 1e-14: continue
                    sx, sy, sz = ox - P[A, 0], oy - P[A, 1], oz - P[A, 2]; u = (sx * hx + sy * hy + sz * hz) / d
                    if u < 0 or u > 1: continue
                    gx, gy, gz = sy * e1z - sz * e1y, sz * e1x - sx * e1z, sx * e1y - sy * e1x; v = (dx * gx + dy * gy + dz * gz) / d
                    if v < 0 or u + v > 1: continue
                    if (e2x * gx + e2y * gy + e2z * gz) / d > 1e-6: free = False; break
                if free: hits += 1
                if hits > 2: out[f] = True; break
    return out


def trim(P, I, w, keep, many):
    """減面：臉與貼圖接縫以外，挑最平最短的邊一條一條收掉（點收到隔壁的點上，UV 不動）。"""
    single = np.bincount(w)[w] == 1; I = I.copy(); alive = np.ones(len(I), bool); at = [set() for _ in P]; edge = {}
    for f, t in enumerate(I):
        for k in range(3): at[t[k]].add(f); e = tuple(sorted((t[k], t[(k + 1) % 3]))); edge[e] = edge.get(e, 0) + 1
    rim = {v for e, c in edge.items() if c == 1 for v in e}; way = lambda t: np.cross(P[t[1]] - P[t[0]], P[t[2]] - P[t[0]])
    def cost(a, b):
        """a 收到 b：會翻面、會破洞的不收。"""
        if not single[a] or a in rim or any(keep[f] for f in at[a]): return None
        both = at[a] & at[b]; na, nb_ = {v for f in at[a] for v in I[f]}, {v for f in at[b] for v in I[f]}
        if len(both) != 2 or len(na & nb_) != 4: return None
        bend = 0
        for f in at[a] - both:
            n0, n1 = way(I[f]), way([b if v == a else v for v in I[f]]); k = n0 @ n1 / max(np.linalg.norm(n0) * np.linalg.norm(n1), 1e-14)
            if k < .6: return None
            bend = max(bend, 1 - k)
        return np.linalg.norm(P[a] - P[b]) * (bend + .02)
    heap = [(c, a, b) for e in edge for a, b in (e, e[::-1]) for c in [cost(a, b)] if c is not None]; heapq.heapify(heap); gone = 0
    while heap and gone < many:
        c, a, b = heapq.heappop(heap); now = cost(a, b) if at[a] and at[b] else None
        if now is None: continue
        if now > c * 1.001: heapq.heappush(heap, (now, a, b)); continue
        both = at[a] & at[b]
        for f in both:
            alive[f] = False
            for v in I[f]: at[v].discard(f)
        for f in list(at[a]): I[f][I[f] == a] = b; at[b].add(f)
        at[a] = set(); gone += 2
        for v in {v for f in at[b] for v in I[f]} - {b}:
            for x, y in ((b, v), (v, b)):
                k = cost(x, y)
                if k is not None: heapq.heappush(heap, (k, x, y))
    return I[alive]


def pack(boxes):
    """boxes：每塊的格子圖（已經留好邊）。大的先放，轉 0 或 90 度，靠左上角塞。塞不下回傳 None。"""
    G = ATLAS // CELL; full = np.zeros((G, G), bool); out = {}
    for k in sorted(range(len(boxes)), key=lambda k: (-boxes[k].sum(), k)):
        F = fft.rfft2(full.astype("f4"), (2 * G, 2 * G)); best = None
        for turn in (0, 1):
            m = np.rot90(boxes[k], turn); h, w = m.shape
            if h > G or w > G: continue
            hit = fft.irfft2(F * np.conj(fft.rfft2(m.astype("f4"), (2 * G, 2 * G))), (2 * G, 2 * G))[:G - h + 1, :G - w + 1] < .5
            if hit.any():
                y, x = np.nonzero(hit); i = np.argmin(np.maximum(y + h, x + w) * 1000 + y + x); s = max(y[i] + h, x[i] + w)
                if best is None or s < best[0]: best = (s, turn, y[i], x[i], m)
        if best is None: return None
        _, turn, y, x, m = best; full[y:y + m.shape[0], x:x + m.shape[1]] |= m; out[k] = (turn, y, x)
    return out


def inside(uv, size):
    """三角形蓋到的格子與重心座標；邊上多算半格。"""
    a, b, c = uv; lo, hi = np.floor(uv.min(0) - 1).astype(int), np.ceil(uv.max(0) + 1).astype(int); lo, hi = np.maximum(lo, 0), np.minimum(hi, size)
    x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1])); p = np.stack([x.ravel(), y.ravel()], 1); q = p + .5; d = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    if abs(d) < 1e-9 or not len(p): return p[:0], np.zeros((0, 3))
    v = ((q[:, 0] - a[0]) * (c[1] - a[1]) - (q[:, 1] - a[1]) * (c[0] - a[0])) / d; w = ((b[0] - a[0]) * (q[:, 1] - a[1]) - (b[1] - a[1]) * (q[:, 0] - a[0])) / d; W = np.stack([1 - v - w, v, w], 1)
    edge = .75 * np.array([np.linalg.norm(c - b), np.linalg.norm(a - c), np.linalg.norm(b - a)]) / abs(d); ok = (W >= -edge).all(1)
    return p[ok], W[ok]


def atlas(U, I, src, dense, face, gain, images):
    """重排 UV、重畫貼圖。src：每片用哪一張原圖；dense：每片在 3D 裡一單位要幾像素（相對值）；face：臉。"""
    n = len(U); isl = groups(I, n)[I[:, 0]]; ids, isl = np.unique(isl, return_inverse=True); size = np.array([images[s].shape[1::-1] for s in src], float); area = np.abs(np.cross(U[I[:, 1]] - U[I[:, 0]], U[I[:, 2]] - U[I[:, 0]])) / 2
    share = np.bincount(isl, area * face) / np.maximum(np.bincount(isl, area), 1e-12); big = share > .35; rate = np.array([np.median(dense[isl == k]) for k in range(len(ids))])   # 這塊的 UV 一單位在 3D 裡多長
    want = np.bincount(isl, area) * rate ** 2; ka = np.sqrt(FACE_PART * ATLAS ** 2 / want[big].sum())
    def lay(kb):
        boxes, shapes = [], []
        for k in range(len(ids)):
            T = I[isl == k]; vs = np.unique(T); s = rate[k] * (ka if big[k] else kb); lo = U[vs].min(0); shapes.append((vs, s, lo)); span = (U[vs].max(0) - lo) * s / CELL; g = np.zeros((int(span[1]) + 4, int(span[0]) + 4), bool)
            for t in T:
                p, _ = inside((U[t] - lo) * s / CELL + 1.5, 10 ** 6); p = p[(p[:, 0] < g.shape[1]) & (p[:, 1] < g.shape[0])]; g[p[:, 1], p[:, 0]] = True
            boxes.append(g)
        return boxes, shapes, pack(boxes)
    lo, hi, got = 0.0, ka, None
    for _ in range(8):
        kb = (lo + hi) / 2; r = lay(kb)
        if r[2] is None: hi = kb
        else: lo, got = kb, r
    boxes, shapes, at = got; new = np.zeros((n, 2))
    for k, (vs, s, low) in enumerate(shapes):
        turn, y, x = at[k]; q = (U[vs] - low) * s + 1.5 * CELL
        if turn: q = np.c_[q[:, 1], boxes[k].shape[1] * CELL - q[:, 0]]        # np.rot90 逆時針轉一次
        new[vs] = q + [x * CELL, y * CELL]
    out = np.zeros((ATLAS, ATLAS, 3)); done = np.full((ATLAS, ATLAS), -1.0)
    mips = [[im] for im in images]
    for m in mips:
        while min(m[-1].shape[:2]) > 64: a = m[-1]; m.append((a[::2, ::2] + a[1::2, ::2] + a[::2, 1::2] + a[1::2, 1::2]) / 4)
    for f, t in enumerate(I):
        p, W = inside(new[t], ATLAS)
        if not len(p): continue
        k = isl[f]; step = size[f].max() / shapes[k][1]; m = mips[src[f]][int(np.clip(np.floor(np.log2(max(step, 1)) + .35), 0, len(mips[src[f]]) - 1))]
        q = W.min(1); ok = q > done[p[:, 1], p[:, 0]]; p, W, q = p[ok], W[ok], q[ok]; done[p[:, 1], p[:, 0]] = q; out[p[:, 1], p[:, 0]] = sample(m, W @ U[t]) * (np.clip(W, 0, 1) @ gain[t])
    hole = distance_transform_edt(done < 0, return_distances=False, return_indices=True); out = out[hole[0], hole[1]]
    print("貼圖：臉 %.0f 見方，其他 %.0f%% 的臉那麼細，用掉 %.0f%%" % (np.sqrt((area * (rate ** 2 * big)[isl]).sum()) * ka, 100 * lo / ka, 100 * (done >= 0).mean()))
    return new / ATLAS, Image.fromarray((np.clip(screen(out), 0, 1) * 255 + .5).astype("u1"))


def swap(B, BI, body_img, H, HI, head_img, names, look, helmet):
    """回傳（身體的頂點資料, 三角形, 貼圖, 哪幾片是臉）。look 是角色表的 head 那一格。"""
    joints = len(names); BI, HI = BI.reshape(-1, 3), HI.reshape(-1, 3)
    # ---------- 身體：切掉頭 ----------
    W = np.zeros((len(B["POSITION"]), joints))
    for k in range(4): np.add.at(W, (np.arange(len(W)), B["JOINTS_0"][:, k].astype(int)), B["WEIGHTS_0"][:, k])
    V = np.c_[B["POSITION"], B["NORMAL"], B["TEXCOORD_0"], W].astype(float); V, T, up, first = slice_(V, BI, over(V[:, :3])); lab = groups(weld(V[:, :3])[T[up]], len(V)); top = T[up]
    lab = lab[weld(V[:, :3])[top[:, 0]]]; heavy = V[top][:, :, 8 + names.index("Head")].mean(1); gone = np.zeros(len(T), bool); gone[np.nonzero(up)[0]] = np.isin(lab, np.unique(lab[heavy > .8])); cutb = ring(V, T, gone, first); TB = T[~gone]
    # ---------- 新的頭：放到定位、切掉裙邊 ----------
    size, ahead, high, nod = look["place"]; a = np.radians(nod); R = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
    X = np.c_[(H["POSITION"] * size) @ R.T + [ahead, high, 0], H["NORMAL"] @ R.T, H["TEXCOORD_0"]].astype(float); X, S, up, firsth = slice_(X, HI, over(X[:, :3]) - GAP + 4 * np.maximum(X[:, 0] - THROAT[0] - .02, 0)); w = weld(X[:, :3]); low = S[~up]; lab = groups(w[low], len(X))[w[low[:, 0]]]
    back = X[low][:, :, 0].min(1) < BACK[0] + .03; gone = np.zeros(len(S), bool); gone[np.nonzero(~up)[0]] = np.isin(lab, np.unique(lab[back])); cuth = ring(X, S, gone, firsth); SH = S[~gone]
    c = unit(np.cross(X[S[:, 1], :3] - X[S[:, 0], :3], X[S[:, 2], :3] - X[S[:, 0], :3])); show = seen(X[:, :3].copy(), S.astype(np.int64), c)[~gone]; print("藏在裡面看不到的 %d 面拿掉" % (~show).sum()); SH = SH[show | np.isin(SH, cuth).any(1)]
    # ---------- 切口對齊 ----------
    mid = V[cutb, :3].mean(0); ab, ah = around(V[cutb], mid), around(X[cuth], X[cuth, :3].mean(0)); normal = unit(np.array([BACK[1] - THROAT[1], THROAT[0] - BACK[0], 0]))
    k = w[SH]; e = np.r_[k[:, :2], k[:, 1:], k[:, ::2]]; pos = np.zeros((w.max() + 1, 3)); pos[w] = X[:, :3]; g = coo_matrix((np.linalg.norm(pos[e[:, 0]] - pos[e[:, 1]], axis=1) + 1e-9, (e[:, 0], e[:, 1])), (len(pos),) * 2).tocsr()
    far = dijkstra(g, False, np.unique(w[cuth]), min_only=True)[w]; th = around(X, X[cuth, :3].mean(0)); goal = loop_of(ab, V[cutb, :3], th) + normal * GAP; here = loop_of(ah, X[cuth, :3], th)
    X[:, :3] += (goal - here) * (1 - ease(far / FIT))[:, None]
    raw = np.asarray(head_img, float) / 255; key = lambda c: np.linalg.norm(sample(raw, X[:, 6:8]) - np.array(c) / 255, axis=1); near = (g > 0).astype(float); near = near + near.T; count = np.maximum(np.asarray(near.sum(1)).ravel(), 1)
    fur = np.zeros(len(pos)); np.maximum.at(fur, w, (key(look["fur"]) < key(look["tone"][0][0])).astype(float))
    for _ in range(2): fur = .5 * fur + .5 * (near @ fur) / count
    fur = fur[w]                                                  # 1＝頭髮鬍子，0＝皮膚
    if "sweep" in look: start, k = look["sweep"]; X[:, 0] += k * np.maximum(np.abs(X[:, 2]) - start, 0) * ease((X[:, 0] + .07) / .05) * ease((.93 - X[:, 1]) / .03)
    if "bend" in look:
        ax, ay, deg = look["bend"]; long = max(ay - X[np.unique(SH), 1].min(), .02); k = np.radians(deg) * ease((ay - X[:, 1]) / long * 1.6) * ease((X[:, 0] - ax + .06) / .03) * ease((fur - .3) / .4); c, s = np.cos(k), np.sin(k)
        for a, b, o1, o2 in ((0, 1, ax, ay), (3, 4, 0, 0)): x, y = X[:, a] - o1, X[:, b] - o2; X[:, a], X[:, b] = o1 + c * x - s * y, o2 + s * x + c * y
    if "slim" in look: c = X[cuth, :3].mean(0) + normal * (over(X[:, :3]) - GAP)[:, None]; X[:, :3] += (c - X[:, :3]) * (look["slim"] * ease(far / .012) * (1 - ease((far - .03) / .04)) * (1 - ease(fur * 2)))[:, None]
    # ---------- 顏色 ----------
    im = [linear(np.asarray(body_img, float) / 255), tone(head_img, look)]
    smooth = lambda a, c: loop_of(np.linspace(-np.pi, np.pi, 128, False), gaussian_filter1d(loop_of(a, c, np.linspace(-np.pi, np.pi, 128, False)), 6, axis=0, mode="wrap"), np.linspace(-np.pi, np.pi, 128, False))
    turns = np.linspace(-np.pi, np.pi, 128, False); cb = smooth(ab, sample(im[0], V[cutb, 6:8])); own = np.maximum(sample(im[1], X[:, 6:8]), .004); wide = np.zeros(len(pos)); np.maximum.at(wide, w, fur); wide = np.maximum(wide, (near > 0) @ wide / count * 2)[w]
    gain = np.exp(np.log(np.clip(loop_of(turns, cb, th) / own, .25, 5)) * ((1 - ease(far / SHADE)) * (1 - ease((wide - .1) / .4)))[:, None]); im.append(np.repeat(cb[None], 16, 0))
    # ---------- 壓扁盔裡的頭髮 ----------
    if helmet is not None:
        want = squash(X[:, :3], look, helmet); print("盔裡壓扁 %d 點，最多壓到 %.2f 倍" % ((want < .999).sum(), want.min())); mid_ = np.array(look.get("core", (-.02, .90, 0))); m = np.ones(len(pos)); np.minimum.at(m, w, want)
        for _ in range(4): m = np.minimum(m, .5 * m + .5 * (near @ m) / count)
        X[:, :3] = mid_ + (X[:, :3] - mid_) * m[w][:, None]; use = np.unique(SH); wide = squash(X[use, :3], dict(look, under=-9, room=0), helmet); print("壓完還穿出盔殼的點 %d" % (wide < .97).sum())
    # ---------- 併起來：身體、頭、補的那圈皮 ----------
    ka, kb = cutb[np.argsort(ab)], cuth[np.argsort(ah)]; aa, bb = np.sort(ab), np.sort(ah); keep = lambda a: np.r_[True, np.diff(a) > 1e-4]; ka, aa = ka[keep(aa)], aa[keep(aa)]; kb, bb = kb[keep(bb)], bb[keep(bb)]
    ka, aa, kb, bb = np.r_[ka, ka[0]], np.r_[aa, aa[0] + 2 * np.pi], np.r_[kb, kb[0]], np.r_[bb, bb[0] + 2 * np.pi]
    wh = loop_of(ab, V[cutb, 8:], th); own = np.eye(joints)[names.index("Head")]; k = ease(far / STIFF)[:, None]; wh = wh * (1 - k) + own * k
    na, nb, nv, nx = len(ka), len(kb), len(V), len(X); u = lambda a: np.clip((a + np.pi) / (2 * np.pi), 0, 1.03) * .97
    P = np.r_[V[:, :3], X[:, :3], V[ka, :3], X[kb, :3]]; N = np.r_[V[:, 3:6], X[:, 3:6], V[ka, 3:6], X[kb, 3:6]]; U = np.r_[V[:, 6:8], X[:, 6:8], np.c_[u(aa), np.full(na, .2)], np.c_[u(bb), np.full(nb, .8)]]; Wt = np.r_[V[:, 8:], wh, V[ka, 8:], wh[kb]]
    G = np.r_[np.ones((nv, 3)), gain, np.ones((na + nb, 3))]; z, i, j = [], 0, 0
    while i < na - 1 or j < nb - 1:
        a, b = nv + nx + i, nv + nx + na + j
        if j == nb - 1 or (i < na - 1 and aa[i + 1] <= bb[j + 1]): z.append((a, b, a + 1)); i += 1
        else: z.append((a, b, b + 1)); j += 1
    inface = lambda M: (M[:, 0] > look["face"][0]) & (np.abs(M[:, 2]) < look["face"][1]) & (M[:, 1] > look["face"][2]) & (M[:, 1] < look["face"][3])
    if "trim" in look: SH = trim(X[:, :3], SH, w, inface(X[SH, :3].mean(1)) | np.isin(SH, cuth).any(1), look["trim"])
    I = np.r_[TB, SH + nv, z]; src = np.r_[np.zeros(len(TB), int), np.ones(len(SH), int), np.full(len(z), 2)]
    # 脖子附近的法線重算，接縫才不會有一條線。
    w = weld(P); c = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]); s = np.zeros((w.max() + 1, 3))
    if (c[src == 2] * (P[I[src == 2]].mean(1) - mid)).sum() < 0: I[src == 2] = I[src == 2][:, ::-1]; c[src == 2] *= -1
    for k in range(3): np.add.at(s, w[I[:, k]], c)
    near = np.r_[np.zeros(nv), 1 - ease(far / FIT), np.ones(na + nb)]; near[np.isin(w, w[cutb])] = 1; N = unit(N * (1 - near)[:, None] + unit(s[w]) * near[:, None])
    # ---------- 哪裡是臉、貼圖 ----------
    face = (src == 1) & inface(P[I].mean(1))
    au = np.abs(np.cross(U[I[:, 1]] - U[I[:, 0]], U[I[:, 2]] - U[I[:, 0]])); a3 = np.linalg.norm(c, axis=1); dense = np.zeros(len(I))
    for k, more in ((0, 1.0), (1, look.get("hair_fine", 1.5)), (2, 1.0)): m = src == k; dense[m] = np.sqrt(a3[m].sum() / au[m].sum()) * more
    dense[src == 1] = np.where(face[src == 1], dense[src == 1] / look.get("hair_fine", 1.5), dense[src == 1])
    U, img = atlas(U, I, src, dense, face, G, im); used, I = np.unique(I, return_inverse=True); I = I.reshape(-1, 3)
    top = np.argsort(-Wt[used], 1, kind="stable")[:, :4]; ww = np.take_along_axis(Wt[used], top, 1); ww /= ww.sum(1, keepdims=True)
    print("頭 %d 面，身體 %d 面，補的皮 %d 面，臉（不描邊）%d 面" % (len(SH), len(TB), len(z), face.sum()))
    return dict(POSITION=P[used].astype("<f4"), NORMAL=N[used].astype("<f4"), TEXCOORD_0=U[used].astype("<f4"), JOINTS_0=top, WEIGHTS_0=ww.astype("<f4")), I, img, face
