import sys,os; sys.dont_write_bytecode=True; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); from models import *
Q=int(os.environ.get('Q','1024')); s=reset(Q,int(os.environ.get('S','160'))); world((.25,.33,.6),.28)
m=sword_mats(M()); m['eye']=glow('eye',(1,.40,.03),1.25)
H=helmet(m); crest(m,H); H.location=(-.30,0,-.10); H.rotation_euler=(math.radians(6),0,math.radians(20))
sw=sword(m,L=4.9,W=.60); sw.rotation_euler=(math.radians(-4),math.radians(13),math.radians(-14)); sw.location=(.93,-.95,-3.25)
for sd in (1,-1):
    p=pauldron(m,sd); p.location=(-.30+sd*1.22,.45,-2.40); p.scale=(1.15,)*3
v,f=grid(lambda u,w:Vector((math.sin(u*2*math.pi)*(.80+.75*w),.1-math.cos(u*2*math.pi)*(.74+.6*w),-1.05-1.0*w+.07*math.sin(u*18*math.pi/3.0+w*7))),60,10)
o=obj('scarf',v,f,m['red'],sol=.08); o.rotation_euler=(0,0,math.pi); o.location=(-.30,0,-.1)
light((-4,-5,6),(0,0,0),(1,.86,.62),620,2.0); light((5,2.0,2.5),(0,0,-.3),(.25,.62,1),900,2.0); light((-5,3.5,1),(0,0,0),(.3,.65,1),420,2); light((0,-6,-3),(0,0,-.5),(1,.45,.2),60,3)
cam((0,-11,.7),(0.06,0,.10),22.3); shot(HERE+'/算圖/a.png')
