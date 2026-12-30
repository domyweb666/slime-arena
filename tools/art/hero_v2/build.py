"""大頭卡通的主角與四個小兵：把 Tripo 的共用素體（body.glb）與 Sculta 的裝備（gear.glb）裝到「舊骨頭名字、新比例」的骨架上，
十一段動作照舊的換算過來，寫成跟 assets/foes/hero.glb 同樣結構的 glb。要 numpy、Pillow、scipy、numba。
用法：python build.py [--who=recruit]（一個約半分鐘，沒寫就是主角）。做完要跑一次 Godot --headless --import。做法與換回舊的看 README.md。"""
import argparse, io, json, os, struct, subprocess, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
FOES = HERE + "../../../assets/foes/"
sys.path.insert(0, HERE + "../motion")
import face as facing

# ---------- 角色表：做別的角色就加一行（零件名看 gear.glb、heads/parts.glb） ----------
# outfit：網格 → [(零件, 怎麼跟著身體)]。骨頭名＝整塊跟著那根骨頭；"skin"＝貼著皮膚彎；"cape"＝披風；"hold"＝握在右手；"arm"＝綁在左前臂的盾。
#   頭髮鬍子併進 Body，頭盔噴飛才會留在頭上；臉上的東西放 Face，遊戲看到 no_outline 就不描黑邊。Eyes 是盔上的眼睛，遊戲把它掛在頭盔底下，盔飛掉就一起收起來。
# hold：two＝兩手握，one＝單手、右臂往外張開 open 度，左拳擺在 left（素體站姿的位置）。
# flap：盔的護耳太長會跟大鬍子打架時用（多高以下, 縮成幾倍長, 前緣往後收多少）。
# head：整顆頭換成 heads/<名字>_head.glb（newhead.py）。place＝（大小, 往前, 高度, 抬頭幾度）；face＝臉的範圍（最後面, 半寬, 最低, 最高），這裡不描黑邊、貼圖最細；
#   tone＝[(貼圖原本的顏色, 要變成的顏色)]，皮膚、毛髮、眼白各一對；lift＜1 把烤進去的陰影拉淡，rich 是彩度。
#   fur＝貼圖裡毛髮的顏色，分得出哪裡是鬍子頭髮。under＝多高以上的頭髮要壓進盔裡；bend＝(軸的往前, 高度, 幾度)：這點以下、前面的鬍子往前翹，才不會插進胸口；sweep＝(離中間多遠以外, 往前推幾倍)：兩側的鬍子往前掃，才不會從盔的護耳穿出來；slim＝脖子收細幾成，不頂到斜披布；trim＝臉以外減掉幾面。
# steep：站著時把長桿往 toward 那個方向扳幾度。open、left 可以寫成 {"": 平常, "run": 跑步} 照動作分。grip：這段動作的握把再移幾公尺（武器卡到身體時用）。
# fit：頭盔（放寬, 放高, 上移, 往前），頭跟主角不一樣大才要。
FREE, GUARD, LOW = (.27, .45, .07), (.32, .56, .195), (.43, .41, .10)     # 放鬆、舉盾、盾放低露出臉
CAST = {
    "hero": dict(out="hero_v2", skin="body", grip={"victory": (-.10, 0, .10)}, outfit={
        "Body": [("strap", "skin")],
        "Helmet": [("helm_roman", "head"), ("crest", "head")],
        "Pauldron_L": [("pauldron", "pauldron.l")],
        "Sword": [("sword", "hold")],
    }),      # 披風 2026-12-30 拿掉（多米：配件太多不好認，留羽冠）；要加回來：  "Cape": [("cape_roll", "skin"), ("cape", "cape")],
    "recruit": dict(hold="one", grip={"run": (-.05, -.12, .1), "victory": (-.15, 0, .12)}, outfit={
        "Body": [("neckerchief", "skin")], "Face": [],
        "Helmet": [("pot", "head")], "Sword": [("short", "hold")],
    }, fit=(1.03, 1, .012, 0), head=dict(place=(.37, -.012, .878, 0), face=(.02, .087, .752, .985), lift=.94, fur=(200, 142, 74), under=.86,
        tone=[((212, 157, 118), (242, 153, 118)), ((219, 160, 92), (212, 138, 52)), ((228, 215, 200), (250, 242, 228)), ((100, 58, 38), (70, 34, 18)), ((75, 120, 150), (72, 142, 205))])),
    "shield": dict(hold="one", left={"": GUARD, "leap_start": LOW, "leap_air": LOW, "victory": LOW, "hit": LOW}, outfit={
        "Body": [("strap", "skin"), ("hair_shield", "head")], "Face": [("face_shield", "head")],
        "Helmet": [("bucket", "head")], "Eyes": [("eyes", "head")], "Sword": [("short", "hold")], "Shield": [("shield", "arm")],
    }, fit=(1.10, .98, .030, 0)),
    "lancer": dict(steep=24, toward=(0, 1, 0), open=0, grip={"idle": (0, -.04, .2)}, outfit={
        "Body": [("drape", "skin")], "Face": [],
        "Helmet": [("cone", "head")], "Sword": [("spear", "hold")],
    }, fit=(1, 1, .045, -.012), head=dict(place=(.385, -.012, .839, 0), face=(.02, .072, .765, .985), lift=.94, fur=(85, 48, 32), slim=.36, bend=(.10, .765, 40),
        tone=[((200, 145, 114), (208, 126, 82)), ((130, 98, 84), (112, 68, 46)), ((78, 44, 29), (46, 22, 13)), ((225, 220, 210), (250, 244, 232)), ((95, 125, 40), (108, 158, 40))])),
    "bomber": dict(hold="one", grip={"idle": (-.05, -.02, .08), "run": (-.12, 0, 0)}, open={"": 74, "run": 40, "attack_2": 95, "leap_start": 118, "leap_air": 118, "leap_slam": 70, "victory": 105}, outfit={
        "Body": [("sling", "skin")], "Face": [],
        "Helmet": [("cap", "head"), ("goggles", "head")], "Barrel": [("barrel", "chest")], "Sword": [("bomb", "hold")],
    }, fit=(1.07, 1, .050, -.012), flap=(.94, .55, .085), head=dict(place=(.40, 0, .838, 0), face=(.02, .078, .762, .96), lift=.94, fur=(180, 72, 38), bend=(.07, .775, 24), sweep=(.085, .45), trim=300,
        tone=[((220, 170, 150), (240, 146, 106)), ((230, 192, 174), (252, 170, 128)), ((225, 220, 210), (250, 244, 232)), ((210, 182, 146), (240, 222, 192))])),
}
BONE = {"Helmet": "head", "Pauldron_L": "pauldron.l", "Sword": "handslot.r", "Cape": "chest", "Shield": "lowerarm.l", "Barrel": "chest"}   # 倒下時跟著哪根骨頭噴飛；沒寫的留在身上

ASK = argparse.ArgumentParser()
ASK.add_argument("--who", default="hero", choices=list(CAST), help="角色表裡的哪一個")
ASK.add_argument("--body", help="素體，骨架要跟 body.glb 一樣")
ASK.add_argument("--gear", default=HERE + "gear.glb", help="零件")
ASK.add_argument("--moves", default=FOES + "hero.glb", help="骨頭名字與動作從哪個舊模型來")
ASK.add_argument("--out", help="assets/foes/ 底下的模型檔名")
ASK.add_argument("--skin", help="貼圖檔名的開頭：<skin>_base.png、<skin>_mask.png")
ASK.add_argument("--plain", action="store_true", help="動作照舊的，不加大")
ARGS = ASK.parse_args()
WHO = CAST[ARGS.who]; HERO = ARGS.who == "hero"
OLD, OUT, SKIN = ARGS.moves, ARGS.out or WHO.get("out", ARGS.who + "_v2"), ARGS.skin or WHO.get("skin", ARGS.who)
BODY = ARGS.body or HERE + ("body.glb" if HERO else "heads/%s.glb" % ARGS.who)
OUTFIT, HOLD = WHO["outfit"], WHO.get("hold", "two")
TEXTURE = 1024 if HERO or "head" in WHO else 512                 # 對手在遊戲的距離看不出差別，手機比較省；換過頭的臉要清楚，用大張

# ---------- 樣張定案的數字（design/裝備系統樣張-1228/gear_puppet.gd、puppet_look.gd） ----------
SIZE = 2.04                                                      # 素體總高 1.0 → 公尺
TURN = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float)       # 素體面向 +X，遊戲面向 +Z
LIFT = 31.0                                                      # 抬頭幾度，俯角 42 度才看得到眼睛
SWING = {"run": 26.0, "leap_start": 10.0, "leap_air": 24.0}      # 披風往後飄幾度
FLUTTER = {"run": 4.0, "leap_air": 4.0, "idle": 1.5, "victory": 1.5}
UPRIGHT = (6.0, 14.0)                                            # 跳起來舉劍：頭變大了，劍往後仰會穿過頭盔。最多只准仰到「往前 6 度」，再往右手邊歪 14 度讓出臉
CHEST, OPEN = np.array([0, .645, .03]) * SIZE, 42.0              # 胸口（左拳的位置從這裡量）；單手拿東西時右臂往外張開幾度，才不會遮住臉
PIN = np.array([0, 0.765, -0.15]) * SIZE                         # 披風掛在脖子後面這一點
HINGE = np.array([0, 0.58, 0]) * SIZE                                          # 披風的骨頭放在身體裡面：放在背後的話，布娃娃仰躺時會沉到地下

# 新骨架的骨頭放在素體哪根骨頭的位置；旋轉照舊的，所以動作可以直接搬。
# 胸口放在 Spine1：布娃娃用胸口到肩膀的連線算上半身的方向，放在 Spine2 離肩膀只有 12 公分，會亂甩。
AT = {"hips": "Hips", "spine": "Spine", "chest": "Spine1", "head": "Head"}
# 素體的骨頭 → 舊名（兩個名字＝各分一半）。
MAP = {"Hips": ["hips"], "Spine": ["spine"], "Spine1": ["spine", "chest"], "Spine2": ["chest"], "Neck": ["chest", "head"], "Head": ["head"], "HeadTop_End": ["head"]}
for S, s in (("Left", ".l"), ("Right", ".r")):
    AT.update({"shoulder" + s: S + "Shoulder", "upperarm" + s: S + "Arm", "lowerarm" + s: S + "ForeArm", "wrist" + s: S + "Hand", "hand" + s: S + "Hand",
               "pauldron" + s: S + "Arm", "upperleg" + s: S + "UpLeg", "lowerleg" + s: S + "Leg", "foot" + s: S + "Foot", "toes" + s: S + "ToeBase"})
    MAP.update({S + "Shoulder": ["shoulder" + s], S + "Arm": ["upperarm" + s], S + "ForeArm": ["lowerarm" + s], S + "Hand": ["hand" + s],
                S + "UpLeg": ["upperleg" + s], S + "Leg": ["lowerleg" + s], S + "Foot": ["foot" + s], S + "ToeBase": ["toes" + s], S + "Toe_End": ["toes" + s]})
TORSO = ["hips", "spine", "chest", "head", "shoulder.l", "shoulder.r"]

DT = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        b = open(path, "rb").read(); n = struct.unpack_from("<I", b, 12)[0]
        self.j, self.b = json.loads(b[20:20 + n]), b[28 + n:]
        self.nodes = self.j["nodes"]
        self.name = {n["name"].split(":")[-1]: i for i, n in enumerate(self.nodes)}
        self.up = {c: i for i, n in enumerate(self.nodes) for c in n.get("children", [])}
    def view(self, i):
        a = self.j["accessors"][i]; v = self.j["bufferViews"][a["bufferView"]]; assert not v.get("byteStride")
        return np.frombuffer(self.b, DT[a["componentType"]], a["count"] * NC[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
    def mesh(self, node):
        p = self.j["meshes"][self.nodes[node]["mesh"]]["primitives"][0]
        return {k: self.view(v).copy() for k, v in p["attributes"].items()}, self.view(p["indices"]).reshape(-1).astype(int)
    def world(self, i, pose={}):
        """每個節點的（旋轉, 位置）；縮放都是 1，不管。"""
        n = self.nodes[i]; r = mat(pose.get((i, "rotation"), n.get("rotation", [0, 0, 0, 1]))); t = np.array(pose.get((i, "translation"), n.get("translation", [0, 0, 0])), float)
        if i not in self.up: return r, t
        R, T = self.world(self.up[i], pose); return R @ r, R @ t + T


def mat(q):
    x, y, z, w = np.array(q, float) / np.linalg.norm(q)
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
def quat(m):
    k = np.array([[m[0,0]-m[1,1]-m[2,2], 0, 0, 0], [m[0,1]+m[1,0], m[1,1]-m[0,0]-m[2,2], 0, 0], [m[0,2]+m[2,0], m[1,2]+m[2,1], m[2,2]-m[0,0]-m[1,1], 0], [m[2,1]-m[1,2], m[0,2]-m[2,0], m[1,0]-m[0,1], m.trace()]]) / 3
    return np.linalg.eigh(k)[1][:, -1]
def unit(v): return v / np.linalg.norm(v)
def spin(axis, deg):
    a = np.radians(deg) / 2; return mat([*(unit(axis) * np.sin(a)), np.cos(a)])
def swing(a, b):
    """把 a 轉到 b 的最短旋轉。"""
    a, b = unit(a), unit(b); return mat([*np.cross(a, b), 1 + a @ b])
def frame(along, up):
    y = unit(along); x = unit(np.cross(y, up)); return np.stack([x, y, np.cross(x, y)], 1)
def m4(r, t=(0, 0, 0)):
    m = np.eye(4); m[:3, :3] = r; m[:3, 3] = t; return m

old, body, gear, heads = Glb(OLD), Glb(BODY), Glb(ARGS.gear), Glb(HERE + "heads/parts.glb")
ids = {n: i for n, i in old.name.items() if "mesh" not in old.nodes[i]}
oldrest = {n: old.world(i) for n, i in ids.items()}
trip = {n: (TURN @ body.world(i)[0], TURN @ body.world(i)[1] * SIZE) for n, i in body.name.items()}   # 素體站姿，遊戲的方向、公尺

# ---------- 一、新骨架的靜止姿勢 ----------
# 素體的四肢先擺成舊模型靜止的方向，再把舊骨頭放到那些關節上。
fix = {}
for S, s in (("Left", ".l"), ("Right", ".r")):
    for a, b, c, d in (("Arm", "ForeArm", "upperarm", "lowerarm"), ("ForeArm", "Hand", "lowerarm", "wrist"), ("UpLeg", "Leg", "upperleg", "lowerleg"), ("Leg", "Foot", "lowerleg", "foot")):
        fix[S + a] = swing(trip[S + b][1] - trip[S + a][1], oldrest[d + s][1] - oldrest[c + s][1])
sword, _ = old.mesh(old.name["Sword"]); slotR, slotT = oldrest["handslot.r"]
tip = sword["POSITION"][np.argmax(np.linalg.norm(sword["POSITION"] - slotT, axis=1))]
blade = slotR.T @ unit(tip - slotT)                              # 劍尖在掛點座標裡的方向
for S, s in (("Left", ".l"), ("Right", ".r")):
    mine = frame(trip[S + "Hand"][1] - trip[S + "ForeArm"][1], trip[S + "HandIndex1"][1] - trip[S + "HandPinky1"][1])
    fix[S + "Hand"] = frame(oldrest["wrist" + s][1] - oldrest["lowerarm" + s][1], oldrest["handslot" + s][0] @ blade) @ mine.T

posed = {}
def pose(n):
    """素體這根骨頭擺成舊靜止方向之後的（轉了多少, 位置）。"""
    if n not in posed:
        i = body.name[n]; p = body.nodes[body.up[i]]["name"].split(":")[-1]
        if p not in trip or n == "Hips" or p == "Armature": posed[n] = (np.eye(3), trip[n][1])
        else:
            R, T = pose(p); posed[n] = (fix.get(n, np.eye(3) if n in MAP else R), T + R @ (trip[n][1] - trip[p][1]))
    return posed[n]
newat = {b: pose(t)[1] for b, t in AT.items()}
grip = {}
for S, s in (("Left", ".l"), ("Right", ".r")):
    grip[s] = sum(pose(S + "Hand" + f)[1] for f in ("Middle2", "Middle4", "Thumb2")) / 3    # 握拳的中心
    newat["handslot" + s] = grip[s]
newat["cloth_b"] = HINGE
newat["cloth_f"] = newat["hips"] + oldrest["cloth_f"][1] - oldrest["hips"][1]
newat["root"] = np.zeros(3)
chain = ["root", "hips", "spine", "chest", "head"] + [b + s for s in (".l", ".r") for b in ("shoulder", "pauldron", "upperarm", "lowerarm", "wrist", "hand", "handslot", "upperleg", "lowerleg", "foot", "toes")] + ["cloth_f", "cloth_b"]
assert sorted(chain) == sorted(n for n in ids if n != "GladiatorRig")
parent = {b: old.nodes[old.up[ids[b]]]["name"] for b in chain}
rest = {b: (oldrest[b][0], newat[b]) for b in chain}; rest["GladiatorRig"] = (np.eye(3), np.zeros(3))
offset = {b: rest[parent[b]][0].T @ (rest[b][1] - rest[parent[b]][1]) for b in chain}

# ---------- 二、動作 ----------
ratio = rest["upperleg.l"][1][1] / oldrest["upperleg.l"][1][1]
print("髖關節 %.3f 公尺（舊的 %.3f）" % (rest["upperleg.l"][1][1], oldrest["upperleg.l"][1][1]))
miss = 0.0

def by_clip(what, clip, usual):
    """角色表裡可以寫一個值，也可以照動作分：{"": 平常, "run": 跑步}。"""
    v = WHO.get(what, usual); return v.get(clip, v[""]) if isinstance(v, dict) else v

ROLL = None                                                      # 站著時左前臂相對上半身的方向：每一格都照這個擺，盾才不會翻平

def left_free(clip, rot, at, was_hand):
    """單手的人：左拳要到哪、上半身的方向（只留左右轉，前傾跟三成）。"""
    lean = rot["chest"] @ rest["chest"][0].T; front = lean @ [0, 0, 1.0]
    flat = spin(np.array([0, 1.0, 0]), np.degrees(np.arctan2(front[0], front[2]))); v = quat(flat.T @ lean); v = v if v[3] >= 0 else -v
    part = 2 * np.degrees(np.arctan2(np.linalg.norm(v[:3]), v[3])); body_ = flat @ (spin(v[:3], part * .3) if part > .01 else np.eye(3))
    fist = at["chest"] + lean @ (CHEST - rest["chest"][1]) + body_ @ (np.array(by_clip("left", clip, FREE)) * SIZE - CHEST)
    return fist - was_hand @ offset["handslot.l"], body_

def set_fore(rot, at, body_):
    """左前臂不要自己打轉，手掌照素體自己的樣子接在前臂上。"""
    global ROLL
    if ROLL is None: ROLL = body_.T @ rot["lowerarm.l"]
    fore = body_ @ ROLL; rot["lowerarm.l"] = swing(fore @ offset["wrist.l"], at["wrist.l"] - at["lowerarm.l"]) @ fore
    bare = rot["lowerarm.l"] @ rest["lowerarm.l"][0].T @ pose("LeftForeArm")[0] @ pose("LeftHand")[0].T
    for b in ("wrist.l", "hand.l", "handslot.l"): rot[b] = bare @ rest[b][0]

def forward(rot, hips, cape=None):
    at = {"GladiatorRig": np.zeros(3)}
    for b in chain:
        at[b] = at[parent[b]] + (rot[parent[b]] @ offset[b])
        if b == "hips": at[b] = hips
        if b == "cloth_b" and cape is not None: at[b] = cape(at)
    return at

def frame_pose(clip, w, t, length):
    global miss
    was = {b: w[b] for b in chain}
    rot = {b: was[b][0] for b in chain}; rot["GladiatorRig"] = np.eye(3)
    turn = rot["head"] @ rest["head"][0].T
    rot["head"] = spin(turn[:, 0], -LIFT * (0.3 if clip == "victory" else 1)) @ rot["head"]
    for s in (".l", ".r"): rot["pauldron" + s] = rot["shoulder" + s] @ rest["shoulder" + s][0].T @ rest["pauldron" + s][0]   # 肩甲固定在肩膀上
    apart = was["handslot.l"][1] - was["handslot.r"][1]
    if not HERO:
        out_ = spin(np.array([0, 1.0, 0]), -by_clip("open", clip, OPEN)); apart = out_ @ apart
        for b in ("upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r"): rot[b] = out_ @ rot[b]
    if clip == "idle" and "steep" in WHO:
        pole_ = rot["handslot.r"] @ blade; up_ = spin(np.cross(pole_, unit(np.array(WHO["toward"]))), WHO["steep"]); apart = up_ @ apart
        for b in ("wrist.r", "hand.r", "handslot.r", "wrist.l", "hand.l", "handslot.l"): rot[b] = up_ @ rot[b]
    if HOLD == "two" and clip.startswith("leap_"):
        d = was["handslot.r"][0] @ blade; back = np.degrees(np.arctan2(d[2], d[1])); up = max(UPRIGHT[0] - back, 0) if back > -150 else 0
        fixup = spin(np.array([0, 0, 1.0]), UPRIGHT[1] * min(up / 40, 1)) @ spin(np.array([1.0, 0, 0]), up)
        apart = fixup @ apart
        for b in ("wrist.r", "hand.r", "handslot.r", "wrist.l", "hand.l", "handslot.l"): rot[b] = fixup @ rot[b]
    chest = rot["chest"] @ rest["chest"][0].T
    wind = SWING.get(clip, 0) + FLUTTER.get(clip, 0) * np.sin(2 * np.pi * t / length)
    blow = chest @ spin(np.array([1.0, 0, 0]), wind)
    rot["cloth_b"] = blow @ rest["cloth_b"][0]
    cape = lambda at: at["chest"] + chest @ (PIN - rest["chest"][1]) + blow @ (HINGE - PIN)
    hips = rest["hips"][1] + (was["hips"][1] - oldrest["hips"][1]) * ratio
    at = forward(rot, hips, cape)
    # 左手彎到握住劍柄：兩隻手的距離照舊的。
    goal = at["handslot.r"] + apart - rot["hand.l"] @ offset["handslot.l"]
    if HOLD == "one": goal, body_ = left_free(clip, rot, at, rot["hand.l"])
    s, e, h = at["upperarm.l"], at["lowerarm.l"], at["wrist.l"]
    a, b = np.linalg.norm(e - s), np.linalg.norm(h - e)
    way = goal - s; far = np.clip(np.linalg.norm(way), abs(a - b) + .001, a + b - .001); miss = max(miss, abs(far - np.linalg.norm(way))); way = unit(way)
    pole = unit((e - s) - way * ((e - s) @ way)); along = (a * a - b * b + far * far) / (2 * far)
    elbow = s + way * along + pole * np.sqrt(max(a * a - along * along, 0)); end = s + way * far
    rot["upperarm.l"] = swing(e - s, elbow - s) @ rot["upperarm.l"]
    rot["lowerarm.l"] = swing(h - e, end - elbow) @ rot["lowerarm.l"]
    rot["wrist.l"] = rot["hand.l"]
    if HOLD == "one": set_fore(rot, forward(rot, hips, cape), body_)
    return rot, forward(rot, hips, cape)

def old_pose(an, k):
    keys = {(c["target"]["node"], c["target"]["path"]): old.view(an["samplers"][c["sampler"]]["output"]) for c in an["channels"]}; many = max(map(len, keys.values()))
    now = {key: (v[k] if len(v) == many else v[0]) for key, v in keys.items()}; return {b: old.world(ids[b], now) for b in chain}
if HOLD == "one":                                                # 站著的那一格先算：左前臂的方向、盾掛的角度都照它
    calm, calm_at = frame_pose("idle", old_pose(next(a for a in old.j["animations"] if a["name"] == "idle"), 9), .3, 2.0)

clips = {}
for an in old.j["animations"]:
    keys = {(c["target"]["node"], c["target"]["path"]): old.view(an["samplers"][c["sampler"]]["output"]) for c in an["channels"]}
    times = max((old.view(s["input"]).reshape(-1) for s in an["samplers"]), key=len)
    poses = [];
    for k, t in enumerate(times):
        now = {key: (v[k] if len(v) == len(times) else v[0]) for key, v in keys.items()}
        poses.append(frame_pose(an["name"], {b: old.world(ids[b], now) for b in chain}, t, times[-1]))
    clips[an["name"]] = (times, poses)
print("左手最遠差 %.3f 公尺沒碰到劍柄" % miss)

# ---------- 三、網格 ----------
order = [old.nodes[k]["name"] for k in old.j["skins"][0]["joints"]]; idx = {b: i for i, b in enumerate(order)}
flat = [m4(*rest[b]) for b in order]
bind = [np.linalg.inv(m) for m in flat]                          # 裝備：網格就是靜止姿勢
B, BI = body.mesh(next(i for i, n in enumerate(body.nodes) if "mesh" in n))
names = [body.nodes[k]["name"].split(":")[-1] for k in body.j["skins"][0]["joints"]]
def to_old(n):
    if n in MAP: return MAP[n]
    assert "Hand" in n, n
    return ["hand.l" if n.startswith("Left") else "hand.r"]
def unit_rows(v): return v / np.linalg.norm(v, axis=1, keepdims=True)
def picture(box):
    v = box.j["bufferViews"][box.j["images"][0]["bufferView"]]; return Image.open(io.BytesIO(box.b[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])).convert("RGB")
def fitted(P, N):
    """頭盔照角色表的 fit 放寬、墊高。"""
    if "fit" not in WHO: return P, N
    if "flap" in WHO:
        y0, short, back = WHO["flap"]; Q = P / SIZE; k = np.clip((y0 - Q[:, 1]) / .06, 0, 1); k = k * k * (3 - 2 * k); P = np.c_[Q[:, 0], np.where(Q[:, 1] < y0, y0 - (y0 - Q[:, 1]) * short, Q[:, 1]), Q[:, 2] - back * k * np.clip((Q[:, 2] + .06) / .14, 0, 1)] * SIZE
    wide, high, up, ahead = WHO["fit"]; k = np.array([wide, high, wide]); top = np.array([0, .9, 0]) * SIZE; return top + (P - top) * k + np.array([0, up, ahead]) * SIZE, unit_rows(N / k)
def weights(B):
    full = np.zeros((len(B["POSITION"]), len(order)))
    for k in range(4):
        for v, (j, w) in enumerate(zip(B["JOINTS_0"][:, k], B["WEIGHTS_0"][:, k])):
            bs = to_old(names[j])
            for b in bs: full[v, idx[b]] += w / len(bs)
    return full
PAINT, SHELL = picture(body), {"Body": BI}                       # 素體的貼圖；素體的三角形分給哪個網格
if "head" in WHO:
    import newhead; B0 = B                                       # 貼著皮膚彎的零件還是照原本的身體，新的下巴才不會把領巾帶著跑
    raw = Glb(HERE + "heads/%s_head.glb" % ARGS.who); H, HI = raw.mesh(next(i for i, n in enumerate(raw.nodes) if "mesh" in n)); hats, k = [], 0
    for name, _ in OUTFIT["Helmet"]:                             # 頭髮照頭盔推之前、推之後兩個位置都壓：露出來的瀏海才不會翹起來，後腦也不會穿出去
        G, I = gear.mesh(gear.name[name]); P, N = fitted(G["POSITION"].astype(float) * SIZE, G["NORMAL"].astype(float))
        for p in (P, facing.push_back(ARGS.who, P, N)[0]): hats.append((p / SIZE @ TURN, I.reshape(-1, 3) + k)); k += len(p)
    B, BI, PAINT, front = newhead.swap(B, BI, PAINT, H, HI, picture(raw), names, WHO["head"], (np.concatenate([h[0] for h in hats]), np.concatenate([h[1] for h in hats])))
    BARE = B0["POSITION"] @ TURN.T * SIZE, weights(B0)
    SHELL = {"Body": BI[~front].reshape(-1), "Face": BI[front].reshape(-1)}
# 身體：網格留在素體自己的站姿，綁定矩陣負責轉到新的靜止姿勢（跟樣張一模一樣，不會多扭一次）。
skin = list(bind)
for t, bs in MAP.items():
    if len(bs) == 1 and t in names and not t.endswith("_End"):
        R, T = pose(t); skin[idx[bs[0]]] = bind[idx[bs[0]]] @ m4(R, T - R @ trip[t][1])
def four(W):
    top = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, top, 1); w /= w.sum(1, keepdims=True); top[w <= 0] = 0
    return top.astype("<u2"), w.astype("<f4")
flesh, full = B["POSITION"] @ TURN.T * SIZE, weights(B)
if "head" not in WHO: BARE = flesh, full

def part(name, how):
    box = gear if name in gear.name else heads; G, I = box.mesh(box.name[name]); P, N = G["POSITION"].astype(float) * SIZE, G["NORMAL"].astype(float); W = np.zeros((len(P), len(order)))
    if (name, how) in OUTFIT["Helmet"]:
        P, N = fitted(P, N)
        if name == "bucket": P[:, 1] = np.where((P[:, 1] > 1.78) & (P[:, 1] < 1.92) & (P[:, 2] > .17) & (np.abs(P[:, 0]) < .27), 1.86 + (P[:, 1] - 1.86) * 1.9, P[:, 1])   # 桶盔的眼縫（連外框）上下拉高
        P, N = facing.push_back(ARGS.who, P, N)
    if how == "hold":
        R, T = rest["handslot.r"]; P, N = P @ R.T + T, N @ R.T; W[:, idx["handslot.r"]] = 1
    elif how == "arm":                                           # 盾：站著的時候是直的、朝前偏左一點，之後跟著前臂走
        T = calm_at["lowerarm.l"] * .28 + calm_at["wrist.l"] * .72 + np.array([.105, 0, .14]) * SIZE; R = spin(np.array([0, 1.0, 0]), 14)
        S = rest["lowerarm.l"][0] @ calm["lowerarm.l"].T; P, N = (P @ R.T + T - calm_at["lowerarm.l"]) @ S.T + rest["lowerarm.l"][1], N @ R.T @ S.T; W[:, idx["lowerarm.l"]] = 1
    elif how == "skin":
        flesh, full = BARE; good = np.isin(full.argmax(1), [idx[b] for b in TORSO]); only = np.zeros(len(order)); only[[idx[b] for b in TORSO]] = 1
        d = ((P[:, None] - flesh[good][None]) ** 2).sum(2) / SIZE ** 2
        W = np.where(d < .0064, 1 / (d + .0002) ** 2, 0) @ (full[good] * only); W[W.sum(1) == 0, idx["chest"]] = 1
    elif how == "cape":
        k = np.clip((PIN[1] - P[:, 1]) / .28, 0, 1); k = k * k * (3 - 2 * k); W[:, idx["chest"]] = 1 - k; W[:, idx["cloth_b"]] = k
    else: W[:, idx[how]] = 1
    if name == "barrel": P = P + [0, -.05, -.10]                    # 頭放大後，後腦才不會卡進桶子裡
    if how == "pauldron.l": P[:, 0] = np.maximum(P[:, 0], .004)    # 遊戲看「整件都在左邊」認得它是左肩甲
    return P, N, G["TEXCOORD_0"], G["COLOR_0"].astype("<f4"), W, I

def slot_eyes():
    """盾兵眼縫裡的一對白眼睛：上緣往鼻子斜下去（兇），中間一顆黑眼珠。頂點色的透明度 .85＝直接用這個顏色，不打光。"""
    P, N, C, I = [], [], [], []; many = 16; a = np.arange(many) * 2 * np.pi / many
    for side in (-1, 1):
        out_, along = unit(np.array([side * .45, 0, .89])), unit(np.array([.89, 0, -side * .45]))
        for wide, high, shift, ahead, color in EYES:
            shift = -side * shift; x, y = np.cos(a) * wide, np.sin(a) * high; y = np.minimum(y, .024 + (x + shift) * side * .30)
            rim = np.array([side * .140, 1.855, .325]) + out_ * ahead + np.outer(x + shift, along) + np.outer(y, [0, 1.0, 0]); first = sum(map(len, P))
            P.append(np.r_[rim, [rim.mean(0) + out_ * .010]]); N.append(np.tile(out_, (many + 1, 1))); C.append(np.tile(color, (many + 1, 1))); I += [(first + many, first + k, first + (k + 1) % many) for k in range(many)]
    P, N = facing.push_back(ARGS.who, np.concatenate(P), np.concatenate(N)); W = np.zeros((len(P), len(order))); W[:, idx["head"]] = 1
    return P, N, np.full((len(P), 2), -1.0), np.concatenate(C).astype("<f4"), W, np.array(I).reshape(-1)
EYES = [(.082, .058, 0, .040, (1, 1, .97, .85)), (.030, .044, .018, .050, (.05, .04, .05, .85))]     # 眼白、眼珠：半寬, 半高, 往鼻子靠, 離縫多遠, 顏色

meshes = {}
for m, parts in OUTFIT.items():
    got = [part(*p) if p != ("eyes", "head") else slot_eyes() for p in parts]
    if m in SHELL:
        use, tri = (np.arange(len(flesh)), BI) if m == "Body" and "Face" not in SHELL else np.unique(SHELL[m], return_inverse=True)
        got.insert(0, (flesh[use], B["NORMAL"][use] @ TURN.T, B["TEXCOORD_0"][use], np.ones((len(use), 4), "<f4"), full[use], tri.reshape(-1)))
    for k, (P, N, U, C, W, I) in enumerate(got):                 # 標出臉、把頭放大（tools/art/motion/face.py）
        head, share = rest["head"][1], W[:, idx["head"]] / W.sum(1); skinned = U[:, 0] > -.5
        got[k] = (facing.grow(P, share, head), N, U, np.where(skinned[:, None], facing.mark(P, share, head), C).astype("<f4"), W, I)
    base = np.cumsum([0] + [len(g[0]) for g in got])
    J, W = four(np.concatenate([g[4] for g in got]))
    meshes[m] = dict(P=np.concatenate([g[0] for g in got]).astype("<f4"), N=np.concatenate([g[1] for g in got]).astype("<f4"), U=np.concatenate([g[2] for g in got]).astype("<f4"),
                     C=np.concatenate([g[3] for g in got]), J=J, W=W, I=np.concatenate([g[5] + o for g, o in zip(got, base)]))
print("面數", {m: len(g["I"]) // 3 for m, g in meshes.items()}, "共", sum(len(g["I"]) // 3 for g in meshes.values()))

def bent(m, rot, at):
    g = meshes[m]; use = skin if m == "Body" else bind
    M = np.array([m4(rot[b], at[b]) @ use[i] for i, b in enumerate(order)])
    return np.einsum("nk,nkij,nj->ni", g["W"], M[g["J"]], np.c_[g["P"], np.ones(len(g["P"]))])[:, :3]

# 腳底最低點對齊舊模型那一格：腿的比例不一樣，不修會踩進沙裡或浮起來。
soles = {n: old.mesh(old.name[n])[0] for n in ("Body",)}
oldbind = np.array([np.linalg.inv(m4(*oldrest[b])) for b in order])
for an in old.j["animations"]:
    keys = {(c["target"]["node"], c["target"]["path"]): old.view(an["samplers"][c["sampler"]]["output"]) for c in an["channels"]}
    times, poses = clips[an["name"]]; raw = []; low = []
    for k in range(len(times)):
        now = {key: (v[k] if len(v) == len(times) else v[0]) for key, v in keys.items()}
        M = np.array([m4(*old.world(ids[b], now)) for b in order]) @ oldbind; g = soles["Body"]
        raw.append(np.einsum("nk,nkj,nj->n", g["WEIGHTS_0"], M[g["JOINTS_0"]][:, :, 1], np.c_[g["POSITION"], np.ones(len(g["POSITION"]))]).min())
        low.append(bent("Body", *poses[k])[:, 1].min())
    shift = np.maximum(raw, -.03) - low; shift = np.clip(shift, -.2, .2)
    print("%-11s 腳底差 %+.3f ～ %+.3f" % (an["name"], shift.min(), shift.max()))
    for (rot, at), up in zip(poses, shift):
        for b in chain:
            if b != "root": at[b] = at[b] + np.array([0, up, 0])

# ---------- 四、寫檔 ----------
buf = bytearray(); views, accs = [], []
def add(x, typ, comp, target=None, **kw):
    while len(buf) % 4: buf.append(0)
    v = dict(buffer=0, byteOffset=len(buf), byteLength=x.nbytes)
    if target: v["target"] = target
    views.append(v); buf.extend(x.tobytes()); accs.append(dict(bufferView=len(views) - 1, componentType=comp, count=len(x), type=typ, **kw)); return len(accs) - 1
nodes = []
for n in old.nodes:
    if "mesh" in n: continue
    n = json.loads(json.dumps(n)); n.pop("scale", None)
    if n["name"] in offset: n["translation"] = offset[n["name"]].tolist()
    nodes.append(n)
assert len(nodes) == 30 and nodes[29]["name"] == "GladiatorRig"      # 網格的節點排在骨頭後面，骨頭的編號不變
rig = nodes[29]; rig["children"] = [c for c in rig["children"] if c < 29]
ibm = lambda ms: add(np.array(ms).transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4", 5126)
joints = old.j["skins"][0]["joints"]
skins = [dict(joints=joints, inverseBindMatrices=ibm(bind)), dict(joints=joints, inverseBindMatrices=ibm(skin))]
out = []
for m, g in meshes.items():
    at = dict(POSITION=add(g["P"], "VEC3", 5126, 34962, min=g["P"].min(0).tolist(), max=g["P"].max(0).tolist()), NORMAL=add(g["N"], "VEC3", 5126, 34962), TEXCOORD_0=add(g["U"], "VEC2", 5126, 34962),
              COLOR_0=add(g["C"], "VEC4", 5126, 34962), JOINTS_0=add(g["J"], "VEC4", 5123, 34962), WEIGHTS_0=add(g["W"], "VEC4", 5126, 34962))
    out.append(dict(name=m, primitives=[dict(attributes=at, indices=add(g["I"].astype("<u4"), "SCALAR", 5125, 34963), material=0)]))
    rig["children"].append(len(nodes)); nodes.append(dict(name=m, mesh=len(out) - 1, skin=1 if m in SHELL else 0, extras={"bone": BONE.get(m, ""), **({"no_outline": True} if m in ("Face", "Eyes") else {})}))
anims = []
for name, (times, poses) in clips.items():
    ti = add(times.astype("<f4"), "SCALAR", 5126, min=[float(times.min())], max=[float(times.max())]); ch, sa = [], []
    def track(b, path, x):
        sa.append(dict(input=ti, output=add(x.astype("<f4"), "VEC4" if path == "rotation" else "VEC3", 5126), interpolation="LINEAR")); ch.append(dict(sampler=len(sa) - 1, target=dict(node=ids[b], path=path)))
    for b in chain:
        q = np.array([quat(r[parent[b]].T @ r[b]) for r, _ in poses])
        for k in range(1, len(q)):
            if q[k] @ q[k - 1] < 0: q[k] *= -1
        track(b, "rotation", q)
        if b in ("hips", "cloth_b"): track(b, "translation", np.array([r[parent[b]].T @ (a[b] - a[parent[b]]) for r, a in poses]))
    anims.append(dict(name=name, channels=ch, samplers=sa))
j = dict(asset=dict(version="2.0", generator="tools/art/hero_v2/build.py"), scene=0, scenes=old.j["scenes"], nodes=nodes, meshes=out, skins=skins, animations=anims, materials=old.j["materials"], accessors=accs, bufferViews=views)
while len(buf) % 4: buf.append(0)
j["buffers"] = [dict(byteLength=len(buf))]
js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode(); js += b" " * (-len(js) % 4)
open(FOES + OUT + ".glb", "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(buf)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))
PAINT.resize((TEXTURE, TEXTURE), Image.LANCZOS).save(FOES + SKIN + "_base.png", optimize=True)
Image.new("RGB", (4, 4)).save(FOES + SKIN + "_mask.png")                 # 素體沒有隊伍色也沒有反光，全黑
print("寫好", OUT + ".glb", "%.0f KB" % (os.path.getsize(FOES + OUT + ".glb") / 1024))
if not ARGS.plain:   # 動作加大：強度表在 tools/art/motion/exaggerate.py
    made = FOES + OUT + ".glb"
    subprocess.run([sys.executable, HERE + "../motion/exaggerate.py", made, made, "--hold=" + HOLD] + ["--grip=" + json.dumps(WHO.get("grip", {}))] + ([] if HERO else ["--floor"]), check=True, env=dict(os.environ, PYTHONUTF8="1"))
