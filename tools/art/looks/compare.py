# 遊戲截圖跟設計稿左右並排成一張圖（左邊設計稿、右邊遊戲），給人看差在哪。
#
# 先拍：godot --path . res://scenes/main/Main.tscn --resolution 1559x720 -- --lookshot --look=night --safe-area=108,0,108,38
# 用法（在專案根目錄）：
#   python tools/art/looks/compare.py night                  → fight 配對戰稿、faces_15 配角色近看稿
#   python tools/art/looks/compare.py wood crown land        → 指定的那幾張都配對戰稿
#   python tools/art/looks/compare.py gummy fight --crop 0,0,780,360     → 兩邊都只看這一塊（左,上,右,下，照 1560x720 的座標）、放大到一樣寬
#   python tools/art/looks/compare.py --looks fight          → 四個風格的同一張拼成 2×2
# 加 --aspect 16x9 改看 16:9 的截圖。輸出到 .autotest/looks/compare/。
import argparse
import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[3]
LOOKS = ROOT / ".autotest/looks"
DESIGN = ROOT / ".uiux/風格與結算-2026-12-24/shots"
OUT = LOOKS / "compare"
BATTLE = {"night": "Main.png", "wood": "StyleWood.png", "gummy": "StyleGummy.png"}
CLOSE = {"night": "StyleNightClose.png", "wood": "StyleWoodClose.png", "gummy": "StyleGummyClose.png"}
CANVAS = (1560, 720)
GAP = 12


def load(path: pathlib.Path, crop: tuple[int, ...] | None) -> Image.Image:
    if not path.exists():
        raise SystemExit(f"沒有這張圖：{path}")
    image = Image.open(path).convert("RGB")
    if crop is None:
        return image
    scale = image.height / CANVAS[1]
    return image.crop(tuple(round(v * scale) for v in crop))


def side_by_side(images: list[Image.Image], height: int) -> Image.Image:
    scaled = [i.resize((round(i.width * height / i.height), height), Image.LANCZOS) for i in images]
    board = Image.new("RGB", (sum(i.width for i in scaled) + GAP * (len(scaled) - 1), height), "white")
    x = 0
    for image in scaled:
        board.paste(image, (x, 0))
        x += image.width + GAP
    return board


def save(board: Image.Image, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / f"{name}.png"
    board.save(path)
    print(path)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("names", nargs="+", help="風格，後面接要比的截圖名")
    parser.add_argument("--looks", action="store_true", help="四個風格的同一張拼在一起")
    parser.add_argument("--aspect", default="19.5x9")
    parser.add_argument("--crop", type=lambda v: tuple(int(n) for n in v.split(",")))
    args = parser.parse_args()
    if args.looks:
        for shot in args.names:
            tiles = [load(LOOKS / look / args.aspect / f"{shot}.png", args.crop) for look in ("classic", "night", "wood", "gummy")]
            w, h = tiles[0].size
            board = Image.new("RGB", (w * 2 + GAP, h * 2 + GAP), "white")
            for i, tile in enumerate(tiles):
                board.paste(tile, ((w + GAP) * (i % 2), (h + GAP) * (i // 2)))
            save(board, f"looks_{shot}")
        return
    look, shots = args.names[0], args.names[1:] or ["fight", "faces_15"]
    if look not in BATTLE:
        parser.error(f"風格只有 {'、'.join(BATTLE)}（原本沒有設計稿，用 --looks）")
    for shot in shots:
        design = CLOSE[look] if shot.startswith("faces") else BATTLE[look]
        images = [load(DESIGN / design, args.crop), load(LOOKS / look / args.aspect / f"{shot}.png", args.crop)]
        save(side_by_side(images, 720), f"{look}_{args.aspect}_{shot}")


if __name__ == "__main__":
    main()
