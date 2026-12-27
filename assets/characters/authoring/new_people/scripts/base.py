"""The heads: the realistic woman and man from Blender's Human Base Meshes (CC0), pushed toward the game's style and size.
Centimetres, front -y, the wearer's left +x. warp() moves points; everything is a gentle push of the whole skin, so the anatomy stays."""
import numpy as np
from scipy.interpolate import PchipInterpolator
from sdf import ss
D=np.load('/mnt/project-files/new-humans/base/heads.npz') if False else np.load('/tmp/ref/heads.npz')
W={'female':dict(top=164.14,front=-14.26,at=-9.2,
   z=[(0,178.0),(5,172.4),(10.7,165.8),(15.6,160.7),(17.7,158.5),(22.2,153.9),(24.5,151.5),(30,145.),(36,138.)],
   x=1.085,y=1.09,
   push=[ # centre (x from the middle, y, z below the top), reach, scale round the centre, move
     ((3.29,-12.4,10.7),(2.7,3.4,2.0),(1.56,1.12,1.62),(.24,0,.10)),     # eyes: larger, almond
     ((0,-15.5,14.0),(1.9,2.6,1.9),(.68,.98,.90),(0,.40,.20)),            # nose: slimmer and a little shorter
     ((0,-15.4,17.7),(2.9,2.2,1.4),(.95,1.,1.08),(0,.22,0)),              # mouth: smaller, fuller
     ((2.3,-14.,17.4),(1.0,2.2,.9),(1.,1.,1.),(0,.05,.36)),              # its corners: up
     ((6.0,-7.,19.5),(3.2,6.,3.4),(1.,1.,1.),(-.55,0,0)),                 # jaw: tapers to the chin
     ((0,-14.,21.6),(2.4,2.5,1.6),(.86,1.,1.),(0,.10,0)),
     ((8.6,-4.4,12.6),(2.6,3.,3.6),(1.,.92,.90),(-.35,0,0))]),            # ears: smaller, closer
 'male':dict(top=168.44,front=-14.4,at=-8.2,
   z=[(0,178.5),(5,172.9),(11.07,165.7),(16.0,160.5),(18.2,158.2),(23.0,153.3),(25.5,150.7),(31,144.8),(36,139.)],
   x=1.085,y=1.09,
   push=[
     ((3.29,-12.4,11.07),(2.2,3.2,1.8),(1.34,1.06,1.30),(.14,0,0)),
     ((0,-14.6,9.3),(6.,2.2,1.1),(1.,1.,1.),(0,-.30,-.15)),               # brow: heavier, lower
     ((0,-15.5,14.0),(1.7,2.8,2.2),(.80,1.0,.96),(0,.05,.10)),             # nose: narrower, straighter
     ((5.6,-5.5,20.4),(3.0,5.5,2.4),(1.,1.,1.),(.75,-.1,0)),              # jaw: wide and square
     ((5.2,-10.5,17.2),(2.2,3.,2.0),(1.,1.,1.),(-.30,.25,0)),             # cheek: flat between cheekbone and jaw
     ((0,-15.4,17.9),(3.,2.2,1.4),(.96,.94,.82),(0,.15,0)),               # lips: thinner
     ((0,-14.,21.8),(3.,2.5,1.6),(1.22,1.,1.),(0,-.35,0)),                # chin: broad and forward
     ((8.6,-4.4,12.6),(2.6,3.,3.6),(1.,1.,1.),(-.3,0,0))])}
def calm(sex,n=70):
    """irons out the small folds of cheeks, forehead and jaw; eyes, nose, lips and ears keep their shape"""
    K=W[sex]; P=D[sex+'P'].copy(); F=D[sex+'F']; E=np.unique(np.sort(np.concatenate([F[:,[0,1]],F[:,[1,2]],F[:,[2,3]],F[:,[3,0]]]),1),axis=0); X=np.abs(P[:,0]); H=K['top']-P[:,2]; ez=K['z'][2][0]
    g=lambda c,r:np.exp(-((((np.stack([X,P[:,1],H],1)-c)/r)**2).sum(1))**2); keep=np.maximum.reduce([g((3.29,-12.6,ez),(1.75,3.,.88)),g((0,-15.5,ez+3.2),(1.9,4.,2.6)),g((0,-15,ez+7.),(3.1,3.5,1.35)),g((8.4,-4.4,12.6),(2.4,4.,4.2))]); m=np.clip(1-keep*1.6,0,1)[:,None]*ss(26,22,H)[:,None]; c=np.bincount(E.ravel(),minlength=len(P))[:,None]
    from scipy.sparse import coo_matrix; A=coo_matrix((np.ones(2*len(E)),(np.r_[E[:,0],E[:,1]],np.r_[E[:,1],E[:,0]])),shape=(len(P),)*2).tocsr()
    for i in range(n): P+=m*(.5 if i%2==0 else -.47)*(A@P/np.maximum(c,1)-P)
    for i in range(n//2): P+=m*.5*(A@P/np.maximum(c,1)-P)
    return P
def warp(sex,P):
    K=W[sex]; P=np.array(P,float); s=np.where(P[:,0]<0,-1.,1.); X=np.abs(P[:,0]); Y=P[:,1].copy(); H=K['top']-P[:,2]; q=np.stack([X,Y,H],1); d=np.zeros_like(q)
    for c,r,k,m in K['push']:
        e=(q-c)/r; w=np.exp(-((e*e).sum(1))**1.5); mid=1. if c[0] else 1.; d+=w[:,None]*((q-c)*(np.array(k)-1)+np.array(m)*[1,1,-1])
    d[:,0]*=ss(0,1.3,X) if False else np.where(d[:,0]<0,ss(0,1.6,X),1); q=q+d; q[:,0]=np.where(X<1e-6,0,np.maximum(q[:,0],0)); a=np.array(K['z']); f=PchipInterpolator(a[:,0],a[:,1],extrapolate=True)
    return np.stack([s*q[:,0]*K['x'],(q[:,1]-K['front'])*K['y']+K['at'],f(q[:,2])],1)
def tris(F): return np.concatenate([F[:,:3],F[:,[0,2,3]]])
def eyes(sex):
    """the two eyeballs, warped, as (centre, radii)"""
    o=[]
    for s in'LR':
        c,r=D[sex+s][:3],D[sex+s][3:]; p=warp(sex,np.array([c]+[c+v for j in range(3) for v in(np.eye(3)[j]*r[j],-np.eye(3)[j]*r[j])])); o.append((p[0],np.array([abs(p[1+2*j]-p[2+2*j])[j]/2 for j in range(3)])))
    return o

def normals(P,F):
    T=tris(F); a=P[T]; n=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]); N=np.zeros_like(P); [np.add.at(N,T[:,i],n) for i in range(3)]; return N/(np.linalg.norm(N,axis=1,keepdims=True)+1e-9)
def ell_(p,c,r): q=(p-np.float32(c))/np.float32(r); a=np.sqrt((q*q).sum(-1)+1e-6); b=np.sqrt(((q/np.float32(r))**2).sum(-1)+1e-9); return a*(a-1)/b
LO,ST,SH=np.array([-.45,-14.,143.]),.15,(82,190,242)
def field(sex):
    """how far each point of a fine grid is from the skin (minus inside), kept in a file"""
    import os,hashlib; from scipy.spatial import cKDTree; from scipy.ndimage import spline_filter
    key=hashlib.md5((open(__file__).read()+sex).encode()).hexdigest()[:10]; fn=f'/tmp/ref/field_{key}.npy'
    if os.path.exists(fn): return np.load(fn)
    P=warp(sex,calm(sex)); N=normals(P,D[sex+'F']); G=np.stack(np.meshgrid(*[LO[i]+ST*np.arange(SH[i]) for i in range(3)],indexing='ij'),-1).reshape(-1,3); d,i=cKDTree(P).query(G,6,workers=4)
    v=np.zeros(len(G)); w=1/(d*d+.004)
    for j in range(6): v+=w[:,j]*((G-P[i[:,j]])*N[i[:,j]]).sum(1)
    v/=w.sum(1); far=ss(.25,.6,d[:,0]); v=v*(1-far)+np.where(v<0,-1,1)*d[:,0]*far; v=v.reshape(SH).astype(np.float32); np.save(fn,spline_filter(v,3).astype(np.float32)); return np.load(fn)
def skin(sex):
    from scipy.ndimage import map_coordinates; A=field(sex); lo,hi=LO,LO+ST*(np.array(SH)-1)
    def f(p):
        q=p.reshape(-1,3); c=np.clip(q,lo,hi); return (map_coordinates(A,((c-lo)/ST).T.astype(np.float32),order=3,prefilter=False,mode='nearest')+np.linalg.norm(q-c,axis=1)).reshape(p.shape[:-1]).astype(np.float32)
    return f
def measure(sex):
    """where the lids, the lips and their parting line are, seen from the front"""
    from scipy.interpolate import interp1d; f=skin(sex); xs=np.arange(0,7,.05); zs=np.arange(153,170,.05); ys=np.arange(-13,-2,.05); X,Z=np.meshgrid(xs,zs,indexing='ij'); front=np.full(X.shape,9.)
    for y in ys[::-1]: v=f(np.stack([X,np.full_like(X,y),Z],-1)); front=np.where(v<0,y,front)
    c,r=eyes(sex)[0]; e=1-((X-c[0])/r[0])**2-((Z-c[2])/r[2])**2; b=np.where(e>0,c[1]-r[1]*np.sqrt(np.clip(e,0,1)),9.); op=(b<front-.01)&(np.abs(Z-c[2])<2.2)&(np.abs(X-c[0])<2.6); col=op.sum(1)>=3; i=np.where(col)[0]; x0,x1=xs[i[0]],xs[i[-1]]; up=np.array([zs[op[k]].max() for k in i]); lo=np.array([zs[op[k]].min() for k in i])
    return dict(xs=xs,zs=zs,front=front,x=xs[i],up=up,lo=lo,ball=(c,r))

def landmarks(sex):
    """what the paint and the expressions need to know, measured on the head itself (kept in a file)"""
    import os,hashlib,pickle; key=hashlib.md5((open(__file__).read()+sex).encode()).hexdigest()[:10]; fn=f'/tmp/ref/marks_{key}.pkl'
    if os.path.exists(fn): return pickle.load(open(fn,'rb'))
    m=measure(sex); f,xs,zs=m['front'],m['xs'],m['zs']; g=158.5 if sex=='female' else 158.2; w=(zs>g-.75)&(zs<g+.75); X=np.arange(0,2.45 if sex=='female' else 2.75,.05); line=[]
    for x in X: y=f[int(round(x/.05))][w]; y=np.where(y>8,0,y); z=zs[w]; top=y>=y.max()-.051; line.append(z[top].mean())
    c=np.polyfit(X,line,4); seam=np.polyval(c,X); sm=lambda v:np.convolve(np.pad(v,2,mode='edge'),np.ones(5)/5,'valid')
    o=dict(x=m['x'],up=sm(m['up']),lo=sm(m['lo']),ball=m['ball'],sx=X,sz=seam,sy=np.polyval(np.polyfit(X,[f[int(round(x/.05))][(zs>g-1.2)&(zs<g+1.6)].min() for x in X],3),X)); print(sex,'eye',o['x'][0].round(2),o['x'][-1].round(2),'highest',o['up'].max().round(2),'lowest',o['lo'].min().round(2),'lips part',np.round(line[::6],2),seam[::6].round(2)); pickle.dump(o,open(fn,'wb')); return o
