"""羅馬第二版的場地外形：橢圓。圓周角 deg 沿牆面等長切（0＝靠鏡頭、90＝右、180＝遠側），d＝離牆往外幾公尺。
面積跟直徑 28 的圓一樣（616 平方公尺），長寬比 1.65 接近真的羅馬競技場。"""
import numpy as np

A, B = 18.0, 10.9                                                    # 橫的半徑、直的半徑（公尺）
_t = np.linspace(0, 2 * np.pi, 20001)
_p = np.stack([A * np.sin(_t), -B * np.cos(_t)], 1)
_s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(_p, axis=0).T))])
R = _s[-1] / (2 * np.pi)                                             # 周長換算的半徑，零件的寬度靠它換成角度


def edge(deg):
    """牆內緣的點與往外的法線（Blender 座標的 x、y）"""
    t = np.interp(np.asarray(deg, float) % 360 / 360 * _s[-1], _s, _t)
    n = np.stack([np.sin(t) / A, -np.cos(t) / B], -1)
    return np.stack([A * np.sin(t), -B * np.cos(t)], -1), n / np.linalg.norm(n, axis=-1, keepdims=True)


def polar(r, deg, z=0.0):
    """r 大於 1：離牆 r-R 的點；r＝1：單位法線"""
    p, n = edge(deg)
    q = n * r if r <= 1 else p + n * (r - R)
    return np.array((q[0], q[1], z))


def yaw(deg):
    n = edge(deg)[1]
    return float(np.degrees(np.arctan2(n[0], -n[1])))
