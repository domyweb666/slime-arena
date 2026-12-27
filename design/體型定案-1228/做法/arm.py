# 前臂多粗：沿手肘→手腕每 10% 切一刀，印半徑（最小、最大）與圓心偏多少，裝備的「粗」「偏」照這個定。python arm.py 角色
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb import *
b = Body(os.path.dirname(os.path.abspath(__file__))+"/../素體_%s.glb" % sys.argv[1]); a, h = b.at["LeftForeArm"], b.at["LeftHand"]; L = np.linalg.norm(h-a); d = (h-a)/L; q = b.P-a; t = q@d/L; on = b.W[:, [i for i, n in enumerate(b.names) if n.startswith("Left") and ("Arm" in n or "Hand" in n)]].sum(1) > .5
print("前臂長 %.3f 上臂長 %.3f 肩高 %.3f" % (L, np.linalg.norm(a-b.at["LeftArm"]), b.at["LeftArm"][1]))
for k in np.arange(0, 1.6, .1):
    m = on & (abs(t-k) < .07); r = q[m]-np.outer(t[m]*L, d)
    if len(r) > 3: c = (r.min(0)+r.max(0))/2; print("%.1f 圓心偏 %s 半徑 %.3f～%.3f" % (k, c.round(3), np.linalg.norm(r-c, axis=1).min(), np.linalg.norm(r-c, axis=1).max()))
