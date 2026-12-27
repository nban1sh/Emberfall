"""python3 sv.py male|female hair|beard OUT.jpg 1,2,.. : styles in clay, from the front, the side and behind"""
import sys; from paint import *; import styles,view,bpy
from hair import Locks
sex,kind,path,L=sys.argv[1:5]; K=H[sex]; F=head(K,sex); m=view.begin(); bpy.context.scene.cycles.samples=10
P,T,N=surface(F,(0,-13.5,146),(12,17,180),.4); mk,pt=paint(K,sex,P,N,shade(F,P,N)); C=colour(mk,pt,np.array(view.srgb('#d8a07a'))*.85,view.srgb('#6b3b22'),view.srgb('#5a4430')); L=[int(x) for x in L.split(',')]
for i,n in enumerate(L):
    s=Locks(F); g=(styles.HAIR[sex] if kind=='hair' else styles.BEARD)[n]
    try: g(s,K)
    except Exception as e: import traceback; print(n,traceback.format_exc()[-500:]); continue
    p,t,c,u=s.done(); print(n,'triangles without the cap',sum(len(x) for x in s.T[1:]),'low',p[:,2].min().round(1)); hc=np.array(view.srgb('#a5582c'))*c[:,None]
    for r,a in enumerate((8,62,190)): view.add(m,P,T,C,(i*29,0,-r*39),a,(0,2)); view.add(m,p,t,hc,(i*29,0,-r*39),a,(0,2))
w=29*len(L); view.shot(path,int(w*6),117*6,w/2-14.5,163-39,w)
