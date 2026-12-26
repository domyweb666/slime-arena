"""把貼圖抹成一筆一筆的色塊（Kuwahara）：邊緣留著，雜點抹掉。輸出到 tex/。"""
import cv2, numpy as np, os
R = "../../assets/"
def rd(p): return cv2.imdecode(np.fromfile(R + p, np.uint8), cv2.IMREAD_UNCHANGED)
def kuwahara(img, r, wrap):
    """八個扇形、圓的筆刷，不會留下方格。"""
    pad = r * 2 + 2
    src = cv2.copyMakeBorder(img, pad, pad, pad, pad, cv2.BORDER_WRAP if wrap else cv2.BORDER_REPLICATE).astype(np.float32)
    guide = cv2.cvtColor(src[..., :3], cv2.COLOR_BGR2GRAY)
    y, x = np.mgrid[-r:r + 1, -r:r + 1].astype(np.float32)
    dist = np.hypot(x, y); ang = np.arctan2(y, x)
    total = 0; out = 0
    for i in range(8):
        d = np.abs((ang - i * np.pi / 4 + np.pi) % (2 * np.pi) - np.pi)
        k = np.exp(-(d / 0.42) ** 2) * np.exp(-(dist / (r * 0.62)) ** 2) * (dist <= r)
        k[r, r] = 1; k = (k / k.sum()).astype(np.float32)
        m = cv2.filter2D(guide, -1, k); var = np.maximum(cv2.filter2D(guide * guide, -1, k) - m * m, 0)
        w = 1.0 / (1.0 + var) ** 4
        out = out + cv2.filter2D(src, -1, k) * w[..., None]; total = total + w
    return (out / total[..., None])[pad:-pad, pad:-pad]
def wr(name, img):
    cv2.imencode(".png", np.clip(img, 0, 255).astype(np.uint8))[1].tofile("tex/" + name + ".png")
def flat(img, k):
    """收成 k 個顏色（漫畫、壁畫用）。"""
    lab = cv2.cvtColor(np.clip(img[..., :3], 0, 255).astype(np.uint8), cv2.COLOR_BGR2LAB).reshape(-1, 3).astype(np.float32)
    cv2.setRNGSeed(3)
    pick = lab[np.random.default_rng(3).integers(0, len(lab), 40000)]
    _, _, c = cv2.kmeans(pick, k, None, (3, 30, .5), 3, cv2.KMEANS_PP_CENTERS)
    idx = np.argmin(((lab[:, None] - c[None]) ** 2).sum(-1), 1) if len(lab) < 1100000 else np.concatenate([np.argmin(((p[:, None] - c[None]) ** 2).sum(-1), 1) for p in np.array_split(lab, 8)])
    return cv2.cvtColor(c[idx].reshape(img.shape[0], img.shape[1], 3).astype(np.uint8), cv2.COLOR_LAB2BGR)
os.makedirs("tex", exist_ok=True)
for n, p, r, wrap in [("dirt", "arena/style2/dirt.png", 22, 1), ("grass", "arena/style2/grass.png", 13, 1), ("atlas", "arena/style2/atlas.png", 9, 0),
                      ("hero", "gladiator/gladiator_base.png", 6, 0), ("elite", "gladiator/elite/elite_base.png", 6, 0)]:
    img = rd(p); a = kuwahara(kuwahara(img, r, wrap), max(r // 2, 2), wrap)
    wr(n, a)
    b = kuwahara(a, r, wrap) if n in ("dirt", "grass") else kuwahara(a, r, wrap)
    f = flat(b, {"dirt": 3, "grass": 4}.get(n, 14)).astype(np.float32)
    if img.shape[2] == 4: f = np.dstack([f, b[..., 3]])
    wr(n + "_flat", f); print(n, img.shape)
