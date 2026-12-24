import sys,os; sys.dont_write_bytecode=True; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); from models import *
from mathutils import noise
Q=int(os.environ.get('Q','1024')); s=reset(Q,int(os.environ.get('S','160'))); world((.35,.40,.60),.35)
m=sword_mats(M()); L=4.7
W=sword(m,L=L,W=.92); tilt=Matrix.Rotation(math.radians(11),4,'Y')@Matrix.Rotation(math.radians(-16),4,'Z')
W.matrix_world=Matrix.Translation((.42,0,3.25))@tilt@Matrix.Rotation(math.pi,4,'X')
# 握把上綁的紅布
random.seed(2)
top=(W.matrix_world@Vector((0,0,-.62)))
for k,(ln,dz,w,ph) in enumerate(((2.3,-.10,.30,0),(1.75,-.85,.24,1.4))):
    def fn(u,v,ln=ln,dz=dz,w=w,ph=ph):
        x=u*ln-(.38*max(0,1-abs(v-.5)*2.6)*max(0,u-.6)/.4); return top+Vector((x+.1,-.25-.18*math.sin(u*5+ph),dz*u+.20*math.sin(u*6.0+ph)*u+(v-.5)*2*w*(.45+.75*u)*(1-.0*u)))
    v,f=grid(fn,46,8); obj('cloth',v,f,m['red'],sol=.05,parent=None)
for i in range(3): tube('knot',[top+Vector((math.cos(a)*.22,math.sin(a)*.22,.10*i-.1+.04*math.sin(a*2))) for a in [q*math.pi/10 for q in range(21)]],.09,m['red'])
# 沙地：被插出一圈隆起，裂縫往外發光
sand=paint('sand',(.60,.24,.07),(.26,.075,.02),(1,.70,.32),rough=.9,edge=.05,emis=.08,nscale=2.2,edge_amt=.7,ao=.6)
hot=glow('hot',(1,.10,.008),2.6)
cr=[(random.uniform(-.12,.12)+.2+k*2*math.pi/7,random.uniform(1.7,3.4)) for k in range(7)]
def gz(x,y):
    r=math.hypot(x,y*1.0); a=math.atan2(y,x)
    h=.42*math.exp(-((r-.95)/.38)**2)*(1+.5*noise.noise((a*2.2,r,0)))-.30*math.exp(-(r/.6)**2)+.10*noise.noise((x*1.3,y*1.3,3))+.05*noise.noise((x*4,y*4,7))
    return h-.02*r
import numpy as np
segs=[]
for a,l in cr:
    q=np.arange(16)/15; r=.85+(l+.3)*q; aa=a+.13*np.sin(np.arange(16)*2.3+a*7); p=np.stack([np.cos(aa)*r,np.sin(aa)*r],1)
    segs+=[(p[i],p[i+1],.10*(1-q[i])+.03) for i in range(15)]
    k=7; aa2=aa[k]+.55*(1 if a%1>.5 else -1); p2=p[k]+np.array([math.cos(aa2),math.sin(aa2)])*l*.33; segs.append((p[k],p2,.055))
N=460; gx,gy=np.meshgrid((np.arange(N+1)/N-.5)*13,(np.arange(N+1)/N-.45)*13); cm=np.zeros(gx.shape)
for p0,p1,w in segs:
    d=p1-p0; u=np.clip(((gx-p0[0])*d[0]+(gy-p0[1])*d[1])/(d@d),0,1); dist=np.hypot(gx-p0[0]-u*d[0],gy-p0[1]-u*d[1]); cm=np.maximum(cm,np.clip(1.5-dist/w,0,1))
vs=[(x,y,gz(x,y)-.12-.30*c) for x,y,c in zip(gx.ravel().tolist(),gy.ravel().tolist(),cm.ravel().tolist())]
fs=[(j*(N+1)+i,j*(N+1)+i+1,(j+1)*(N+1)+i+1,(j+1)*(N+1)+i) for j in range(N) for i in range(N)]
G=obj('ground',vs,fs,sand); at=G.data.attributes.new('crack','FLOAT','POINT'); at.data.foreach_set('value',cm.ravel().astype('f'))
nt=sand.node_tree; P=[n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'][0]; A=nt.nodes.new('ShaderNodeAttribute'); A.attribute_name='crack'
R=nt.nodes.new('ShaderNodeValToRGB'); R.color_ramp.elements[0].position=.35; R.color_ramp.elements[0].color=(0,0,0,1); R.color_ramp.elements[1].position=1; R.color_ramp.elements[1].color=(1,.42,.05,1); x=R.color_ramp.elements.new(.65); x.color=(.95,.07,.004,1)
nt.links.new(A.outputs['Fac'],R.inputs[0]); nt.links.new(R.outputs[0],P.inputs['Emission Color']); P.inputs['Emission Strength'].default_value=2.2
# 飛起的土塊
for i in range(26):
    a=random.uniform(0,2*math.pi); r=random.uniform(1.0,2.5); z=random.uniform(.15,1.5)*(1.6-.4*r)
    if abs(math.cos(a)*r)<.75: continue
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=random.uniform(.06,.19),location=(math.cos(a)*r,math.sin(a)*r-.3,max(.1,z)),rotation=(i,i*2,i*3))
    o=bpy.context.object; o.scale=(1,.7,.8); o.data.materials.append(sand)
light((-4,-5,7),(0,0,2),(1,.88,.66),700,2); light((5,3,4),(0,0,2),(1,.62,.25),650,2); light((-5,3,3),(0,0,2),(.45,.8,1),700,2); light((0,-1.6,.5),(0,0,1.4),(1,.30,.05),45,.6)
cam((0,-13,2.5),(0.30,0,2.22),24); shot(HERE+'/算圖/c.png')
