"""把規矩量成數字：每段長度、循環頭尾接不接得上、腳底最低點、打到那一刻劍尖差多少、跑步腳滑多少、左手有沒有離開劍柄。"""
import os, sys, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from rig import Rig, logv; from exaggerate import LOOP, Maker
FOES = HERE + "/../../../assets/foes/"; HIT = dict(leap_slam=3, attack_1=6, attack_2=6, attack_3=10)
plain = Rig.__new__(Rig); import json, struct
b = open(HERE + "/../../../assets/gladiator/gladiator.glb", "rb").read(); n = struct.unpack_from("<I", b, 12)[0]; hips = next(x for x in json.loads(b[20:20 + n])["nodes"] if x["name"] == "hips")["translation"]
all_ = {"現在": Rig(FOES + "hero_v2.glb")}; all_.update({v: Rig(HERE + "/../hero_v2_%s.glb" % v) for v in ("大一點", "很誇張")}); C = {v: r.clips() for v, r in all_.items()}
speed = 5.5 * all_["現在"].rest["hips"][1][1] / np.linalg.norm(hips); print("遊戲裡跑步動作 1 倍速＝地面每秒 %.2f 公尺" % speed)
gap = lambda a, b: (max(np.degrees(np.linalg.norm(logv(a[k][0].T @ b[k][0]))) for k in a), max(np.linalg.norm(a[k][1] - b[k][1]) for k in a) * 100)
for v, r in all_.items():
    M = Maker(r); print("\n== %s ==" % v)
    for c, (t, P) in C[v].items():
        t0, P0 = C["現在"][c]; assert len(t) == len(t0) and abs(t - t0).max() < 1e-6, c
        low = np.array([r.low(p) for p in P]); low0 = np.array([all_["現在"].low(p) for p in P0]); s = "%-10s %.3f 秒 %2d 格｜最低點 %+.1f 公分（現在 %+.1f）｜離地最多差 %+.1f" % (c, t[-1], len(t), low.min() * 100, low0.min() * 100, (low - low0).max() * 100)
        if c in LOOP: s += "｜頭尾差 %.2f 度 %.2f 公分" % gap(P[0], P[-1])
        else: s += "｜結尾跟待機第一格差 %.1f 度" % gap(P[-1], C[v]["idle"][1][0])[0] if c not in ("death", "leap_start") else ""
        if c in HIT: k = HIT[c]; s += "｜第 %.3f 秒劍尖差 %.2f 公分" % (t[k], np.linalg.norm(r.sword(P[k])[1] - all_["現在"].sword(P0[k])[1]) * 100)
        if c not in ("death", "victory"): s += "｜兩手距離最多差 %.1f 公分" % (max(abs(np.linalg.norm(p["handslot.l"][1] - p["handslot.r"][1]) - np.linalg.norm(q["handslot.l"][1] - q["handslot.r"][1])) for p, q in zip(P, P0)) * 100)
        print(s)
    print("接續：起跳尾→空中頭 %.1f 度 %.1f 公分；空中尾→砸地頭 %.1f 度 %.1f 公分" % (*gap(C[v]["leap_start"][1][-1], C[v]["leap_air"][1][0]), *gap(C[v]["leap_air"][1][-1], C[v]["leap_slam"][1][0])))
    P = C[v]["run"][1]; got = []; reach = []
    for s in (".l", ".r"):
        z = np.array([p["toes" + s][1][2] for p in P]); down = np.array([M.part_low("Body", p, M.sole[s]) < .01 for p in P]); reach.append(z.max() - z.min()); got += [-(z[k+1] - z[k]) * 30 for k in range(20) if down[k] and down[k+1]]
    print("跑步：腳前後跨 %.0f 公分；踩地時腳往後每秒 %.2f 公尺，跟地面差 %.0f%%（越小越不滑）；踩地 %d 格" % (np.mean(reach) * 100, np.mean(got), (1 - np.mean(got) / speed) * 100, len(got)))
    P = C[v]["leap_start"][1]; print("起跳：髖部最低 %.0f 公分；砸地髖部最低 %.0f 公分；劍尖走的路：砸地 %.1f 公尺、橫斬 %.1f、反手 %.1f、直劈 %.1f" % (min(p["hips"][1][1] for p in P) * 100, min(p["hips"][1][1] for p in C[v]["leap_slam"][1]) * 100, *[sum(np.linalg.norm(r.sword(a)[1] - r.sword(b)[1]) for a, b in zip(C[v][c][1][:k + 4], C[v][c][1][1:k + 5])) for c, k in (("leap_slam", 0), ("attack_1", 6), ("attack_2", 6), ("attack_3", 7))]))
