"""素體的頭頂太平滑，帽子飛掉以後遠看像光頭：照頭的形狀在貼圖上畫一束一束的頭髮。只動頭髮的顏色，模型不變。
做法：頭頂的每個貼圖點換算回頭上的位置，量它離髮旋多遠、在髮旋的哪個方向；一層一層的髮束，尖端有深色邊、根部亮。鬍子、眉毛不動。"""
import numpy as np
import face as facing
from rig import unit
Y, Z = np.array([0, 1., 0]), np.array([0, 0, 1.])


def locks(tex, t, whorl, color, low, brow, is_hair, many=11, layer=.42, zig=.30, deep=.50, messy=0.):
    """whorl：髮旋從頭中心看過去的方向。color：(暗, 亮) 兩個髮色，0～1。low：這個高度（公尺）以上才算頭頂。brow：臉正面這個高度以下是眉毛，不動。
    is_hair(rgb) 回傳 0～1，多像頭髮。many：一圈幾束。layer：一層多長（弧度）。zig：尖端多尖。deep：深色邊多深（0～1）。messy：多亂（0～1）。"""
    n = tex.shape[0]; out = tex.copy(); done = np.zeros((n, n), bool); near = np.zeros((n, n)); P = t.P; F = t.I[(t.W["head"][t.I].min(1) > .6) & (t.b.W[:, t.b.id["Eye"]][t.I].max(1) < .5) & (P[t.I][:, :, 1].max(1) > low)]
    top = P[F].reshape(-1, 3); mid = np.array([0, (low + top[:, 1].max()) / 2, (top[:, 2].min() + top[:, 2].max()) / 2]); w = unit(np.array(whorl, float)); a = unit(np.cross(w, [1., 0, 0])); b = np.cross(w, a); k = is_hair(tex); dark, light = np.array(color[0]), np.array(color[1])
    tri = lambda x: np.abs((x % 1) * 2 - 1)                                          # 0～1 的三角波
    for f in F:
        uv = t.b.UV[f] * n - .5; lo = np.maximum(np.floor(uv.min(0)).astype(int) - 2, 0); hi = np.minimum(np.ceil(uv.max(0)).astype(int) + 3, n); gx, gy = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1])); M = np.c_[uv, np.ones(3)].T
        if abs(np.linalg.det(M)) < 1e-6 or not gx.size: continue
        c = np.stack([gx, gy, np.ones_like(gx)], -1) @ np.linalg.inv(M).T; inside = c.min(-1) > -.02; on = (inside | (c.min(-1) > -.6)) & ~done[gy, gx]; p = c @ P[f]; d = unit(p - mid)
        far = np.arccos(np.clip(d @ w, -1, 1)); turn = np.arctan2(d @ b, d @ a) / (2 * np.pi); q = 2 * np.pi * turn
        far = far + messy * (.16 * np.sin(q * 2 + 1) + .13 * np.sin(q * 5 + 2.3) + .07 * np.sin(q * 9)); turn = turn + messy * (.10 * far + .030 * np.sin(far * 6 + q) + .022 * np.sin(q * 4 + .7))      # 整圈往一邊旋、長短不齊，才不像毛線帽
        g = far / layer + tri(turn * many) * zig; row = np.floor(g); g2 = far / layer + tri(turn * many + .5 * (row % 2)) * zig; u = g2 - np.floor(g2)     # 隔層錯開半束
        fine = .5 + .5 * np.cos(2 * np.pi * (turn * many * 3 + .25 * np.sin(far * 9)))
        lit = 1 - .70 * u + .35 * (fine - .5); edge = facing.ease(.72, .92, u) * deep; col = dark + (light - dark) * np.clip(lit, 0, 1)[..., None]; col = col * (1 - edge)[..., None]
        keep = k[gy, gx] * facing.ease(low, low + .06, p[..., 1]) * np.where(p[..., 2] > .10, facing.ease(brow, brow + .03, p[..., 1]), 1)
        mix = out[gy, gx] + (col - out[gy, gx]) * keep[..., None]; out[gy[on], gx[on]] = mix[on]; done[gy[inside], gx[inside]] = True
    return out


def net(tex, t):
    """網手：橄欖金的頭髮，跟鬍子同色系、偏黃一點，才不會像綠色的球。"""
    r, g, b = np.moveaxis(tex, -1, 0); return locks(tex, t, (0, .8, -.6), ((.30, .25, .09), (.62, .54, .21)), 1.62, 1.87, lambda _: facing.ease(-.08, -.03, g - r * .93) * facing.ease(.06, .12, g - b), many=7, layer=.62, zig=.55, deep=.36, messy=1.)


def spin(tex, t):
    """陀螺：跟辮子同色的黑褐髮，從額頭往頭頂的辮子根梳過去。"""
    top, low = tex.max(-1), tex.min(-1); return locks(tex, t, (0, .95, -.3), ((.06, .035, .03), (.27, .18, .15)), 1.60, 1.88, lambda _: (1 - facing.ease(.24, .36, (top - low) / np.maximum(top, .01))) * (1 - facing.ease(.45, .60, top)), many=14, layer=9., zig=0., deep=0.)
