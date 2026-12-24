"""第四步：驗證圖。
用法：blender --background --python 4_shots.py -- seq <id> [clip ...] | base <id> | lineup | game | icons
輸出到 .uiux/羅馬競技場-2026-12-24/菁英/（設 ELITE_SHOT_OUT 可改）
"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shot_lib import *

A = sys.argv[sys.argv.index("--") + 1:]
DST = os.environ.get("ELITE_SHOT_OUT", ELITE_SHOTS)
NAME = dict(bull="瘋牛", net="漁夫", spin="陀螺", wall="鐵牆", triple="三連跳", crack="裂地", spear="獵人", champion="不敗冠軍")
TEAMC = dict(bull="d7191c", net="1f5fe0", spin="8e2fd0", wall="2ecc40", triple="ff7a00", crack="12c4cf", spear="1d5c3a", champion="d7191c")
hexc = lambda s: tuple(int(s[i:i + 2], 16) / 255 for i in (0, 2, 4))
BASE = ["idle", "run", "attack_1", "attack_2", "attack_3", "leap_start", "leap_air", "leap_slam", "hit", "death", "victory"]
SKILL = dict(bull=["bull_ready", "bull_charge", "bull_crash"], net=["net_throw", "net_pull"], spin=["spin_ready", "spin_loop", "spin_dizzy"], wall=["wall_up", "wall_hold", "wall_bash"],
             triple=["triple_tired"], crack=["crack_ready", "crack_slam", "crack_stuck"], spear=["spear_ready", "spear_throw", "spear_pull", "spear_empty", "spear_empty_idle"], champion=["champion_roar", "champion_wave", "champion_rest"])


def seq(e, clips, out, cols=8, yaw=28, pitch=38):
    bpy.ops.wm.open_mainfile(filepath=EW + "/%s.blend" % e)
    n = {c: int(bpy.data.actions[c].frame_range[1]) for c in clips}
    jobs = [(c, round(i * n[c] / (cols - 1 if not bpy.data.actions[c].use_cyclic else cols))) for c in clips for i in range(cols)]
    poses = grab(EW + "/%s.blend" % e, jobs)
    empty_scene()
    k = ELITES[e]["k"]
    dx, dy = 2.75 * k, 4.4 * k
    W, H = dx * cols, dy * len(clips) * math.sin(math.radians(pitch)) + 1.2 * k
    w = 2400
    studio(w, int(w * H / W), 24)
    ground(200)
    m = elite_material("m", hexc(TEAMC[e]))
    for i, p in enumerate(poses):
        r, c = divmod(i, cols)
        hide = ("Sword",) if clips[r] in ("spear_empty", "spear_empty_idle", "spear_pull") or (clips[r] == "spear_throw" and jobs[i][1] > 4) else ("NetHip",) if clips[r] == "net_pull" else ()
        place(p, m, ((c - (cols - 1) / 2) * dx, ((len(clips) - 1) / 2 - r) * dy, 0), yaw, skip=hide)
    cam = camera()
    a = math.radians(pitch)
    look(cam, Vector((0, -math.cos(a) * 60, math.sin(a) * 60 + .9 * k)), (0, 0, .9 * k), ortho=W)
    cam.data.sensor_fit = "HORIZONTAL"
    render(out)


if A[0] == "seq":
    e = A[1]
    cl = A[2:] or SKILL[e] + (["leap_start", "leap_air", "leap_slam"] if e == "triple" else []) + ["intro_" + e]
    seq(e, cl, DST + "/招式_%d_%s.png" % (IDS.index(e) + 1, NAME[e]))
if A[0] == "base":
    seq(A[1], BASE, DST + "/基本動作_%d_%s.png" % (IDS.index(A[1]) + 1, NAME[A[1]]), cols=8)
if A[0] == "lineup":
    ps = {}
    front = dict(bull=("intro_bull", 14), net=("intro_net", 20), spin=("idle", 0), wall=("idle", 0), triple=("intro_triple", 20), crack=("intro_crack", 24), spear=("intro_spear", 16), champion=("intro_champion", 17))
    for e in IDS:
        ps[e] = grab(EW + "/%s.blend" % e, [front[e], ("idle", 0)])
    empty_scene()
    studio(2800, 1010, 96, bg=(.16, .15, .20))
    ground(200, z=0)
    for i, e in enumerate(IDS):
        m = elite_material(e, hexc(TEAMC[e]))
        x = (i - 3.5) * 2.85
        place(ps[e][0], m, (x, 2.2, 0), 14)
        place(ps[e][1], m, (x, -5.2, 0), 200)
    cam = camera()
    a = math.radians(24)
    look(cam, Vector((0, -1.4 - math.cos(a) * 60, 2.0 + math.sin(a) * 60)), (0, -1.4, 2.0), ortho=23.4)
    cam.data.sensor_fit = "HORIZONTAL"
    render(DST + "/1_八隻並排特寫.png")
if A[0] == "game":
    ps = {}
    act = dict(bull=("bull_charge", 4), net=("attack_1", 6), spin=("spin_loop", 3), wall=("wall_hold", 6), triple=("run", 5), crack=("crack_ready", 20), spear=("idle", 0), champion=("idle", 0))
    for e in IDS:
        ps[e] = grab(EW + "/%s.blend" % e, [act[e]])[0]
    fo = [("idle", 0), ("run", 4), ("attack_1", 7), ("run", 12), ("leap_air", 2), ("attack_3", 9), ("idle", 20), ("run", 8), ("attack_2", 6), ("hit", 3)]
    gl = grab(WORK + "/anim.blend", fo)
    empty_scene()
    studio(2532, 1170, 64)
    ground(120)
    pos = dict(bull=(-7.4, 3.0, 60), net=(-3.0, 4.4, 10), spin=(2.4, 4.2, 0), wall=(7.6, 3.4, -30), triple=(-7.6, -2.6, 100), crack=(-2.8, -2.4, 24), spear=(2.6, -3.0, -40), champion=(7.4, -2.4, -20))
    for e in IDS:
        x, y, r = pos[e]
        place(ps[e], elite_material(e, hexc(TEAMC[e])), (x, y, 0), r)
    pal = ["2ecc40", "d7191c", "1f5fe0", "ff7a00", "8e2fd0", "f7f4ee", "26262e", "12c4cf", "ff4fa8", "1d5c3a"]
    spots = [(0, .4, 0), (-5.2, .6, 80), (4.9, .8, -70), (-10.6, .4, 90), (10.6, .6, -90), (-5.2, -4.9, 150), (0, -5.0, 170), (5.0, -4.9, -140), (-5.6, 5.6, 20), (5.0, 6.0, -20)]
    for f_, p, (x, y, r), c in zip(fo, gl, spots, pal):
        place(p, elite_material("g" + c, hexc(c), OUT + "/gladiator_base.png", OUT + "/gladiator_mask.png"), (x, y, 0 if f_[0] != "leap_air" else .8), r)
    cam = camera()
    game_cam(cam, (0, 0, .5), 15.0)
    render(DST + "/2_遊戲實際大小.png")
if A[0] == "icons":
    for e in IDS:
        p = grab(EW + "/%s.blend" % e, [("idle", 0)])[0]
        empty_scene()
        studio(512, 512, 96, transparent=True, sun=3.4, amb=.8)
        k = ELITES[e]["k"]
        place(p, elite_material(e, hexc(TEAMC[e])), (0, 0, 0), 34, skip=("Sword", "Sword_L", "Shield"))
        cam = camera()
        look(cam, (0, -20, 5.5 + 1.80 * k), (0, 0, 1.80 * k), ortho=1.34 * k)
        render(ELITE_OUT + "/icons/%s.png" % e)
