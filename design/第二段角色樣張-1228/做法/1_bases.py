"""三隻的底：用正式的 tools/art/hero_v2/build.py（只讀，不改）把「遊戲裡看不到臉的三顆頭」烘成 v2 骨架。
盾兵的頭（一直被桶盔蓋住）→ 鐵牆；舊矛兵的頭（已換成 Tripo 新臉）→ 陀螺；舊新兵的頭 → 網手。
python 1_bases.py"""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/"); ROOT = HERE + "/../../.."; TOOL = ROOT + "/tools/art/hero_v2/"
src = open(TOOL + "build.py", encoding="utf8").read()
src = src.replace('HERE = os.path.dirname(os.path.abspath(__file__)) + "/"', 'HERE = %r' % TOOL)
for who, new, face in (("shield", "wall", "face_shield"), ("lancer", "spin", "face_spear"), ("recruit", "net", "face_rookie")):
    patch = '\nCAST[%r] = dict(hold="one", outfit={"Body": [], "Face": [(%r, "head")], "Helmet": [("cone", "head")], "Sword": [("short", "hold")]})\nASK = argparse' % (who, face)
    code = src.replace("\nASK = argparse", patch, 1); tmp = HERE + "/素材/_tmp.py"; open(tmp, "w", encoding="utf8").write(code)
    out = "../../design/%s/做法/素材/%s" % (os.path.basename(os.path.dirname(HERE)), new)
    subprocess.run([sys.executable, "-B", tmp, "--who=" + who, "--out=" + out, "--skin=" + out], check=True, env=dict(os.environ, PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1")); os.remove(tmp)
