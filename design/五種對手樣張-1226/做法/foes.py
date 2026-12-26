import json,copy
W=["Sword","Sword_L","Shield","Helmet","Pauldron_L","Pauldron_R","Greave_L","Greave_R","Pelt","RopeCoil","Chains"]
P=lambda m,b,pos=(0,0,0),rot=(0,0,0),s=1.0:dict(model="prop_%s.glb"%m,bone=b,pos=pos,rot=rot,scale=s)
K=dict(
 big=dict(model="big.glb",color="7a2bd0",scale=1.12,wide=1.5,yaw=48,hide=[w for w in W if w!="Chains"],props=[P("hammer","handslot.r",s=.80)]),
 monkey=dict(model="monkey.glb",color="efe02a",scale=.80,wide=.7,hide=W,turn={"chest":[24,0,0],"head":[-20,0,0]},props=[P("knife","handslot.r",s=1.35),P("knife","handslot.l",s=1.35),P("scarf","head",(0,.25,0))]),
 shield=dict(model="shield.glb",color="0a7ade",scale=.95,hide=["Shield","Pauldron_L","Pauldron_R"],props=[P("shield","handslot.l")]),
 lancer=dict(yaw=2,model="lancer.glb",color="f7f4ee",scale=.97,wide=.8,hide=W,props=[P("spear","handslot.r",(0,0,0)),P("hat","head",(0,.33,0))]),
 bomber=dict(model="bomber.glb",color="b00d3a",scale=1.0,elite=False,hide=W,clip="victory",at=.7,props=[P("barrel","chest",(0,.15,-.55)),P("torch","handslot.r"),P("cap","head",(0,.28,0))]),
 hero=dict(model="res://assets/gladiator/gladiator.glb",color="2ecc40",elite=False))
def at(k,x,z=0,**kw): return copy.deepcopy(K[k]) | dict(x=x,z=z) | kw
json.dump([at(k,x) for k,x in zip(["big","monkey","shield","lancer","bomber"],[-6.0,-2.9,-.6,2.4,6.1])],open("five.json","w"))
json.dump([at("hero",0,1.2,clip="leap_start",at=.1,yaw=-60),at("big",-4.6,-.4,clip="leap_slam",at=.12,yaw=62),at("monkey",-1.2,-2.6,clip="run",at=.2,yaw=30,turn={}),
 at("shield",3.4,1.3,yaw=-70),at("lancer",2.5,-2.4,clip="run",at=.15,yaw=-35),at("bomber",-2.6,3.4,clip="run",at=.3,yaw=140),at("monkey",5.6,-.6,clip="run",at=.45,yaw=-80,turn={})],open("fight.json","w"))
json.dump([at("hero",(i-2)*2.9,color=c,yaw=20) for i,c in enumerate(["7a2bd0","efe02a","0a7ade","f7f4ee","b00d3a"])],open("old.json","w"))
