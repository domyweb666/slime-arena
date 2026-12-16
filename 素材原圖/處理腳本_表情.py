import os, sys
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "process.py"), encoding="utf-8") as f:
    exec(f.read().split("# ---------- 存原圖")[0])
faces = keyed(load("genF", "slime_faces"))
w, h = faces.width // 2, faces.height // 2
cells = [(c * w, r * h, (c + 1) * w, (r + 1) * h) for r in range(2) for c in range(2)]
for name, b in zip(["face_normal", "face_aim", "face_hurt", "face_dead"], cells):
    save(fit(trim(faces.crop(b)), 256), f"characters/{name}.png")
