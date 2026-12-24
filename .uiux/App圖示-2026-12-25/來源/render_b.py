import sys,os; sys.dont_write_bytecode=True; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); from models import *
import json, numpy as np
from bpy_extras.object_utils import world_to_camera_view
Q=int(os.environ.get('Q','1024')); s=reset(Q,int(os.environ.get('S','160'))); world((.30,.26,.5),.35)
m=sword_mats(M()); m['eye']=glow('eye',(1,.40,.03),1.25); h=hero(emis=.34,val=1.3,sat=1.15); rig=h['GladiatorRig']
hc=[Vector(c) for c in h['Helmet'].bound_box]; lo=Vector([min(c[i] for c in hc) for i in range(3)]); hi=Vector([max(c[i] for c in hc) for i in range(3)])
print('HELM',lo,hi)
rest={b.name:b.matrix_local.copy() for b in rig.data.bones}
pose(rig,'leap_slam',float(os.environ.get('F','2.3'))); freeze(rig)
X=(1,0,0)
def e(k,d): return float(os.environ.get(k,d))
rot(rig,'hips',X,e('PITCH',5)); 
for b,a in (('upperleg.l',e('UL',-75)),('lowerleg.l',e('LL',95)),('upperleg.r',e('UR',2)),('lowerleg.r',e('LR',-20)),('foot.l',-25),('foot.r',-30),('cloth_b',-45),('cloth_f',-20),('head',e('HD',-25))): rot(rig,b,X,a)
def vw(o):
    ev=o.evaluated_get(bpy.context.evaluated_depsgraph_get()); return np.array([list(ev.matrix_world@v.co) for v in ev.data.vertices])
# 換成高精度的頭盔與大劍
hb=rig.matrix_world@rig.pose.bones['head'].matrix@rest['head'].inverted()
H=helmet(m); crest(m,H); k=.205
H.matrix_world=hb@Matrix.Translation((0,-.015,1.80))@Matrix.Rotation(math.radians(0),4,'X')@Matrix.Scale(k*e('HS',1.12),4)
h['Helmet'].hide_render=True
V=vw(h['Sword']); hand=np.array(rig.matrix_world@rig.pose.bones['handslot.r'].matrix.translation)
tip=V[np.argmax(((V-hand)**2).sum(1))]; d=Vector(tip-hand).normalized()
_,_,vt=np.linalg.svd(V-V.mean(0)); nrm=Vector(vt[2]); xa=nrm.cross(d).normalized(); nrm=d.cross(xa).normalized()
W=sword(m,L=4.7,W=.62); sc=e('SS',0.29)
W.matrix_world=Matrix.Translation(Vector(hand)+d*(.55*sc))@Matrix((xa,-nrm*-1 if False else nrm,d)).transposed().to_4x4()@Matrix.Scale(sc,4)
h['Sword'].hide_render=True
light((-4,-1,5),(0,0,1),(1,.86,.62),560,1.5); light((3,2.5,3),(0,0,1),(1,.50,.15),700,1.5); light((0,3.5,-1),(0,0,1),(1,.35,.10),420,1.5); light((-4,-3,-1.5),(0,0,1),(.55,.65,1),150,3)
az=math.radians(e('AZ',40)); D=6.5
C=Vector((-math.cos(az)*D,-math.sin(az)*D,e('CZ',-1.5))); at=Vector((0,e('AY',-0.62),e('ATZ',0.98)))
c=cam(C,at,e('FOV',23.2),e('ROLL',38)); c.data.shift_y=-.120; c.data.shift_x=-.005; bpy.context.view_layer.update(); shot(HERE+'/算圖/b.png')
P=lambda p:[*world_to_camera_view(s,c,Vector(p))][:2]
tw=W.matrix_world@Vector((0,0,4.7))
json.dump(dict(hand=P(hand),tip=P(tw),guard=P(W.matrix_world.translation)),open(HERE+'/算圖/b.json','w')); print(open(HERE+'/算圖/b.json').read())
