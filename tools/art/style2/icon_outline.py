"""頭像收尾：下緣漸淡、描一圈深色邊、縮到 512。用法：python icon_outline.py <資料夾>"""
import glob
import sys
import numpy as np
from PIL import Image, ImageFilter
for f in glob.glob(sys.argv[1] + "/*.png"):
    im = Image.open(f).convert("RGBA")
    if im.size[0] == 512:
        continue
    a = np.asarray(im, np.float32) / 255
    al = np.asarray(im.getchannel("A").filter(ImageFilter.MaxFilter(17)), np.float32) / 255
    k = a[..., 3:]
    rgb = a[..., :3] * k + np.array([.085, .050, .060]) * (1 - k)
    fade = np.clip((1.0 - np.linspace(0, 1, len(a))) / .10, 0, 1)[:, None]
    o = np.dstack([rgb, al * fade])
    Image.fromarray((o * 255 + .5).astype(np.uint8)).resize((512, 512), Image.LANCZOS).save(f)
