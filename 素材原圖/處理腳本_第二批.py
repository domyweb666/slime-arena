"""第二批：去背、切格、縮圖，輸出到遊戲的 assets/。
共用 process.py 前半段的工具函式。用法：python -I process2.py <scratchpad> <repo>
"""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "process.py"), encoding="utf-8") as f:
    exec(f.read().split("# ---------- 存原圖")[0])


def bottom_fit(piece, size):
    piece = piece.copy()
    piece.thumbnail((size, size), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.paste(piece, ((size - piece.width) // 2, size - piece.height), piece)
    return canvas


# ---------- 存原圖 ----------
for job, names in {
    "genD": ["ground_decos", "outside_props"],
    "genE": ["banner", "result_panel", "logo", "menu_bg", "app_icon"],
    "genF": ["slime_faces", "slime_avatars"],
}.items():
    for n in names:
        save_raw(job, n)

# ---------- 地面點綴與地雷 ----------
decos = keyed(load("genD", "ground_decos"))
# 葉子、小石頭是好幾塊分開的，用連通區會切碎，照 4×2 格子切。
cw, ch = decos.width // 4, decos.height // 2
bd = [(c * cw, r * ch, (c + 1) * cw, (r + 1) * ch) for r in range(2) for c in range(4)][:7]
for i, b in enumerate(bd[:6]):
    save(fit(trim(decos.crop(b)), 256), f"env/floor_deco_{i + 1}.png")
save(fit(trim(decos.crop(bd[6])), 256), "props/mine.png")

# ---------- 場外裝飾 ----------
props = keyed(load("genD", "outside_props"))
# 只留大塊的（水晶旁的小碎屑不算）。
bp = components(props, min_area=20000)
assert len(bp) == 3, f"outside_props 應該有 3 個，找到 {len(bp)}"
for name, b in zip(["prop_crystal", "prop_boulder", "prop_tree"], bp):
    save(bottom_fit(trim(props.crop(b)), 512), f"env/{name}.png")

# ---------- 橫幅（九宮格） ----------
banner = trim(keyed(load("genE", "banner")), 2)
h = round(banner.height * 768 / banner.width)
save(banner.resize((768, h), Image.LANCZOS), "ui/banner.png")

# ---------- 結算面板：金線以內原本是斑駁的半透明，整塊蓋上實心紫 ----------
panel = trim(keyed(load("genE", "result_panel")), 0)
inset = round(panel.width * 0.06)
fill = Image.new("RGBA", (panel.width - inset * 2, panel.height - inset * 2), (0x3A, 0x2A, 0x5C, 255))
panel.paste(fill, (inset, inset))
save(panel.resize((512, 512), Image.LANCZOS), "ui/result_panel.png")

# ---------- 排名頭像 ----------
avatars = keyed(load("genF", "slime_avatars"))
aw, ah = avatars.width // 2, avatars.height // 2
ba = [(c * aw, r * ah, (c + 1) * aw, (r + 1) * ah) for r in range(2) for c in range(2)]
for name, b in zip(["avatar_player", "avatar_red", "avatar_blue", "avatar_yellow"], ba):
    save(fit(trim(avatars.crop(b)), 256), f"ui/{name}.png")

# ---------- App 圖示 ----------
save(load("genE", "app_icon").convert("RGB").resize((1024, 1024), Image.LANCZOS), "app_icon.png")
