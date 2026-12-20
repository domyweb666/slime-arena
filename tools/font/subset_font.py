# 把 Noto Sans TC Bold 裁成遊戲要用的字，輸出 assets/fonts/NotoSansTC-Bold-subset.otf。
#
# 為什麼要內嵌字型：iPhone 的蘋方（PingFang）從 iOS 18 起改用 Apple 自己的字形格式（hvgl），
# Godot 4.7.2 用的 FreeType 沒有支援，交給系統字型可能整片缺字，而且 Windows 上看不出來。
#
# 留下的字：
#   - Big5 的一萬三千多個漢字，玩家自己取名字幾乎都在這裡
#   - 專案裡所有 .gd、.tscn、.tres 出現過的字（別人新加的介面文字也會進來）
#   - 英數、注音、假名、全形標點、箭頭、幾何圖形
# 不在裡面的字，引擎會自己向系統要字型（匯入設定 allow_system_fallback），iPhone 上很可能顯示不出來。
# 不要把系統字型加進 default_font.tres 的備用清單：Mac 上光是算行高就會去讀蘋方，一直報錯（2026-12-20 CI 踩過）。
#
# 原檔不放進專案（5.8 MB），要重做時自己抓：
#   https://github.com/notofonts/noto-cjk/raw/Sans2.004/Sans/SubsetOTF/TC/NotoSansTC-Bold.otf
# 用法（在專案根目錄）：python tools/font/subset_font.py <抓下來的 NotoSansTC-Bold.otf>
import hashlib
import pathlib
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

SOURCE_SHA256 = "55420b259eb119bf5f2a0aadba10cf9d736c12d64ab93e78546d69ef5f43558b"
ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/fonts/NotoSansTC-Bold-subset.otf"
# 一行字的上下高度照微軟正黑體粗體（原本在 Windows 上排版用的字型）。Noto 原本的行高多 9%，直接換上去介面會被撐高。
ASCENT = 1.0757
DESCENT = 0.2544
SCAN_DIRS = ["scripts", "scenes", "resources"]
SCAN_SUFFIXES = {".gd", ".tscn", ".tres"}
# （起, 迄）都含
RANGES = [
    (0x20, 0x7E), (0xA0, 0xFF),        # 英數、西歐
    (0x2010, 0x2027), (0x2030, 0x203B),  # 破折號、引號、省略號、※
    (0x2190, 0x2199),                  # 箭頭
    (0x2460, 0x2473),                  # 圈數字
    (0x25A0, 0x25FF), (0x2605, 0x2606),  # 幾何圖形、星星
    (0x3000, 0x303F),                  # 中文標點
    (0x3041, 0x30FF),                  # 假名
    (0x3105, 0x312F),                  # 注音
    (0xFF01, 0xFF5E),                  # 全形英數標點
]


def big5() -> set[int]:
    """Big5 的 13053 個漢字：常用字 5401 個，加次常用字。芊、姵這種名字常見的字在次常用區，所以兩區都留。"""
    found = set()
    for lead in [*range(0xA4, 0xC7), *range(0xC9, 0xFA)]:
        for trail in [*range(0x40, 0x7F), *range(0xA1, 0xFF)]:
            if (lead == 0xC6 and trail > 0x7E) or (lead == 0xF9 and trail > 0xD5):
                break
            found.add(ord(bytes([lead, trail]).decode("big5")))
    return found


def project_chars() -> set[int]:
    found = set()
    for folder in SCAN_DIRS:
        for path in (ROOT / folder).rglob("*"):
            if path.suffix in SCAN_SUFFIXES:
                found |= {ord(c) for c in path.read_text(encoding="utf-8") if ord(c) >= 0x20}
    return found


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("用法：python tools/font/subset_font.py <NotoSansTC-Bold.otf>")
    source = pathlib.Path(sys.argv[1])
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    if digest != SOURCE_SHA256:
        sys.exit(f"原檔的 SHA-256 不對：{digest}")

    used = project_chars()
    wanted = big5() | used
    for start, end in RANGES:
        wanted |= set(range(start, end + 1))

    font = TTFont(source)
    missing = sorted(used - set(font.getBestCmap()))
    options = subset.Options()
    options.hinting = False
    options.desubroutinize = False
    options.name_IDs = ["*"]  # 版權與授權字串要留著
    options.layout_features = ["kern", "ccmp", "locl", "mark"]
    options.notdef_outline = True
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=wanted)
    subsetter.subset(font)
    units = font["head"].unitsPerEm
    ascent, descent = round(ASCENT * units), round(DESCENT * units)
    font["hhea"].ascent, font["hhea"].descent = ascent, -descent
    os2 = font["OS/2"]
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = ascent, -descent, 0
    os2.usWinAscent, os2.usWinDescent = ascent, descent
    OUT.parent.mkdir(parents=True, exist_ok=True)
    font.save(OUT)
    print(f"寫出 {OUT.name}：{len(font.getBestCmap())} 個字，{OUT.stat().st_size / 1e6:.2f} MB")
    if missing:
        print("專案用到、原字型沒有的字（會退回系統字型）：" + " ".join(f"U+{c:04X}" for c in missing))


if __name__ == "__main__":
    main()
