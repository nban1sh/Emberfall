"""Models the two cloaks (plate sets and hooded sets) for both bodies, with one weighting that suits the game's
cloth physics (scripts/cape_sim.gd). First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_capes.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/polytope/smooth"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF)); lerp=lambda a,b,t:a+(b-a)*t; step=lambda x:x*x*(3-2*x)
def run(sex):
    B=Body(PT,sex,['cloth_00_body']); J=B.J; zb=[J[f'LeftCape{i}'][2] for i in(2,3,4,5)]; ztop=J['LeftArm'][2]+.055
    def wt(p):
        x,_,z=p; q=.5+.14*np.clip(x/.2,-1,1); k=[0,0,0,0]   # both chains carry the whole width, or it folds up between them
        i=0   # which bone, eased across each joint
        while i<3 and z<zb[i+1]: i+=1
        k[i]=1.
        for j in(1,2,3):
            d=(z-zb[j])/.07
            if abs(d)<1: a=step((d+1)/2); k=[0]*4; k[j-1]=a; k[j]=1-a
        t=step(float(np.clip((z-(zb[0]-.02))/.06,0,1))); r={}
        for j in range(4):
            for s,m in(('Left',q),('Right',1-q)):
                if k[j]*m*(1-t)>.004: r[f'PT_{s}Cape{j+2}']=k[j]*m*(1-t)
        if t>.004: r['PT_Spine3']=t
        r=dict(sorted(r.items(),key=lambda a:-a[1])[:4]); s=sum(r.values()); return{b:x/s for b,x in r.items()}
    for name,hem,point,flare in(('01_a_cape',.545,.035,.245),('05_c_cape',.250,.11,.250)):
        def cloth(u,v):
            x=lerp(-1,1,u); d=1-v; f=1-abs(x); zt=ztop-.055*(1-x*x)**1.5; z=lerp(zt,hem-point*f+.02*abs(x),d); w=lerp(.155,flare,d**.8)
            y=.270+.040*step(min(d*2.6,1))-.030*x*x*(1-.4*d)-.093*max(0,1-d*11)**2; y+=(.004+.011*d)*math.cos(x*math.pi*2.5)*min(d*6,1)
            return np.array([x*w,y,z])
        sh=Shape(); sh.sign=lambda p: p-Y*np.array([0,1,0]); sh.plate(cloth,wt,15,18,'cloth2','cloth1',rim=.022,lift=.0012,thick=.005,solid=True); B.write({name:sh},UV,f'{OUT}/pt_{sex.lower()}_armor_{{}}.glb',wear=0)
for s in(sys.argv[4:] or['Male','Female']): run(s)
