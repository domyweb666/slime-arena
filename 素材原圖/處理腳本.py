"""把 Codex 生的原圖去背、切格、縮圖，輸出到遊戲的 assets/。
用法：python -I process.py <scratchpad> <repo>
"""
import os
import sys

from PIL import Image, ImageEnhance, ImageOps

S, REPO = sys.argv[1], sys.argv[2]
RAW = os.path.join(REPO, "素材原圖")
ASSETS = os.path.join(REPO, "assets")


def load(job, name):
    return Image.open(os.path.join(S, job, "out", name + ".png")).convert("RGBA")


def keyed(im):
    """有真透明就照用；沒有的話拿四角的底色當色鍵去掉（洋紅或綠）。"""
    a_min, _ = im.getchannel("A").getextrema()
    if a_min < 10:
        return im
    w, h = im.size
    corners = [im.getpixel(p)[:3] for p in [(2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)]]
    key = tuple(sorted(c[i] for c in corners)[1] for i in range(3))
    px = im.load()
    out = Image.new("RGBA", im.size)
    po = out.load()
    lo, hi = 70.0, 160.0
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            d = ((r - key[0]) ** 2 + (g - key[1]) ** 2 + (b - key[2]) ** 2) ** 0.5
            a = 0.0 if d <= lo else 1.0 if d >= hi else (d - lo) / (hi - lo)
            if a <= 0.0:
                po[x, y] = (0, 0, 0, 0)
                continue
            if a < 1.0:
                # 邊緣半透明處把底色混進去的部分扣掉。
                r = (r - key[0] * (1 - a)) / a
                g = (g - key[1] * (1 - a)) / a
                b = (b - key[2] * (1 - a)) / a
            # 去溢色（只動邊緣半透明的像素）：綠底壓 G；洋紅底壓 R、B。
            if a < 1.0 and key[1] > 200 and key[0] < 80:
                g = min(g, max(r, b) + 20)
            elif a < 1.0 and key[0] > 200 and key[2] > 200 and key[1] < 80:
                r, b = min(r, g + 60), min(b, g + 60)
            po[x, y] = (clamp(r), clamp(g), clamp(b), int(round(a * 255)))
    return out


def clamp(v):
    return max(0, min(255, int(round(v))))


def trim(im, pad=4):
    box = im.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    assert box, "整張都是透明的"
    l, t, r, b = box
    return im.crop((max(0, l - pad), max(0, t - pad), min(im.width, r + pad), min(im.height, b + pad)))


def components(im, min_area=2000):
    """找出一張圖裡分開的幾個物件（用 alpha 連通區），回傳外框，照列再照欄排序。"""
    mask = im.getchannel("A").point(lambda v: 1 if v > 20 else 0)
    small = mask.resize((im.width // 4, im.height // 4), Image.NEAREST)
    w, h = small.size
    data = small.load()
    seen = [[False] * w for _ in range(h)]
    boxes = []
    for y in range(h):
        for x in range(w):
            if not data[x, y] or seen[y][x]:
                continue
            stack = [(x, y)]
            seen[y][x] = True
            xs, ys, n = [x, x], [y, y], 0
            while stack:
                cx, cy = stack.pop()
                n += 1
                xs = [min(xs[0], cx), max(xs[1], cx)]
                ys = [min(ys[0], cy), max(ys[1], cy)]
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and data[nx, ny] and not seen[ny][nx]:
                        seen[ny][nx] = True
                        stack.append((nx, ny))
            if n * 16 >= min_area:
                boxes.append((xs[0] * 4, ys[0] * 4, xs[1] * 4 + 4, ys[1] * 4 + 4))
    rows = sorted(boxes, key=lambda b: b[1])
    grouped, current = [], []
    for b in rows:
        if current and b[1] > current[0][3] - 10:
            grouped.append(sorted(current, key=lambda c: c[0]))
            current = []
        current.append(b)
    if current:
        grouped.append(sorted(current, key=lambda c: c[0]))
    return [b for row in grouped for b in row]


def fit(im, size):
    """等比縮到最長邊 size，置中放進 size×size 透明方格。"""
    im = im.copy()
    im.thumbnail((size, size), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.paste(im, ((size - im.width) // 2, (size - im.height) // 2), im)
    return canvas


def save(im, rel):
    path = os.path.join(ASSETS, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, optimize=True)
    print("寫入", rel, im.size)


def save_raw(job, name):
    load(job, name).save(os.path.join(RAW, name + ".png"))


def band(im, out_w):
    """從透明底裡切出整條橫帶（左右滿版），縮成寬 out_w。"""
    box = im.getchannel("A").point(lambda v: 255 if v > 128 else 0).getbbox()
    strip = im.crop((0, box[1], im.width, box[3]))
    h = round(strip.height * out_w / strip.width)
    return strip.resize((out_w, h), Image.LANCZOS)


def gray_for_tint(im):
    """轉成偏亮的灰階，程式再用 modulate 上色（白搖桿、金色跳斬）。"""
    alpha = im.getchannel("A")
    g = ImageOps.grayscale(im.convert("RGB"))
    g = ImageOps.autocontrast(g, cutoff=1)
    g = g.point(lambda v: int(90 + v * 165 / 255))
    out = Image.merge("RGBA", (g, g, g, alpha))
    return out


# ---------- 存原圖 ----------
for job, names in {
    "genA": ["floor_outside", "wall_side", "wall_top", "post", "grass_tufts", "grass_base", "grass_flat"],
    "genB": ["book_instant", "book_double", "book_shock", "book_lethal", "book_chain", "itembox"],
    "genC": ["ui_items_a", "ui_items_b", "ui_hud"],
}.items():
    for n in names:
        save_raw(job, n)

# ---------- 場地 ----------
save(load("genA", "floor_outside").convert("RGB").resize((512, 512), Image.LANCZOS), "tiles/floor_outside.png")
save(band(keyed(load("genA", "wall_side")), 1024), "tiles/wall_side.png")
save(band(keyed(load("genA", "wall_top")), 1024), "tiles/wall_top.png")
save(load("genA", "post").convert("RGB").resize((512, 512), Image.LANCZOS), "tiles/post.png")

tufts = keyed(load("genA", "grass_tufts"))
boxes = components(tufts)
assert len(boxes) == 3, f"草叢側面應該有 3 叢，找到 {len(boxes)}"
for i, b in enumerate(boxes):
    piece = tufts.crop(b)
    # 底部貼齊：放進正方形時靠下，不是置中。
    piece.thumbnail((512, 512), Image.LANCZOS)
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    canvas.paste(piece, ((512 - piece.width) // 2, 512 - piece.height), piece)
    save(canvas, f"env/grass_tuft_{i + 1}.png")
save(fit(trim(keyed(load("genA", "grass_base")), 0), 512), "env/grass_base.png")
save(fit(trim(keyed(load("genA", "grass_flat")), 0), 512), "env/grass_flat.png")

# ---------- 書與問號箱 ----------
for n in ["book_instant", "book_double", "book_shock", "book_lethal", "book_chain"]:
    save(load("genB", n).convert("RGB").resize((512, 768), Image.LANCZOS), f"props/{n}.png")
save(load("genB", "itembox").convert("RGB").resize((512, 512), Image.LANCZOS), "props/itembox.png")

# ---------- UI ----------
sheet_a = keyed(load("genC", "ui_items_a"))
ba = components(sheet_a)
assert len(ba) == 4, f"ui_items_a 應該有 4 個，找到 {len(ba)}"
for name, b in zip(["item_shield", "item_spring", "item_mine", "item_quake"], ba):
    save(fit(sheet_a.crop(b), 256), f"ui/{name}.png")

sheet_b = keyed(load("genC", "ui_items_b"))
bb = components(sheet_b)
assert len(bb) == 4, f"ui_items_b 應該有 4 個，找到 {len(bb)}"
save(fit(sheet_b.crop(bb[0]), 256), "ui/item_grow.png")
save(gray_for_tint(fit(sheet_b.crop(bb[1]), 256)), "ui/stick_knob.png")
save(gray_for_tint(fit(sheet_b.crop(bb[2]), 256)), "ui/item_slot.png")
save(gray_for_tint(fit(sheet_b.crop(bb[3]), 512)), "ui/stick_base.png")

sheet_h = keyed(load("genC", "ui_hud"))
bh = components(sheet_h)
hud_names = ["icon_book_instant", "icon_book_double", "icon_book_shock", "icon_book_lethal", "icon_book_chain",
             "icon_heart", "icon_kill", "icon_out", "icon_crown", "icon_zone"]
assert len(bh) == len(hud_names), f"ui_hud 應該有 {len(hud_names)} 個，找到 {len(bh)}"
for name, b in zip(hud_names, bh):
    save(fit(sheet_h.crop(b), 128), f"ui/{name}.png")
