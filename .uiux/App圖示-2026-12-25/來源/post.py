# 後製：背景、刀光、手繪筆觸、描邊。輸出 1024 不透明方圖
import numpy as np, cv2, json, sys, os
HERE=os.path.dirname(os.path.abspath(__file__)); D=HERE+'/算圖/'; N=1024
Y,X=np.mgrid[0:N,0:N].astype('f')/N
rng=np.random.default_rng(7)
def hx(h): h=h.lstrip('#'); return np.array([int(h[i:i+2],16) for i in (0,2,4)],'f')/255
def read(k): 
    a=cv2.imdecode(np.fromfile(D+k+'.png',np.uint8),cv2.IMREAD_UNCHANGED)
    if a.shape[0]!=N: a=cv2.resize(a,(N,N),interpolation=cv2.INTER_CUBIC)
    a=a.astype('f')/255
    return a[...,2::-1].copy(),a[...,3].copy()
def ramp(t,stops):
    t=np.clip(t,0,1); xs=[s for s,_ in stops]; cs=np.array([hx(c) for _,c in stops]); return np.stack([np.interp(t,xs,cs[:,i]) for i in range(3)],-1).astype('f')
def fbm(s0,seed,o=4):
    r=np.random.default_rng(seed); out=np.zeros((N,N),'f'); amp=1
    for i in range(o):
        n=max(2,int(s0*2**i)); out+=amp*cv2.resize(r.random((n,n)).astype('f'),(N,N),interpolation=cv2.INTER_CUBIC); amp*=.5
    return (out-out.min())/(out.max()-out.min())
def rays(cx,cy,n,seed,soft=.5):
    a=np.arctan2(Y-cy,X-cx); r=np.random.default_rng(seed); v=np.zeros((N,N),'f')
    for _ in range(n):
        c=r.uniform(-np.pi,np.pi); w=r.uniform(.03,.11); d=np.abs((a-c+np.pi)%(2*np.pi)-np.pi); v=np.maximum(v,np.clip(1-d/w,0,1)**soft*r.uniform(.4,1))
    return v
def blur(a,s): return cv2.GaussianBlur(a,(0,0),s)
def screen(a,b): return 1-(1-a)*(1-np.clip(b,0,1))
def over(bg,c,a): return bg*(1-a[...,None])+c*a[...,None]
def kuwahara(img,r):
    g=[]; k=np.ones((r+1,r+1),'f')/((r+1)**2)
    for ax,ay in ((0,0),(r,0),(0,r),(r,r)):
        m=cv2.filter2D(img,-1,k,anchor=(ax,ay)); s=cv2.filter2D(img*img,-1,k,anchor=(ax,ay))-m*m; g.append((m,s.sum(-1)))
    S=np.stack([s for _,s in g]); i=S.argmin(0); M=np.stack([m for m,_ in g]); return np.take_along_axis(M,i[None,...,None],0)[0]
def eyes(c,f,a,box,s=14,k=1.5):
    x0,y0,x1,y1=box; m=((f[...,0]>.9)&(f[...,1]>.35)&(f[...,2]<.55)&(f[...,0]-f[...,2]>.45)&(X>x0)&(X<x1)&(Y>y0)&(Y<y1)).astype('f')*a
    m=cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((5,5),np.uint8)); core=blur(cv2.erode(m,np.ones((5,5),np.uint8)),2.5)
    c=over(c,ramp(core,[(0,'#ff8a10'),(.6,'#ffd24a'),(1,'#fff6c0')]),blur(m,1)); return screen(c,blur(m,s)[...,None]*hx('#ff7a10')*k)
def finish(c,sat=1.12,con=1.12,paint=3):
    c=np.clip(c,0,1).astype('f'); c=.35*c+.65*kuwahara(c,paint)
    c=np.clip(c+.55*(c-blur(c,2.2))+.22*(c-blur(c,22)),0,1)
    l=c@np.array([.3,.59,.11],'f'); c=np.clip(l[...,None]+(c-l[...,None])*sat,0,1)
    return np.clip((c-.46)*con+.46,0,1)
def outline(bg,al,px,col,op=.9):
    k=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*px+1,)*2); o=blur(cv2.dilate(al,k),1.2); return over(bg,hx(col),o*op)
def shade(fg,al,top=0.,bot=.0): return fg
def grade(c,g=1.0,v=1.0): return np.clip(c*v,0,1)**g
def embers(img,n,seed,col,ymin=0,ymax=1,smin=2,smax=7,avoid=None):
    r=np.random.default_rng(seed); e=np.zeros((N,N),'f')
    for _ in range(n):
        x,y=r.integers(0,N),int(r.uniform(ymin,ymax)*N)
        if avoid is not None and avoid[min(y,N-1),x]>.1: continue
        s=int(r.uniform(smin,smax)); a=r.uniform(-1.1,-.3); L=s*r.uniform(1.5,3.5)
        pts=np.array([[x,y-s],[x+s*.8,y],[x+L*np.cos(a),y-L*np.sin(a)],[x-s*.6,y+s*.4]],np.int32); cv2.fillPoly(e,[pts],float(r.uniform(.6,1)),cv2.LINE_AA)
    return screen(screen(img,e[...,None]*hx(col)),blur(e,9)[...,None]*hx(col)*1.6)
def save(n,c):
    im=(np.clip(c,0,1)*255+.5).astype('u1'); cv2.imencode('.png',im[...,::-1])[1].tofile(D+n+'_final.png')

def A():
    f,a=read('a'); r=np.hypot(X-.44,Y-.42)
    bg=ramp(r/.78,[(0,'#5fe0dc'),(.32,'#1fa3b4'),(.7,'#0b4f74'),(1,'#062340')])
    bg=screen(bg,(rays(.44,.42,26,3)*np.clip(1-r/.8,0,1)*.20)[...,None]*hx('#8ff5ef')); bg*=(.86+.28*fbm(5,2))[...,None]
    bg=screen(bg,blur(a,38)[...,None]*hx('#2fb6c8')*.35)
    bg=outline(bg,a,6,'#07131f'); c=over(bg,grade(f,1.08,1.08),a)
    c*=(1-.45*np.clip((Y-.80)/.2,0,1)**1.5)[...,None]
    c=eyes(c,f,a,(.28,.58,.68,.74),15)
    c=embers(c,46,5,'#ffb040',0,1,2,6,avoid=a); c=finish(c)
    return c
def B():
    f,a=read('b'); j=json.load(open(D+'b.json')); hx0,hy0=j['hand'][0],1-j['hand'][1]; tx,ty=j['tip'][0],1-j['tip'][1]
    r=np.hypot(X-tx,Y-ty)
    bg=ramp(r/1.15,[(0,'#ff9a3a'),(.14,'#c2417a'),(.34,'#5a2aa0'),(.65,'#2b1a72'),(1,'#120a3c')])
    ry=rays(tx,ty,34,11,.8); bg=screen(bg,(ry*np.clip(r*2-.15,0,1)*np.clip(1.15-r,0,1)*.38)[...,None]*hx('#8a6cff')); bg*=(.86+.28*fbm(4,4))[...,None]
    # 刀光：以雙手為圓心，從頭頂後方掃到劍尖
    R=np.hypot(tx-hx0,ty-hy0); th0=np.degrees(np.arctan2(ty-hy0,tx-hx0)); d=np.hypot(X-hx0,Y-hy0); th=np.degrees(np.arctan2(Y-hy0,X-hx0))
    u=(th0-th)%360; span=178; u=np.where(u>330,0,u)/span; k=np.clip(1-u,0,1)
    ro=R*(1.0+.02*np.sin(u*3)); w=R*.50*np.sin(np.pi*np.clip(k,0,1)**.62*.62)/np.sin(np.pi*.62*.8)*np.clip(k*4,0,1)**.5; ri=ro-w
    q=np.clip((d-ri)/np.maximum(w,1e-4),0,1); inside=(d<ro)&(d>ri)&(u<1)&(((th0-th)%360)<span)
    streak=cv2.resize(rng.random((1,34)).astype('f'),(512,1),interpolation=cv2.INTER_CUBIC)[0]; st=streak[(np.clip(d/R,0,1)*511).astype(int)]
    m=blur(inside.astype('f')*np.clip((q-(.42*st))*7,0,1)*np.clip(k*6,0,1),1.0)
    col=ramp(q,[(0,'#f0390c'),(.30,'#ff7a12'),(.55,'#ffbf2e'),(.75,'#ffe98a'),(.9,'#ffffff'),(1,'#ffffff')])
    bg=screen(bg,blur(m,26)[...,None]*hx('#ff8a20')*.9); bg=over(bg,col,m)
    bg=outline(bg,a,7,'#0c0524',.95); c=over(bg,grade(f,1.0,1.18),a)
    c=eyes(c,f,a,(.55,.38,.68,.54),9,1.2)
    # 劍尖打到地面的火花
    an=np.arctan2(Y-ty,X-tx); s=np.zeros((N,N),'f'); g=np.random.default_rng(21)
    for i in range(13):
        ca=-np.pi+np.pi*2*i/13+g.uniform(-.17,.17); L=(.11,.24,.16)[i%3]*g.uniform(.9,1.1); dd=np.abs((an-ca+np.pi)%(2*np.pi)-np.pi); s=np.maximum(s,((dd<1.2)&(r*np.abs(np.sin(dd))<.026*np.clip(1-r/L,0,1))).astype('f'))
    s=blur(np.maximum(s*(1-a*(r>.03)),(r<.034).astype('f')),1.0); sc=ramp(r/.2,[(0,'#ffffff'),(.4,'#fff0a0'),(1,'#ffb020')])
    c=screen(c,(np.exp(-(r/.10)**2))[...,None]*hx('#ffb040')*.9); c=over(c,sc,s)
    c=embers(c,60,9,'#ffd060',.35,1,2,7,avoid=a); return finish(c,1.1,1.1)
def C():
    f,a=read('c'); cx,cy=.47,.52; r=np.hypot(X-cx,Y-cy)
    bg=ramp(r/.75,[(0,'#ffc845'),(.28,'#f79a1c'),(.62,'#d9600f'),(1,'#8f2c0a')])
    bg=screen(bg,(rays(cx,cy,24,8)*np.clip(r*1.5,0,.8)*.30)[...,None]*hx('#ffe38a'))
    # 遠處的競技場：兩層拱門
    s=np.zeros((N*2,N*2),'f'); hz=int(.80*N*2)
    def tier(y0,y1,n,dy):
        cv2.ellipse(s,(int(.5*N*2),y1+0),(int(.80*N*2),dy),0,0,360,0,1) if 0 else None
        xs=np.arange(N*2); top=(y0+dy*((xs/(N*2)-.5)*2)**2*-1).astype(int)
        for x in xs: s[max(0,top[x]):y1,x]=1
        for i in range(n):
            x=int((i+.5)/n*N*2); w=int(N*2/n*.30); yt=y0-int(dy*((x/(N*2)-.5)*2)**2); b=y1 if y1==hz else y1-0
            h0=yt+int((y1-y0)*.50); cv2.rectangle(s,(x-w,h0),(x+w,yt+int((y1-y0)*.98)),0,-1); cv2.ellipse(s,(x,h0),(w,w),0,180,360,0,-1)
    tier(int(.66*N*2),hz,0,int(.14*N*2)); t2=s.copy(); s[:]=0; tier(int(.545*N*2),int(.70*N*2),11,int(.17*N*2))
    s=np.maximum(s,0); M=np.maximum(cv2.resize(s,(N,N),interpolation=cv2.INTER_AREA)*(Y<.67-.0),cv2.resize(t2,(N,N),interpolation=cv2.INTER_AREA))
    bg=over(bg,ramp((Y-.4)/.4,[(0,'#a8430d'),(1,'#c9681a')]),blur(M,1.2)*.72)
    bg*=(.90+.2*fbm(5,6))[...,None]
    n_,lb,st_,_=cv2.connectedComponentsWithStats((a*(Y<.755)>.4).astype('u1')); big=(lb==1+st_[1:,4].argmax()).astype('f'); bg=outline(bg,big,7,'#3a1206',np.clip((.755-Y)/.10,0,1)*.95); c=over(bg,grade(f,1.0,1.12),a)
    c*=(1-.35*np.clip((Y-.86)/.14,0,1))[...,None]
    c=embers(c,34,3,'#fff0a0',.3,.9,2,6,avoid=a); return finish(c,1.12,1.12)
def E():
    f,a=read('d'); cx,cy=.5,.42; r=np.hypot(X-cx,Y-cy)
    bg=ramp(r/.6,[(0,'#fff6c4'),(.35,'#ffc64a'),(.75,'#f0701c'),(1,'#a8260f')])
    bg=screen(bg,(rays(cx,cy,22,5)*np.clip(r*2.4,0,1)*.35)[...,None]*hx('#ffe9a0')); bg*=(.9+.2*fbm(5,9))[...,None]
    c=over(bg,grade(f,1.05,1.12),a); hole=blur(1-a,30); c=screen(c,(hole*a*.35)[...,None]*hx('#ff9a30'))
    c=eyes(c,f,a,(.48,.48,.68,.60),9,1.2); c*=(1-.50*np.clip(np.hypot(X-.5,Y-.5)-.46,0,1)/.25)[...,None]
    c=embers(c,40,13,'#ffd070',.3,1,2,6); return finish(c,1.15,1.14)
if __name__=='__main__':
    OUT=os.path.dirname(HERE)
    for n,fn in (('A',A),('B',B),('C',C),('D',E)):
        im=(np.clip(fn(),0,1)*255+.5).astype('u1'); cv2.imencode('.png',im[...,::-1])[1].tofile(f'{OUT}/候選{n}.png')
