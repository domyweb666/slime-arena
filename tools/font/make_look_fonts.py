# 2026-12-24 改成羅馬競技場後只剩明體（serif）在用，圓體的成品已從專案拿掉，要用再跑 round。
# 水燈夜、果凍玩具、木版畫三個整體風格自己的字型（2026-12-24）。「原本」那個風格用 subset_font.py 裁的 Noto Sans TC，不動。
#
#   round  assets/fonts/SlimeRoundTC-Bold.otf：圓體（水燈夜、果凍玩具）。從 assets/fonts/NotoSansTC-Bold-subset.otf 做：
#          每個筆畫端點與凸出去的轉角用弧線換掉，弧多大看那個筆畫多粗（端點剛好磨成半圓），往內凹的轉角不動，筆畫粗細不變。
#   serif  assets/fonts/NotoSerifTC-Black-subset.ttf：明體（木版畫）。從 Windows 內建的 NotoSerifTC-VF.ttf 固定成最粗、裁字。
#
# 兩份原字型都是 SIL OFL 1.1，沒有保留名稱；圓體改了名字叫 Slime Round TC，版權與授權字串留著。授權記在 docs/素材授權清單.md。
# 字集與一行字的上下高度跟 subset_font.py 一樣，換風格時介面才不會跳版。
#
# 用法（在專案根目錄）：python tools/font/make_look_fonts.py round|serif|all
#       只做幾十個字看品質：python tools/font/make_look_fonts.py sample <輸出.png>
import math
import os
import pathlib
import sys
from multiprocessing import Pool

from fontTools import subset
from fontTools.misc.bezierTools import calcCubicArcLength, splitCubicAtT
from fontTools.pens.areaPen import AreaPen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

from subset_font import ASCENT, DESCENT, RANGES, ROOT, big5, project_chars

SANS = ROOT / "assets/fonts/NotoSansTC-Bold-subset.otf"
SERIF_SOURCE = pathlib.Path("C:/Windows/Fonts/NotoSerifTC-VF.ttf")
ROUND_OUT = ROOT / "assets/fonts/SlimeRoundTC-Bold.otf"
SERIF_OUT = ROOT / "assets/fonts/NotoSerifTC-Black-subset.ttf"
ROUND_FAMILY = "Slime Round TC"
ROUND_POSTSCRIPT = "SlimeRoundTC-Bold"
SAMPLE = "跳斬大戰水燈夜果凍玩具一刀999米粉湯暴走蛋餅夜市之王快打倒，王冠剩5秒 18／30 0:41 護盾簡單普通困難開始授權暫停繼續重新開始回主畫面風格成就鬱龜鑿譽贏0123456789ABCabcgy？！"

# 單位：字型格子，一個字寬 1000。
RADIUS = 58.0          # 弧最大多大（Noto Sans TC Bold 的筆畫大約 80～130 粗，端點的弧由筆畫粗細決定，碰不到這個上限）
MAX_CUT = 95.0         # 很尖的角最多從頂點往回切多長
CORNER = math.radians(18)  # 轉超過這個角度才算轉角，其他是曲線本來就有的接點
STRAIGHT_ENOUGH = 1e-6


class Segment:
    """一段直線或三次曲線。"""

    def __init__(self, points):
        self.points = points
        if len(points) == 2:
            (x0, y0), (x1, y1) = points
            self.length = math.hypot(x1 - x0, y1 - y0)
        else:
            self.length = calcCubicArcLength(*points, tolerance=0.05)

    def split(self, distance):
        """從頭量 distance 的地方切成兩段。"""
        if len(self.points) == 2:
            (x0, y0), (x1, y1) = self.points
            t = distance / self.length
            middle = (x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)
            return Segment([self.points[0], middle]), Segment([middle, self.points[1]])
        low, high = 0.0, 1.0
        for _ in range(18):
            t = (low + high) / 2
            head = splitCubicAtT(*self.points, t)[0]
            if calcCubicArcLength(*head, tolerance=0.1) < distance:
                low = t
            else:
                high = t
        head, tail = splitCubicAtT(*self.points, (low + high) / 2)
        return Segment(list(head)), Segment(list(tail))

    def direction(self, at_end):
        points = self.points[::-1] if at_end else self.points
        for other in points[1:]:
            dx, dy = other[0] - points[0][0], other[1] - points[0][1]
            size = math.hypot(dx, dy)
            if size > 0.01:
                return (-dx / size, -dy / size) if at_end else (dx / size, dy / size)
        return (1.0, 0.0)


def contours(recording):
    """RecordingPen 的紀錄 → 每一圈的線段。"""
    result, current, start, here = [], [], None, None
    for name, points in recording:
        if name == "moveTo":
            start = here = points[0]
            current = []
        elif name == "lineTo":
            if points[0] != here:
                current.append(Segment([here, points[0]]))
            here = points[0]
        elif name == "curveTo":
            current.append(Segment([here, *points]))
            here = points[-1]
        elif name in ("closePath", "endPath"):
            if here != start:
                current.append(Segment([here, start]))
            if current:
                result.append(current)
    return result


def turn_of(before, after):
    a, b = before.direction(True), after.direction(False)
    return math.atan2(a[0] * b[1] - a[1] * b[0], a[0] * b[0] + a[1] * b[1])


def round_contour(segments, outward):
    """把一圈裡凸的轉角換成弧。outward：往外凸的轉角是左轉（+1）還是右轉（-1）。回傳線段。"""
    count = len(segments)
    corners = {}
    for i in range(count):
        turn = turn_of(segments[i - 1], segments[i])
        if abs(turn) > CORNER:
            corners[i] = turn
    if not corners:
        return segments
    # 從一個轉角開始排，兩個轉角之間是一條「邊」（可能好幾段）。
    order = sorted(corners)
    edges = []
    for index, first in enumerate(order):
        last = order[(index + 1) % len(order)]
        size = (last - first) % count or count
        edges.append([segments[(first + k) % count] for k in range(size)])
    wants = []
    for first in order:
        turn = corners[first]
        convex = turn * outward > 0
        wants.append(min(RADIUS * math.tan(min(abs(turn), 3.0) / 2), MAX_CUT) if convex else 0.0)
    lengths = [sum(s.length for s in edge) for edge in edges]
    # 一條邊兩頭都要切，不夠長就照比例分；兩側切一樣長，弧才對稱。
    cuts = []
    for index in range(len(order)):
        cut = wants[index]
        for edge_index, other in ((index, (index + 1) % len(order)), (index - 1, index - 1)):
            total = wants[index] + wants[other]
            room = lengths[edge_index] * 0.98
            if total > room and total > 0:
                # 兩頭都想切：各拿一半，另一頭用不到一半的就讓給這頭。
                share = max(room / 2, room - wants[other])
                cut = min(cut, share)
        cuts.append(cut)
    trimmed = []
    for index, edge in enumerate(edges):
        head, tail = cuts[index], cuts[(index + 1) % len(order)]
        trimmed.append(trim(trim(edge, head, False), tail, True))
    result = []
    for index, first in enumerate(order):
        edge = trimmed[index]
        if cuts[index] > 0.5:
            result.append(arc(trimmed[index - 1][-1], edge[0]))
        result.extend(edge)
    return result


def trim(edge, distance, from_end):
    """一條邊從頭（或從尾）切掉 distance。"""
    if distance <= 0.5:
        return edge
    edge = list(edge)
    while edge:
        segment = edge[-1] if from_end else edge[0]
        if segment.length > distance + 0.01 or len(edge) == 1:
            keep_at = segment.length - distance if from_end else distance
            keep_at = min(max(keep_at, segment.length * 0.001), segment.length * 0.999)
            head, tail = segment.split(keep_at)
            if from_end:
                edge[-1] = head
            else:
                edge[0] = tail
            return edge
        distance -= segment.length
        edge.pop(-1 if from_end else 0)
    raise AssertionError("不會走到這裡：最後一段一定留著")


def arc(before, after):
    start, end = before.points[-1], after.points[0]
    a, b = before.direction(True), after.direction(False)
    turn = abs(math.atan2(a[0] * b[1] - a[1] * b[0], a[0] * b[0] + a[1] * b[1]))
    chord = math.hypot(end[0] - start[0], end[1] - start[1])
    handle = chord / 3 if turn < 0.05 else 4 / 3 * math.tan(turn / 4) * chord / (2 * math.sin(turn / 2))
    return Segment([
        start, (start[0] + a[0] * handle, start[1] + a[1] * handle),
        (end[0] - b[0] * handle, end[1] - b[1] * handle), end,
    ])


def round_recording(recording):
    """一個字：PostScript 字型外圈逆時針、洞順時針，所以墨往外凸的轉角一律是左轉（有幾個注音、標點整個字畫反了，就反過來）。"""
    area = AreaPen()
    for operator, points in recording:
        getattr(area, operator)(*points)
    outward = 1 if area.value >= 0 else -1
    drawn = []
    for contour in contours(recording):
        rounded = round_contour(contour, outward)
        drawn.append(("moveTo", (rounded[0].points[0],)))
        for segment in rounded:
            drawn.append(("lineTo" if len(segment.points) == 2 else "curveTo", tuple(segment.points[1:])))
        drawn.append(("closePath", ()))
    return drawn


def _round_job(job):
    name, recording = job
    return name, round_recording(recording)


def make_round(out: pathlib.Path, only: str | None = None) -> None:
    font = TTFont(SANS)
    if only is not None:
        subsetter = subset.Subsetter(subset.Options(name_IDs=["*"], hinting=False))
        subsetter.populate(text=only)
        subsetter.subset(font)
    glyphs = font.getGlyphSet()
    jobs = []
    for name in font.getGlyphOrder():
        pen = RecordingPen()
        glyphs[name].draw(pen)
        jobs.append((name, pen.value))
    with Pool(max((os.cpu_count() or 4) // 2, 1)) as pool:
        rounded = pool.map(_round_job, jobs, chunksize=64)
    table = font["CFF "].cff
    top = table.topDictIndex[0]
    strings = top.CharStrings
    widths = font["hmtx"]
    for name, recording in rounded:
        old = strings[name]
        private = old.private
        width = widths[name][0]
        pen = T2CharStringPen(None if width == private.defaultWidthX else width - private.nominalWidthX, None, roundTolerance=0.5)
        for operator, points in recording:
            getattr(pen, operator)(*points)
        fresh = pen.getCharString(private, table.GlobalSubrs)
        if strings.charStringsAreIndexed:
            fresh.fdSelectIndex = getattr(old, "fdSelectIndex", None)
            strings.charStringsIndex.items[strings.charStrings[name]] = fresh
        else:
            strings.charStrings[name] = fresh
    # 每個字都重寫了，原本的共用片段用不到。
    table.GlobalSubrs.items.clear()
    for font_dict in getattr(top, "FDArray", [top]):
        if hasattr(font_dict.Private, "Subrs"):
            font_dict.Private.Subrs.items.clear()
    table.fontNames[0] = ROUND_POSTSCRIPT
    top.rawDict.pop("FullName", None)
    top.rawDict.pop("FamilyName", None)
    names = font["name"]
    keep = names.getDebugName(0)
    names.names = [n for n in names.names if n.nameID in (0, 13, 14)]
    for name_id, text in (
        (0, f"{keep} Modified (rounded stroke ends and corners) as {ROUND_FAMILY}."), (1, ROUND_FAMILY), (2, "Bold"),
        (3, f"1.000;{ROUND_POSTSCRIPT}"), (4, f"{ROUND_FAMILY} Bold"), (5, "Version 1.000"), (6, ROUND_POSTSCRIPT),
    ):
        names.setName(text, name_id, 3, 1, 0x409)
    font.save(out)
    print(f"寫出 {out.name}：{len(font.getBestCmap())} 個字，{out.stat().st_size / 1e6:.2f} MB")


def make_serif(out: pathlib.Path) -> None:
    font = TTFont(SERIF_SOURCE)
    wanted = big5() | project_chars()
    for start, end in RANGES:
        wanted |= set(range(start, end + 1))
    missing = sorted(wanted - set(font.getBestCmap()))
    options = subset.Options()
    options.hinting = False
    options.name_IDs = ["*"]
    options.layout_features = ["kern", "ccmp", "locl", "mark"]
    options.notdef_outline = True
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=wanted)
    subsetter.subset(font)
    font = instancer.instantiateVariableFont(font, {"wght": 900}, updateFontNames=False)
    names = font["name"]
    for name_id, text in ((1, "Noto Serif TC Black"), (2, "Regular"), (3, "2.003;NotoSerifTC-Black-subset"), (4, "Noto Serif TC Black"), (6, "NotoSerifTC-Black"), (16, "Noto Serif TC"), (17, "Black")):
        names.setName(text, name_id, 3, 1, 0x409)
    units = font["head"].unitsPerEm
    ascent, descent = round(ASCENT * units), round(DESCENT * units)
    font["hhea"].ascent, font["hhea"].descent, font["hhea"].lineGap = ascent, -descent, 0
    os2 = font["OS/2"]
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = ascent, -descent, 0
    os2.usWinAscent, os2.usWinDescent = ascent, descent
    os2.usWeightClass = 900
    font.save(out)
    print(f"寫出 {out.name}：{len(font.getBestCmap())} 個字，{out.stat().st_size / 1e6:.2f} MB，原字型沒有的 {len(missing)} 個字退回原本的字型")


def sample(out: pathlib.Path) -> None:
    """原字型與圓體上下對照：大字看弧、20 像素看清不清楚。"""
    from PIL import Image, ImageDraw, ImageFont
    temporary = out.with_suffix(".otf")
    make_round(temporary, SAMPLE)
    board = Image.new("RGB", (1560, 1180), "white")
    draw = ImageDraw.Draw(board)
    y = 10
    for start in (0, 13, 26, 39):
        for path in (SANS, temporary):
            draw.text((10, y), SAMPLE[start:start + 13], font=ImageFont.truetype(str(path), 112), fill="black")
            y += 122
    for size in (20, 26):
        for path in (SANS, temporary):
            draw.text((10, y), SAMPLE, font=ImageFont.truetype(str(path), size), fill="black")
            y += size + 12
    board.save(out)


if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    if what == "sample" and len(sys.argv) == 3:
        sample(pathlib.Path(sys.argv[2]))
    elif what in ("round", "serif", "all"):
        if what != "serif":
            make_round(ROUND_OUT)
        if what != "round":
            make_serif(SERIF_OUT)
    else:
        sys.exit("用法：python tools/font/make_look_fonts.py round|serif|all，或 sample <輸出.png>")
