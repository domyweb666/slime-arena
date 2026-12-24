import sys,os; sys.dont_write_bytecode=True; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); from models import *
Q=int(os.environ.get('Q','1024')); s=reset(Q,int(os.environ.get('S','160'))); world((.20,.22,.55),.45)
m=sword_mats(M()); m['eye']=glow('eye',(1,.40,.03),1.25); random.seed(4)
stone=[paint('st%d'%i,(.30*k,.29*k,.40*k),(.09*k,.09*k,.16*k),(.60,.56,.74),rough=.8,edge=.05,emis=.06,nscale=2.4,ao=.5) for i,k in enumerate((.62,.72,.84))]
def block(poly,y0,y1,mt):
    n=len(poly); v=[(x,y0,z) for x,z in poly]+[(x,y1,z) for x,z in poly]
    f=[tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]
    return obj('blk',v,f,mt,smooth=False,bev=.045)
R0,R1,sp=1.72,2.45,2.55; K=11; g=.018
for k in range(K):
    a0=math.pi*k/K+g/2; a1=math.pi*(k+1)/K-g/2; key=k==K//2; r1=R1+(.32 if key else random.uniform(-.03,.04)); r0=R0-(.14 if key else 0)
    arc=[a0+(a1-a0)*i/4 for i in range(5)]
    poly=[(math.cos(a)*r0,sp+math.sin(a)*r0) for a in arc]+[(math.cos(a)*r1,sp+math.sin(a)*r1) for a in arc[::-1]]
    block(poly,-.75-(.18 if key else random.uniform(0,.06)),.8,stone[2] if key else stone[k%3])
for sd in (-1,1):
    z=-.2
    for i in range(6):
        h=.45; x0,x1=sorted((sd*R0,sd*(R1+random.uniform(-.02,.05)))); block([(x0,z+.01),(x1,z+.01),(x1,z+h-.01),(x0,z+h-.01)],-.7-random.uniform(0,.06),.8,stone[(i+(sd>0))%3]); z+=h
    x0,x1=sorted((sd*(R0-.12),sd*(R1+.14))); block([(x0,sp-.16),(x1,sp-.16),(x1,sp+.04),(x0,sp+.04)],-.9,.8,stone[2])
# 背後的牆
for j in range(13):
    z=-.2+j*.5; x=-4.2+(.35 if j%2 else 0)
    while x<4.2:
        w=random.uniform(.7,1.0); cx=x+w/2; cz=z+.25
        inside=(abs(cx)<R1+.15 and cz<sp) or math.hypot(cx,cz-sp)<R1+.02
        if not inside: block([(x+.012,z+.012),(x+w-.012,z+.012),(x+w-.012,z+.488),(x+.012,z+.488)],-.38-random.uniform(0,.05),.7,stone[random.randrange(3)])
        x+=w
sand=paint('sand',(.75,.36,.10),(.40,.15,.04),(1,.7,.3),rough=.9,emis=.08)
obj('floor',[(-6,-6,0),(6,-6,0),(6,1.5,0),(-6,1.5,0)],[(0,1,2,3)],sand)
# 主角站在門口，舉劍
h=hero(emis=.30,val=1.3,sat=1.15); rig=h['GladiatorRig']; rest={b.name:b.matrix_local.copy() for b in rig.data.bones}
rig.scale=(1.95,)*3; rig.location=(0.22,-.75,-.55); pose(rig,'victory',30); freeze(rig)
hb=rig.matrix_world@rig.pose.bones['head'].matrix@rest['head'].inverted()
H=helmet(m); crest(m,H); H.matrix_world=hb@Matrix.Translation((0,-.015,1.80))@Matrix.Scale(.245,4); h['Helmet'].hide_render=True
import numpy as np
ev=h['Sword'].evaluated_get(bpy.context.evaluated_depsgraph_get()); V=np.array([list(ev.matrix_world@v.co) for v in ev.data.vertices])
hand=np.array(rig.matrix_world@rig.pose.bones['handslot.r'].matrix.translation); tip=V[np.argmax(((V-hand)**2).sum(1))]; d=Vector(tip-hand).normalized()
f=Vector((.35,-1,0)); xa=f.cross(d).normalized(); y=d.cross(xa).normalized()
W=sword(m,L=4.7,W=.74); W.matrix_world=Matrix.Translation(Vector(hand)+d*.2)@Matrix((xa,y,d)).transposed().to_4x4()@Matrix.Scale(.44,4); h['Sword'].hide_render=True
light((0,4.5,3.2),(0,0,1.2),(1,.62,.22),1500,2.5); light((-3.5,-6,5),(0,0,2),(.75,.80,1),420,2); light((3.4,2.4,1.5),(0,-.5,1.8),(1,.55,.15),500,1); light((-3.4,2.4,1.5),(0,-.5,1.8),(1,.55,.15),500,1); light((0,-5,1.0),(0,0,2),(1,.55,.3),90,2)
cam((0,-12,2.4),(0,0,3.10),25.4); shot(HERE+'/算圖/d.png')
