# 圖示專用的精細模型：照遊戲主角的頭盔、肩甲、大劍重做高精度版（全部程式建模，沒有外來素材）
from lib import *
import random
def paint(name,mid,dark,light,metal=0.0,rough=0.45,edge=0.035,nscale=3,stretch=(1,1,1),emis=0.12,edge_amt=1.0,noise=0.55,ao=0.5):
    "手繪感材質：雜訊筆觸＋凹處壓暗＋邊緣提亮"
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; N=nt.nodes; L=nt.links
    p=[n for n in N if n.type=='BSDF_PRINCIPLED'][0]
    tc=N.new('ShaderNodeTexCoord'); mp=N.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value=stretch
    L.new(tc.outputs['Object'],mp.inputs[0])
    n=N.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value=nscale; n.inputs['Detail'].default_value=5; n.inputs['Roughness'].default_value=.6
    L.new(mp.outputs[0],n.inputs['Vector'])
    r=N.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=.5-noise*.3; r.color_ramp.elements[1].position=.5+noise*.35
    r.color_ramp.elements[0].color=(*dark,1); r.color_ramp.elements[1].color=(*mid,1); L.new(n.outputs[0],r.inputs[0])
    a=N.new('ShaderNodeAmbientOcclusion'); a.inputs['Distance'].default_value=ao; a.samples=8
    mr=N.new('ShaderNodeMapRange'); L.new(a.outputs['AO'],mr.inputs[0]); mr.inputs[1].default_value=.25; mr.inputs[2].default_value=.85; mr.inputs[3].default_value=.18
    mu=N.new('ShaderNodeMix'); mu.data_type='RGBA'; mu.blend_type='MULTIPLY'; mu.inputs['Factor'].default_value=1
    L.new(r.outputs[0],mu.inputs[6]); L.new(mr.outputs[0],mu.inputs[7])
    b=N.new('ShaderNodeBevel'); b.samples=8; b.inputs['Radius'].default_value=edge
    g=N.new('ShaderNodeNewGeometry'); d=N.new('ShaderNodeVectorMath'); d.operation='DOT_PRODUCT'
    L.new(b.outputs[0],d.inputs[0]); L.new(g.outputs['True Normal'],d.inputs[1])
    e=N.new('ShaderNodeMapRange'); L.new(d.outputs['Value'],e.inputs[0]); e.inputs[1].default_value=.985; e.inputs[2].default_value=.82; e.inputs[3].default_value=0; e.inputs[4].default_value=edge_amt
    x=N.new('ShaderNodeMix'); x.data_type='RGBA'; L.new(e.outputs[0],x.inputs['Factor']); L.new(mu.outputs[2],x.inputs[6]); x.inputs[7].default_value=(*light,1)
    L.new(x.outputs[2],p.inputs['Base Color']); L.new(x.outputs[2],p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value=emis
    p.inputs['Metallic'].default_value=metal; p.inputs['Roughness'].default_value=rough
    L.new(b.outputs[0],p.inputs['Normal'])
    return m
def glow(name,c,s):
    m=bpy.data.materials.new(name); m.use_nodes=True; p=[n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'][0]
    p.inputs['Base Color'].default_value=(0,0,0,1); p.inputs['Emission Color'].default_value=(*c,1); p.inputs['Emission Strength'].default_value=s; return m
def M():
    return dict(
     gold=paint('gold',(.95,.50,.07),(.50,.17,.02),(1,.86,.38),metal=.45,rough=.36,emis=.12),
     steel=paint('steel',(.46,.56,.74),(.22,.29,.45),(.97,.99,1),metal=.5,rough=.33,emis=.09,noise=.5,stretch=(4.5,4.5,.45),nscale=2.2),
     dark=paint('dark',(.10,.10,.16),(.03,.03,.06),(.42,.46,.60),metal=.3,rough=.45,emis=.05),
     red=paint('red',(.62,.012,.012),(.24,.003,.008),(1,.24,.08),rough=.7,emis=.08),
     crest=paint('crest',(.86,.006,.004),(.30,.001,.005),(1,.13,.02),rough=.75,emis=.12,nscale=4,edge_amt=.55,edge=.02),
     leather=paint('leather',(.30,.12,.045),(.10,.035,.015),(.65,.34,.14),rough=.7,emis=.06),
     bone=paint('bone',(.88,.74,.50),(.45,.28,.13),(1,.95,.80),rough=.5,emis=.1),
     void=paint('void',(.012,.008,.02),(.004,.003,.008),(.02,.015,.03),rough=1,emis=0,edge_amt=0))
def obj(name,v,f,mat,smooth=True,sub=0,sol=0,bev=0,parent=None):
    me=bpy.data.meshes.new(name); me.from_pydata([tuple(a) for a in v],[],f); me.update(); me.validate()
    o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); me.materials.append(mat)
    import bmesh; bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(me); bm.free()
    if smooth:
        for p in me.polygons: p.use_smooth=True
    if sol: s=o.modifiers.new('s','SOLIDIFY'); s.thickness=sol; s.offset=1
    if bev: b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=3
    if sub: s=o.modifiers.new('u','SUBSURF'); s.levels=s.render_levels=sub
    if parent: o.parent=parent
    return o
def grid(fn,nu,nv):
    v=[fn(i/nu,j/nv) for j in range(nv+1) for i in range(nu+1)]
    f=[(j*(nu+1)+i,j*(nu+1)+i+1,(j+1)*(nu+1)+i+1,(j+1)*(nu+1)+i) for j in range(nv) for i in range(nu)]
    return v,f
def tube(name,pts,r,mat,closed=False,parent=None,taper=None):
    c=bpy.data.curves.new(name,'CURVE'); c.dimensions='3D'; c.bevel_depth=r; c.bevel_resolution=4; c.use_fill_caps=True
    s=c.splines.new('POLY'); s.points.add(len(pts)-1)
    for i,p in enumerate(pts): s.points[i].co=(*p,1); s.points[i].radius=taper(i/(len(pts)-1)) if taper else 1
    s.use_cyclic_u=closed; s.use_smooth=True
    o=bpy.data.objects.new(name,c); bpy.context.collection.objects.link(o); c.materials.append(mat)
    if parent: o.parent=parent
    return o
def ball(p,r,mat,parent=None,scale=(1,1,1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=14,radius=r,location=p); o=bpy.context.object; o.scale=scale
    o.data.materials.append(mat); bpy.ops.object.shade_smooth()
    if parent: o.parent=parent
    return o
def empty(n):
    o=bpy.data.objects.new(n,None); bpy.context.collection.objects.link(o); return o
def ell(th,z,r=1.0):
    "頭盔表面：th 從正前方（-Y）起算，上半是橢球、下半往下微收"
    if z>=0: k=math.sqrt(max(0,1-(z/1.12)**2))
    else: k=1-.10*(-z)**1.6+.02*(-z)
    return Vector((math.sin(th)*k*.90*r,-math.cos(th)*k*1.04*r,z if z<0 else z*(1+(r-1))))
def helmet(m):
    P=empty('helmet')
    v,f=grid(lambda u,w:ell(u*2*math.pi,-.05+1.169*math.sin(w*math.pi/2)),72,28); obj('dome',v,f,m['gold'],parent=P)
    v,f=grid(lambda u,w:ell(u*2*math.pi,.02-1.5*w,.90),48,12); obj('inner',v,f,m['void'],parent=P)
    # 頭盔上的十字加強筋與鉚釘
    for th in (.80,-.80,2.3,-2.3):
        pts=[ell(th,1.10*math.sin(t*math.pi/2),1.02) for t in [i/20 for i in range(0,20)]]
        tube('rib',pts,.050,m['gold'],parent=P)
        for t in (.22,.42,.62): ball(ell(th+(.20 if th>0 else -.20)/math.cos(t*1.3),1.12*math.sin(t*math.pi/2),1.01),.045,m['gold'],parent=P)
    # 眉帶：中間往下尖、兩側往後包
    def brow(u,w):
        th=(u-.5)*2*2.0; dip=-.20*max(0,1-abs(th)/.55)**1.3+.07*min(1,abs(th)/.9)
        return ell(th,dip-.13+.34*w,1.075+.05*math.sin(w*math.pi))
    v,f=grid(brow,80,8); obj('brow',v,f,m['gold'],sol=.09,bev=.02,parent=P)
    for w0,r in ((0,.045),(1,.045)): tube('browr',[brow(i/80,w0)*1.03 for i in range(81)],r,m['gold'],parent=P)
    # 護鼻
    def nose(u,w):
        z=.12-.98*w; hw=(.11+.05*math.sin(min(1,w*1.3)*math.pi))*(1-.35*w) if w<.86 else .125*(1-w)/.14+.004
        x=(u-.5)*2*hw; y=-1.17-.10*(1-abs(u-.5)*2)-.05*w
        return Vector((x,y,z))
    v,f=grid(nose,8,24); obj('nose',v,f,m['steel'],smooth=False,sol=.10,bev=.012,parent=P)
    # 護頰：內側往嘴邊收，開口成 Y 字
    def inn(w): return .80-.50*min(1,(w/.60))**1.7+(.08*max(0,(w-.72)/.28))
    def out(w): return 1.62-.95*max(0,(w-.45)/.55)**1.8
    def chk(s,r=1.03):
        def fn(u,w):
            th=inn(w)+(out(w)-inn(w))*u; z=-.02-(1.30+.16*(1-u)*w)*w
            return ell(th*s,z,r+.05*math.sin(u*math.pi))
        return fn
    for s in (1,-1):
        c=chk(s); v,f=grid(c,18,26); obj('cheek',v,f,m['steel'],sol=.06,bev=.015,parent=P)
        e=[c(0,i/26) for i in range(27)]+[c(i/18,1) for i in range(1,19)]+[c(1,1-i/26) for i in range(1,27)]
        tube('chr',[q*1.035 for q in e],.062,m['gold'],parent=P)
        for w,u in ((.25,.55),(.52,.55),(.76,.5)): ball(c(u,w)*1.07,.048,m['gold'],parent=P)
        # 眼睛：斜的亮縫
        g=m['eye']; pts=[(s*.15,-1.0,-.47),(s*.30,-.98,-.31),(s*.60,-.86,-.17),(s*.60,-.86,-.29),(s*.40,-.96,-.46)]
        obj('eye',pts,[tuple(range(5))],g,smooth=False,sol=.02,parent=P)
    v,f=grid(lambda u,w:ell(math.pi+(u-.5)*2.3,.0-1.25*w,1.03+.42*w**2),30,10); obj('neck',v,f,m['gold'],sol=.05,parent=P)
    return P
def crest(m,P,n=20,L0=1.0,seed=3):
    "盔纓：一束束粗羽，沿前後方向排成扇形，末端往後彎"
    random.seed(seed)
    def c0(t):
        a=math.radians(30+t*160); return Vector((0,-math.cos(a)*1.10,math.sin(a)*1.14)),Vector((0,-math.cos(a),math.sin(a)))
    tube('crestbase',[c0(i/30)[0]*1.05 for i in range(31)],.15,m['gold'],parent=P)
    for row,sx,k in ((0,-.13,.90),(1,.13,.90),(2,-.05,1.0),(3,.06,.97)):
        for i in range(n):
            t=min(1,(i+.27*row)/n); p,d=c0(t); l=L0*k*(.90+.24*math.sin(min(1,t*1.25)*math.pi))*random.uniform(.88,1.10)
            back=Vector((0,.62,-.20)); w=.135; side=Vector((0,d.z,-d.y)); v=[]; ns=14; K=8
            for j in range(ns+1):
                q=j/ns; c=p*1.03+d*l*q+back*l*q*q*.7+Vector((sx*(1+q*1.0),0,0))
                ww=w*(.8+.7*q)*(1 if q<.45 else max(.02,1-((q-.45)/.55)**1.5)); tt=ww*.8
                v+=[c+side*ww*math.cos(h*2*math.pi/K)+Vector((tt*math.sin(h*2*math.pi/K),0,0)) for h in range(K)]
            f=[(K*j+a,K*j+(a+1)%K,K*j+K+(a+1)%K,K*j+K+a) for j in range(ns) for a in range(K)]
            obj('tuft',v,f,m['crest'],parent=P)
def sword(m,L=4.6,W=.62,runes=None):
    "大劍：尖端 +Z，護手在原點。輪廓照遊戲的闊刃、近護手有一道缺口"
    P=empty('sword')
    prof=[(0,.60),(.04,.66),(.10,.66),(.135,.54),(.175,.70),(.30,.78),(.55,.92),(.74,1.0),(.80,.98),(1.0,.0)]
    def hw(t):
        for (a,b),(c,d) in zip(prof,prof[1:]):
            if t<=c: return W*(b+(d-b)*(t-a)/(c-a))
        return 0
    T=.16; ts=sorted(set([a for a,_ in prof]+[i/40 for i in range(41)]))
    v=[]; cols=[-1,-.66,-.20,-.13,0,.13,.20,.66,1]
    def zz(c,t):
        c=abs(c); tip=min(1,(1-t)/.2)
        return T*(0 if c==1 else 1 if c==.66 else 1.02 if c==.2 else (.45 if t<.74 else .45+.6*min(1,(t-.74)/.05)))*max(.05,tip)
    for side in (1,-1):
        for t in ts:
            for c in cols: v.append((c*hw(t),-side*zz(c,t),t*L))
    n=len(cols); off=len(ts)*n; f=[];mi=[]
    for s in range(2):
        for i in range(len(ts)-1):
            for j in range(n-1):
                a=s*off+i*n+j; f.append((a,a+1,a+n+1,a+n)); mi.append(1 if j in (0,n-2) else 2 if j in (3,4) else 0)
    b=obj('blade',v,f,m['steel'],smooth=False,parent=P); b.data.materials.append(m['edge']); b.data.materials.append(m['fuller'])
    for p,k in zip(b.data.polygons,mi): p.material_index=k
    # 護手：兩端翹起的厚銅
    gp=[Vector((x/10*1.12,0,.02+.34*abs(x/10)**2.2)) for x in range(-10,11)]
    tube('guard',gp,.19,m['gold'],parent=P,taper=lambda t:.75+.55*abs(t-.5)*2 if .03<t<.97 else 1.35)
    ball((0,0,.02),.30,m['gold'],parent=P,scale=(1.15,.95,1)); ball((0,-.27,.02),.15,m['gem'],parent=P,scale=(1,.6,1))
    tube('grip',[(0,0,-.1-.1*i) for i in range(12)],.135,m['leather'],parent=P)
    for i in range(6): tube('wrap',[(math.cos(a)*.145,math.sin(a)*.145,-.28-.15*i+.05*math.cos(a)) for a in [k*math.pi/8 for k in range(17)]],.03,m['leather'],parent=P)
    ball((0,0,-1.32),.24,m['gold'],parent=P,scale=(1,1,.85))
    return P
def sword_mats(m):
    m['edge']=paint('edge',(.82,.91,1.0),(.62,.74,.92),(1,1,1),metal=.35,rough=.28,emis=.25,edge=.02)
    m['fuller']=paint('fuller',(.16,.22,.36),(.06,.08,.16),(.30,.4,.6),metal=.3,rough=.4,emis=.05)
    m['gem']=glow('gem',(1,.05,.02),1.6); return m
def pauldron(m,s,P=None,spikes=True):
    "肩甲：三層鐵片包金邊，加尖刺"
    P=P or empty('pauldron')
    for k,(z0,r,key) in enumerate(((.95,1.0,'red'),(.35,1.12,'steel'),(-.2,1.24,'steel'))):
        def fn(u,w,r=r,z0=z0):
            a=(u-.5)*2.7; el=math.radians(78-k*22-52*w)
            return Vector((s*math.cos(a*.0)*r*math.cos(el)*math.cos(a),r*1.05*math.cos(el)*math.sin(a)-.0,r*math.sin(el)))
        v,f=grid(fn,30,12); obj('lame',v,f,m[key],sol=.06,bev=.015,parent=P)
        tube('lr',[fn(i/30,1)*1.03 for i in range(31)],.055,m['gold'],parent=P)
    if spikes:
        for a,e,l in ((-.55,52,.62),(.0,56,.8),(-1.05,40,.5)):
            d=Vector((s*math.cos(math.radians(e))*math.cos(a),math.cos(math.radians(e))*math.sin(a),math.sin(math.radians(e))))
            tube('spk',[d*(1.0+l*i/8)+Vector((0,0,.10*(i/8)**2)) for i in range(9)],.17,m['bone'],parent=P,taper=lambda t:max(.02,1-t)); 
            ball(d*1.02,.2,m['gold'],parent=P,scale=(1,1,1))
    return P
