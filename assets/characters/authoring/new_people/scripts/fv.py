"""python3 fv.py male|female : clay and painted heads, front, three quarter, side; and half widths by height"""
import sys; sys.path.insert(0,'/tmp/work'); from paint import *; import view
sex=sys.argv[1]; K=H[sex]; f=head(K,sex); P,T,N=surface(f,(0,-13.5,146),(12,17,180),.2); mk,pt=paint(K,sex,P,N,shade(f,P,N)); m=view.begin()
import bpy; bpy.context.scene.cycles.samples=12
sk=np.array(view.srgb('#d8a07a')); C=colour(mk,pt,sk*.85,view.srgb('#6b3b22'),view.srgb('#5a4430' if sex=='male' else '#3f86c0')); D=np.tile([.5,.38,.31],(len(P),1))
for i,a in enumerate((0,38,90)): view.add(m,P,T,D,(i*23,0,0),a,(0,2)); view.add(m,P,T,C,((i+3)*23,0,0),a,(0,2))
view.shot(f'/tmp/ref/fv_{sex}.png'.replace('.png','.jpg'),2000,470,57.5,163,140)
for z in np.arange(154.5,172,1.5): q=(np.abs(P[:,2]-z)<.15)&(P[:,1]<-.5); print(z,round(float(P[q,0].max()),2),end=' | ')
