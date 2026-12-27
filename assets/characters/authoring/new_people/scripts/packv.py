import sys; sys.path.insert(0,'/tmp/work'); import numpy as np, view
d=np.load('/tmp/ref/pack.npz'); m=view.begin(); tri=lambda F:np.concatenate([F[:,:3],F[:,[0,2,3]]])
for r,k in enumerate(['sf','sm','rf','rm','pl','ge']):
    P=d[k+'P']; top=P[:,2].max(); h=23.5 if k in('pl','ge') else 26; T=tri(d[k+'F']); T=T[(P[T][:,:,2]>top-h).all(1)&(np.abs(P[T][:,:,0])<14).all(1)]; q=P[(P[:,2]>top-20)&(np.abs(P[:,0])<14)]; cy=(q[:,1].min()+q[:,1].max())/2; cx=0 if k not in('pl','ge') else (q[:,0].min()+q[:,0].max())/2
    parts=[(P,T,[.5,.38,.31])]+[(d[k+s+'P'],tri(d[k+s+'F']),[.7,.7,.7]) for s in'LR' if k+s+'P' in d]
    for i,a in enumerate((0,38,90)):
        for Q,U,c in parts: view.add(m,Q-[cx,0,top],U,np.tile(c,(len(Q),1)),((r%3)*84+i*27,0,-(r//3)*29),a,(0,cy))
view.shot('/tmp/ref/packv.jpg',2000,480,112,-28,255)
