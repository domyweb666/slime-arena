"""做四隻的模型：python 1_build.py [hunter champion crack triple] [--plain]。只讀 tools/ 與 assets/，成品寫在 ../模型/。
tool/ 裡是正式工具在 2026-12-28（21793be）的副本，下面這幾處改掉，讓它中途叫 quartet.py。"""
import os, subprocess, sys
H = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/"; sys.path.insert(0, H); sys.dont_write_bytecode = True
import quartet
src = open(H + "tool/build.py", encoding="utf8").read()
def swap(a, b):
    global src; assert src.count(a) == 1, (src.count(a), a); src = src.replace(a, b)
ROOT = os.path.abspath(H + "../../../..").replace("\\", "/") + "/"
swap('HERE = os.path.dirname(os.path.abspath(__file__)) + "/"', 'HERE = %r; TOOL = %r; sys.path[:0] = [TOOL, TOOL + "tool"]; sys.dont_write_bytecode = True' % (ROOT + "tools/art/hero_v2/", H))
swap('sys.path.insert(0, HERE + "../motion")', 'sys.path.append(TOOL + "tool/motion"); import quartet as Q')
swap("\nASK = argparse", '''
CAST = {
    "hunter": dict(steep=60, toward=(-.12, 1, -.05), open=12, grip={"idle": (-.38, -.12, .12), "run": (-.08, 0, .10)}, outfit={"Body": []}),
    "champion": dict(steep=70, toward=(-.62, 1, .05), outfit={"Body": []}, grip={"victory": (-.10, 0, .10), "idle": (-.06, 0, .10)}),
    "crack": dict(steep=75, toward=(-.80, 1, .0), outfit={"Body": []}, grip={"idle": (-.10, 0, .16), "run": (-.10, 0, .12), "victory": (-.10, 0, .10)}),
    "triple": dict(hold="one", open=40, left={"": (.36, .52, .12)}, outfit={"Body": []}),
}
BONE.update(Q.BONES)
ASK = argparse''')
swap('BODY = ARGS.body or HERE + ("body.glb" if HERO else "heads/%s.glb" % ARGS.who)', 'Q.pick(ARGS.who); BODY = HERE + ("body.glb" if Q.C["src"] == "body" else "heads/%s.glb" % Q.C["src"])')
swap("TEXTURE = 1024 if", "TEXTURE = 1024 if True or")
swap("\n# ---------- 一、新骨架的靜止姿勢 ----------", '''
trip = Q.bones(trip); CHEST, PIN, HINGE = CHEST + Q.UP, PIN + Q.UP, HINGE + Q.UP
if "left" in WHO: WHO["left"] = {k: tuple(np.array(v) + Q.UP / SIZE) for k, v in WHO["left"].items()}
# ---------- 一、新骨架的靜止姿勢 ----------''')
swap('flesh, full = B["POSITION"] @ TURN.T * SIZE, weights(B)\n', '''flesh, full = B["POSITION"] @ TURN.T * SIZE, weights(B); flesh = Q.flesh(flesh, full, idx)
PAINT = Q.paint(PAINT, B["TEXCOORD_0"].astype(float), flesh, B["NORMAL"] @ TURN.T, BI.reshape(-1, 3), full, idx)
''')
swap('print("面數", {m', 'Q.dress(meshes, rest, order, idx, skin, bind, facing)\nprint("面數", {m')
swap("shift = np.clip(shift, -.2, .2)", "shift = np.clip(shift, -.3, .7)")
swap('HERE + "../motion/exaggerate.py"', 'TOOL + "tool/motion/exaggerate.py"')
swap('generator="tools/art/hero_v2/build.py"', 'generator="design/第二段角色樣張-1228/後四隻"')
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if a in quartet.CAST] or list(quartet.CAST); os.makedirs(H + "../模型", exist_ok=True); tmp = H + "素材/_build.py"; open(tmp, "w", encoding="utf8").write(src)
    for who in names:
        out = "../../design/第二段角色樣張-1228/後四隻/模型/" + who
        subprocess.run([sys.executable, "-B", tmp, "--who=" + who, "--moves=%sassets/%s.glb" % (ROOT, quartet.CAST[who]["moves"]), "--out=" + out + "_v2", "--skin=" + out] + [a for a in sys.argv if a == "--plain"], check=True, env=dict(os.environ, PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1"))
    os.remove(tmp)
