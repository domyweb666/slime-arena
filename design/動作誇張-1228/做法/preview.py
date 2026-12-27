"""不開 Godot 的快速預覽。python preview.py 出圖.png 動作 [--az=25] [--el=42] [--n=8] [--in=a.glb,b.glb] [--fps]：一列一個模型、由左到右時間。"""
import sys, os
import numpy as np, cv2
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "../../.."); sys.path[:0] = [HERE, os.path.join(HERE, "../../頭部樣張-1228/做法")]
from rig import Rig; import view
TEX = np.asarray(Image.open(ROOT + "/assets/foes/body_base.png").convert("RGB")).astype(float) / 255
def tile(rig, pose, az, el, size=250, high=3.1, mid=(0, 1.15, 0), move=(0, 0, 0)):
    parts = [dict(P=rig.skin(n, pose) + move, N=rig.skin(n, pose, "NORMAL"), UV=m["TEXCOORD_0"].astype(float), C=(m["COLOR_0"].astype(float) if n != "Body" else np.where(m["TEXCOORD_0"][:, :1] < -.5, m["COLOR_0"], 0).astype(float)), I=m["I"], tex=TEX if n == "Body" else None) for n, m in rig.meshes.items()]
    parts.sort(key=lambda p: p["tex"] is None)
    im = view.shot(parts, az, el, np.array(mid), high, size, (.16, .45, .95)); im = (im * 255).astype(np.uint8).copy()
    # 地面線：腳站在 y=0 的地方，前後各一條
    e = np.radians(el); a = np.radians(az); k = size / high; u = np.cross([np.sin(a)*np.cos(e), np.sin(e), np.cos(a)*np.cos(e)], [np.cos(a), 0, -np.sin(a)]); r = np.array([np.cos(a), 0, -np.sin(a)])
    P = lambda p: (int(size/2 + (np.array(p) - mid) @ r * k), int(size/2 - (np.array(p) - mid) @ u * k))
    if el < 15: cv2.line(im, (0, P((0, 0, 0))[1]), (size, P((0, 0, 0))[1]), (200, 60, 60), 1)
    return im
if __name__ == "__main__":
    opt = dict(a[2:].split("=") for a in sys.argv if a.startswith("--") and "=" in a); clip = sys.argv[2]; n = int(opt.get("n", 8))
    files = opt.get("in", "").split(",") if opt.get("in") else [ROOT + "/assets/foes/hero_v2.glb"]; rows = []
    for f in files:
        rig = Rig(f if os.path.exists(f) else os.path.join(HERE, "..", f + ".glb")); times, poses = rig.clips()[clip]
        for view_ in opt.get("view", "25,30;90,3").split(";"):
            az, el = map(float, view_.split(",")); ks = np.unique(np.round(np.linspace(float(opt.get("from", 0)), float(opt.get("to", 1)), n) * (len(times) - 1)).astype(int)); row = []
            for k in ks:
                t = tile(rig, poses[k], az, el, int(opt.get("size", 230)), float(opt.get("high", 3.1))); cv2.putText(t, "%d" % k, (4, 14), 0, .45, (0, 0, 0), 1); row.append(t)
            rows.append(np.hstack(row))
    Image.fromarray(np.vstack(rows)).save(sys.argv[1])
