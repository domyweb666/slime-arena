# 快速預覽：照遊戲的 hero_light 算光、外圈描黑邊，不用開 Godot。python view.py 出圖.png 名字…（每人正面、斜側、側面、背面、俯角小圖）
import json, struct, io, sys, os
import numpy as np, cv2, numba as nb
from PIL import Image
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
def load(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20+n]); buf = b[28+n:]; out = {}
    def view(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(buf, {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]], a["count"]*c, v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(-1, c)
    im = None
    if "images" in j: v = j["bufferViews"][j["images"][0]["bufferView"]]; im = np.asarray(Image.open(io.BytesIO(buf[v["byteOffset"]:v["byteOffset"]+v["byteLength"]])).convert("RGB")).astype(float)/255
    for m in j["meshes"]:
        p = m["primitives"][0]; a = p["attributes"]; f = view(p["indices"]).reshape(-1, 3).astype(int)
        out[m["name"]] = dict(P=view(a["POSITION"]).astype(float), N=view(a["NORMAL"]).astype(float), UV=view(a["TEXCOORD_0"]).astype(float), C=view(a["COLOR_0"]).astype(float) if "COLOR_0" in a else None, I=f, tex=im)
    return out
@nb.njit(cache=True)
def raster(p, a, zb, buf):
    H, W = zb.shape
    for t in range(len(p)):
        x0, y0, x1, y1, x2, y2 = p[t, 0, 0], p[t, 0, 1], p[t, 1, 0], p[t, 1, 1], p[t, 2, 0], p[t, 2, 1]; d = (x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(d) < 1e-9: continue
        for y in range(max(0, int(min(y0, y1, y2))), min(H, int(max(y0, y1, y2))+2)):
            for x in range(max(0, int(min(x0, x1, x2))), min(W, int(max(x0, x1, x2))+2)):
                l1 = ((x-x0)*(y2-y0)-(x2-x0)*(y-y0))/d; l2 = ((x1-x0)*(y-y0)-(x-x0)*(y1-y0))/d; l0 = 1-l1-l2
                if l0 < 0 or l1 < 0 or l2 < 0: continue
                z = l0*p[t, 0, 2]+l1*p[t, 1, 2]+l2*p[t, 2, 2]
                if z > zb[y, x]: zb[y, x] = z; buf[y, x] = l0*a[t, 0]+l1*a[t, 1]+l2*a[t, 2]
lin = lambda c: np.where(c <= .04045, c/12.92, ((c+.055)/1.055)**2.4); srgb = lambda c: np.where(c <= .0031308, c*12.92, 1.055*np.clip(c, 0, None)**(1/2.4)-.055)
ss = lambda a, b, x: (lambda t: t*t*(3-2*t))(np.clip((x-a)/(b-a), 0, 1))
def shot(parts, az, el, mid, high, size, team, lift=0):
    """parts：遊戲方向（+X 左手邊、Y 上、+Z 正面）的三角形。"""
    az, el = np.radians(az), np.radians(el); v = np.array([np.sin(az)*np.cos(el), np.sin(el), np.cos(az)*np.cos(el)]); r = np.array([np.cos(az), 0, -np.sin(az)]); u = np.cross(v, r)
    k = size*2/high; H = size*2; zb = np.full((H, H), -1e9); buf = np.zeros((H, H, 9))
    for m in parts:
        q = m["P"][m["I"]]-mid; p = np.stack([H/2+q@r*k, H/2-q@u*k, q@v], -1); c = m["C"] if m["C"] is not None else np.zeros((len(m["P"]), 4))
        raster(p, np.c_[m["N"], m["UV"], c][m["I"]], zb, buf)
        if m["tex"] is not None: T = m["tex"]
    hit = zb > -1e8; n = buf[..., :3]; n = n/np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6); n = np.where((n@v)[..., None] < 0, -n, n) if False else n
    s = T.shape[0]; uv = buf[..., 3:5]; tx = lin(cv2.remap(T.astype(np.float32), (np.clip(uv[..., 0], 0, 1)*s-.5).astype(np.float32), (np.clip(uv[..., 1], 0, 1)*s-.5).astype(np.float32), cv2.INTER_LINEAR))
    vc = buf[..., 5:]; plain = uv[..., 0] < -.5; up = n[..., 1]*.5+.5; base = np.where(plain[..., None], vc[..., :3]*(.34+.32*ss(.15, .95, up))[..., None], tx); al = vc[..., 3]
    tm = plain & (al < .25); gloss = (plain & (al > .25) & (al < .75))*1.0; alb = np.where(tm[..., None], base*lin(np.array(team)), base)
    SUN = np.array([-.55, .79, -.27]); g = (alb@[.299, .587, .114])[..., None]; alb = np.clip(g+(alb-g)*1.12, 0, None)*1.26
    key = ss(.08, .92, np.clip(n@SUN*.62+.38, 0, 1))[..., None]; sky = np.array([.26, .21, .27])+(np.array([.42, .50, .72])-[.26, .21, .27])*up[..., None]; fr = np.clip(n[..., 2]*.8+.2, 0, 1)[..., None]
    lit = alb*(sky+np.array([1.22, 1.03, .74])*key+np.array([.16, .11, .09])*fr); f = 1-np.clip(n@v, 0, 1); rim = (f**3*np.clip(n@SUN+.35, 0, 1))[..., None]
    lit += (alb*.7+.18)*np.array([1, .88, .62])*rim*.95; h = SUN+v; h /= np.linalg.norm(h); lit += gloss[..., None]*(np.array([1, .95, .8])*(np.clip(n@h, 0, 1)**22)[..., None]*.6+alb*[.05, .1, .18])
    lit = lit/(1+.22*lit); lit += (alb*.62+.16)*np.array([1, .86, .58])*(ss(.5, .72, f)*ss(-.25, .35, n@SUN))[..., None]*.85
    img = np.where(hit[..., None], srgb(np.clip(lit, 0, 1)), [.80, .66, .46]).astype(np.float32); w = max(2, int(H*.004))
    zz = np.where(hit, zb, -9).astype(np.float32); far = cv2.dilate(zz, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2*w+1,)*2)); img[(far-zz) > .035] = (.09, .06, .07)
    return cv2.resize(img, (size, size), interpolation=cv2.INTER_AREA)
if __name__ == "__main__":
    CAST = json.load(open(D+"/角色頭表.json", encoding="utf8"))
    helm = "--helm" in sys.argv; who = [a for a in sys.argv[2:] if a[0] != "-"]; rows = []; hair = load(D+"/頭部零件.glb") if os.path.exists(D+"/頭部零件.glb") else {}; gear = load(D+"/../裝備系統樣張-1228/裝備.glb")
    for w in who:
        m = load(D+"/素體_%s.glb" % w if w != "主角" else D+"/../裝備系統樣張-1228/素體.glb")["Mesh_0"]; t = lambda q: np.c_[-q[:, 2], q[:, 1], q[:, 0]]; m["P"], m["N"] = t(m["P"]), t(m["N"]); parts = [m]
        c = CAST[w]; parts += [hair[n] for n in c["頭零件"] if n in hair]
        if helm:
            f = [c[k] for k in ("盔上移", "盔放寬", "盔放高", "盔往前")]
            for n in c["盔"]: g = dict(gear[n]); s = np.array([f[1], f[2], f[1]]); g["P"] = (g["P"]-[0, .9, 0])*s+[0, .9+f[0], f[3]]; parts.append(g)
        mid = np.array([0, .88 if not helm else .92, 0]); hi = .42 if not helm else .60
        rows.append(np.hstack([shot(parts, a, e, mid, hi, 520, c["隊伍色"]) for a, e in ((0, 5), (38, 18), (90, 5), (180, 25))]+[cv2.copyMakeBorder(shot(parts, 0, 22, np.array([0, .85, 0]), .8, 110, c["隊伍色"]), 0, 410, 0, 0, cv2.BORDER_CONSTANT)]))
    Image.fromarray((np.vstack(rows)*255).astype(np.uint8)).save(sys.argv[1])
