"""不開 Godot 的預覽：照遊戲的著色程式（gladiator_team.gdshader、hero_light.gdshaderinc）算光、外圈描黑邊。"""
import cv2, numba as nb, numpy as np

@nb.njit(cache=True)
def raster(p, a, who, zb, buf, on):
    H, W = zb.shape
    for t in range(len(p)):
        x0, y0, x1, y1, x2, y2 = p[t, 0, 0], p[t, 0, 1], p[t, 1, 0], p[t, 1, 1], p[t, 2, 0], p[t, 2, 1]; d = (x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(d) < 1e-9: continue
        for y in range(max(0, int(min(y0, y1, y2))), min(H, int(max(y0, y1, y2))+2)):
            for x in range(max(0, int(min(x0, x1, x2))), min(W, int(max(x0, x1, x2))+2)):
                l1 = ((x-x0)*(y2-y0)-(x2-x0)*(y-y0))/d; l2 = ((x1-x0)*(y-y0)-(x-x0)*(y1-y0))/d; l0 = 1-l1-l2
                if l0 < 0 or l1 < 0 or l2 < 0: continue
                z = l0*p[t, 0, 2]+l1*p[t, 1, 2]+l2*p[t, 2, 2]
                if z > zb[y, x]: zb[y, x] = z; buf[y, x] = l0*a[t, 0]+l1*a[t, 1]+l2*a[t, 2]; on[y, x] = who

lin = lambda c: np.where(c <= .04045, c/12.92, ((c+.055)/1.055)**2.4); srgb = lambda c: np.where(c <= .0031308, c*12.92, 1.055*np.clip(c, 0, None)**(1/2.4)-.055)
ss = lambda a, b, x: (lambda t: t*t*(3-2*t))(np.clip((x-a)/(b-a), 0, 1))
SUN = np.array([-.55, .79, -.27])

def hero(a, gloss, n, v):
    g = (a@[.299, .587, .114])[..., None]; a = np.clip(g+(a-g)*1.12, 0, None)*1.26; up = (n[..., 1]*.5+.5)[..., None]; key = ss(.08, .92, np.clip(n@SUN*.62+.38, 0, 1))[..., None]
    lit = a*(np.array([.26, .21, .27])+np.array([.16, .29, .45])*up+np.array([1.22, 1.03, .74])*key+np.array([.16, .11, .09])*np.clip(n[..., 2]*.8+.2, 0, 1)[..., None]); f = 1-np.clip(n@v, 0, 1)
    lit += (a*.7+.18)*np.array([1, .88, .62])*(f**3*np.clip(n@SUN+.35, 0, 1))[..., None]*.95; h = SUN+v; h = h/np.linalg.norm(h)
    lit += gloss[..., None]*(np.array([1, .95, .8])*(np.clip(n@h, 0, 1)**22)[..., None]*.6+a*[.05, .1, .18]); lit = lit/(1+.22*lit)
    return lit+(a*.62+.16)*np.array([1, .86, .58])*(ss(.5, .72, f)*ss(-.25, .35, n@SUN))[..., None]*.85

def face(a, n, v):
    top, low, g = a.max(-1), a.min(-1), a@[.299, .587, .114]; white = ((1-ss(.18, .34, (top-low)/np.maximum(top, .001)))*ss(.16, .34, g))[..., None]; dark = (1-ss(.03, .13, g))[..., None]
    skin = a*(.70+.58*ss(.10, .42, g))[..., None]; paint = skin+(np.array([1.02, 1.12, 1.22])-skin)*white; paint = paint+(a*.3-paint)*dark; even = paint*[1.58, 1.38, 1.24]; even = even/(1+.22*even)
    return hero(paint, np.zeros(paint.shape[:2]), n, v)*.35+even*.65

def shot(parts, tex, az, el, mid, high, size, team=(1, 1, 1), wide=None, sand=True):
    """parts：[(P, N, U, C, I, 要不要描邊)]，遊戲座標。tex：0～1 的貼圖。high：畫面裝幾公尺高。sand：沙地（y=0 以下）蓋住。"""
    az, el = np.radians(az), np.radians(el); v = np.array([np.sin(az)*np.cos(el), np.sin(el), np.cos(az)*np.cos(el)]); r = np.array([np.cos(az), 0, -np.sin(az)]); u = np.cross(v, r)
    H = size*2; W = int(H*(wide or 1)); k = H/high; zb = np.full((H, W), -1e9); buf = np.zeros((H, W, 9)); on = np.full((H, W), -1)
    for i, (P, N, U, C, I, _) in enumerate(parts): q = P[I]-mid; p = np.stack([W/2+q@r*k, H/2-q@u*k, q@v], -1); raster(p, np.c_[N, U, C][I], i, zb, buf, on)
    if sand and el > .1:                                       # 沙地：比地面低的看不到
        x = (np.arange(W)-W/2)/k; y = (H/2-np.arange(H))/k; depth = (0-mid[1]-y[:, None]*u[1])/v[1]*np.ones(W); hide = zb < depth; zb[hide] = -1e9
    hit = zb > -1e8; n = buf[..., :3]; n = n/np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6); s = tex.shape[0]; uv = buf[..., 3:5]; pix = lambda i: (np.clip(uv[..., i], 0, 1)*s-.5).astype(np.float32)
    tx = lin(cv2.remap(tex.astype(np.float32), pix(0), pix(1), cv2.INTER_LINEAR)); vc = buf[..., 5:]; plain = uv[..., 0] < -.5; al = vc[..., 3]; up = n[..., 1]*.5+.5
    base = np.where(plain[..., None], vc[..., :3]*(.34+.32*ss(.15, .95, up))[..., None], tx); base = np.where((plain & (al < .25))[..., None], base*lin(np.array(team)), base); lit = hero(base, (plain & (al > .25) & (al < .75))*1.0, n, v)
    f = np.where(plain, 0, np.clip(1-vc[..., 0]/.98, 0, 1))[..., None]; lit = lit+(face(tx, n, v)-lit)*f; lit = np.where((plain & (al > .78) & (al < .92))[..., None], vc[..., :3], lit)
    img = np.where(hit[..., None], srgb(np.clip(lit, 0, 1)), [.80, .66, .46]).astype(np.float32); w = max(1, int(round(H*.0025)))
    line = np.array([bool(p[5]) for p in parts]+[False])[on]; zz = np.where(hit, zb, -9).astype(np.float32); kern = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2*w+1,)*2); far = cv2.dilate(np.where(line, zz, -9).astype(np.float32), kern); img[(far-zz) > .05] = (.10, .06, .05)
    return cv2.resize(img, (W//2, size), interpolation=cv2.INTER_AREA)
