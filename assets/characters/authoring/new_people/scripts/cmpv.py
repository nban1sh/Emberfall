"""python3 cmpv.py male|female : clay body from the front, the side and the back, arms out"""
import sys; sys.path.insert(0,'/tmp/work'); from head import *; from body import *; import view,json
sex=sys.argv[1]; m=view.begin(); import bpy; bpy.context.scene.cycles.samples=12
J=json.load(open(f'/tmp/ref/J_{sex}.json')); F=head(H[sex],sex); b=body(F,sex,J); ft=foot(sex,J); hn=hand(sex,J); w,ank=B[sex]['wrist'],B[sex]['ankle']
def f(p):
    x,z=p[...,0],p[...,2]; d=b(p); k=ss(ank+1,ank-1,z); d=np.where(z<ank+1,ft(p)*k+d*(1-k),d); k=ss(w-.5,w+3,x); return np.where((x>w-.5),hn(p)*k+d*(1-k),d) if x.max()>w-1 else d
P,T,N=surface(f,(0,-20,-1),(90,24,150),.6); hP,hT,hN=surface(lambda p:np.where(p[...,2]<146,9.,F(p)),(0,-14,145),(12,18,180),.4)
P=np.concatenate([P,hP]); T=np.concatenate([T,hT+len(P)-len(hP)]); l=np.where(P[:,2]<149,linen(P,sex),-9)[:,None]; C=np.where(l>0,[[.75,.73,.68]],[[.5,.36,.28]])
for i,a in enumerate((0,-90,180)): view.add(m,P,T,C,((0,112,224)[i],0,0),a,(0,3))
view.shot(f'/tmp/ref/cmpv_{sex}.jpg',2000,960,112,88,390,700)
