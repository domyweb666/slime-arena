"""底：借 tools/art/hero_v2/build.py（只讀，不改它）把一顆頭烘成 v2 骨架，連十一段基本動作一起。build.py 會自己叫，平常不用單獨跑。
hero_v2 的角色表沒有這幾個人，所以在記憶體裡加一行再執行；底存在 .autotest/leaders_v2/（不進版控），刪掉就會重烘。"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/"; ROOT = HERE + "../../../"; TOOL = ROOT + "tools/art/hero_v2/"; OUT = ROOT + ".autotest/leaders_v2/"


def bake(name, head, face, left="FREE", fresh=False, hold="one"):
    """head：hero_v2/heads/ 裡哪個素體；face：heads/parts.glb 裡哪一組五官；left：左拳平常放哪（hero_v2/build.py 的 FREE、GUARD）。回傳 glb 路徑。"""
    os.makedirs(OUT, exist_ok=True); made = OUT + name + "_base.glb"
    if os.path.exists(made) and not fresh: return made
    src = open(TOOL + "build.py", encoding="utf8").read().replace('HERE = os.path.dirname(os.path.abspath(__file__)) + "/"', "HERE = %r" % TOOL)
    row = 'CAST[%r] = dict(hold=%r, left=%s, outfit={"Body": [], "Face": [(%r, "head")], "Helmet": [("cone", "head")], "Sword": [("short", "hold")]})\n' % (head, hold, left, face)
    assert "\nASK = argparse" in src; tmp = OUT + "_%s.py" % name; open(tmp, "w", encoding="utf8").write(src.replace("\nASK = argparse", "\n" + row + "ASK = argparse", 1))
    where = "../../.autotest/leaders_v2/%s" % name
    subprocess.run([sys.executable, "-B", tmp, "--who=" + head, "--out=" + where + "_base", "--skin=" + where], check=True, env=dict(os.environ, PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1")); os.remove(tmp); return made


if __name__ == "__main__":
    for row in (("wall", "shield", "face_shield", "GUARD"), ("spin", "lancer", "face_spear"), ("net", "recruit", "face_rookie")): bake(*row, fresh=True)
