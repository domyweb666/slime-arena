"""快速看一隻：blender -b -P look.py -- 名字 輸出.png [動作:秒 ...]。每個動作一格，前面、側面、背面。"""
import sys, os; sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, stage, people4
A = sys.argv[sys.argv.index("--") + 1:]; who, out, shots = A[0], A[1], [a.split(":") for a in A[2:]] or [("idle", ".3", "20"), ("idle", ".3", "-60"), ("idle", ".3", "200")]
s = stage.start(640 * len(shots), 760, 12); k = people4.SIZE[who]; b = s.world.node_tree.nodes.get("Background"); b.inputs[0].default_value = (.55, .42, .28, 1)
for i, q in enumerate(shots): people4.put(who, ((i - (len(shots) - 1) / 2) * 2.7 * k, 0, 0), float(q[2]) if len(q) > 2 else 20, q[0], float(q[1]))
import math; c = stage.camera(24, (0, 0, 1.25 * k), 7.6 * k, float(os.environ.get("PITCH", 22))); bpy.context.view_layer.update(); stage.outline(c, 760); stage.render(out)
