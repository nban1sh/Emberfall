"""Small toolkit for sculpting with distance fields. Centimetres, front is -y, the wearer's left is +x; points are given with x>=0 mirrored."""
import numpy as np, math
from scipy.interpolate import PchipInterpolator
V=lambda *a:np.array(a,np.float32)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def smin(a,b,k): h=np.maximum(k-np.abs(a-b),0)/k; return np.minimum(a,b)-h*h*k*.25
def smax(a,b,k): return -smin(-a,-b,k)
def rot(ax,deg):
    a=math.radians(deg); c,s=math.cos(a),math.sin(a); return {'x':np.array([[1,0,0],[0,c,-s],[0,s,c]]),'y':np.array([[c,0,s],[0,1,0],[-s,0,c]]),'z':np.array([[c,-s,0],[s,c,0],[0,0,1]])}[ax].astype(np.float32)
def ell(p,c,r,R=None):
    q=p-V(*c); 
    if R is not None: q=q@R      # R's columns are the ellipsoid's own axes
    r=V(*r); a=np.sqrt(((q/r)**2).sum(-1)+1e-6); b=np.sqrt(((q/r**2)**2).sum(-1)+1e-6/float(r.min())**2); return a*(a-1)/b
def ball(p,c,r): return np.sqrt(((p-V(*c))**2).sum(-1))-r
def cone(p,a,b,ra,rb,flat=None):
    """a limb from a to b, its radius going from ra to rb"""
    a,b=V(*a),V(*b); d=b-a; t=np.clip(((p-a)@d)/(d@d),0,1); q=p-a-t[...,None]*d
    if flat is not None: q=q*V(*flat)
    return np.sqrt((q*q).sum(-1))-(ra+(rb-ra)*t)
def tube(p,pts,rs):
    """a rounded string through several points, with a radius at each"""
    d=None
    for i in range(len(pts)-1): e=cone(p,pts[i],pts[i+1],rs[i],rs[i+1]); d=e if d is None else np.minimum(d,e)
    return d
def bend(pts,n=8):
    pts=np.array(pts,float); t=np.arange(len(pts)); u=np.linspace(0,len(pts)-1,(len(pts)-1)*n+1); from scipy.interpolate import CubicSpline; return CubicSpline(t,pts)(u)
def prof(z,pts): a=np.array(pts,float); a=a[np.argsort(a[:,0])]; return PchipInterpolator(a[:,0],a[:,1])(np.clip(z,a[0,0],a[-1,0])).astype(np.float32)
def loft(p,W,F,B,yc,n):
    """stacked slices: half width W(z), front F(z), back B(z), widest at yc(z); n(z) how square (2 is round)"""
    z=p[...,2]; w=prof(z,W); f=prof(z,F); b=prof(z,B); c=prof(z,yc); m=prof(z,n); dy=p[...,1]-c; h=np.where(dy<0,c-f,b-c)+1e-3; mm=np.where(dy<0,m,2.1)
    e=((p[...,0]/w)**2+1e-9)**(mm/2)+((dy/h)**2+1e-9)**(mm/2); r=np.sqrt(p[...,0]**2+dy**2); k=e**(1/mm); return r*(1-1/k)*.92
def surface(sdf,lo,hi,step):
    """marching cubes over one half, mirrored; returns points, triangles, normals"""
    from skimage.measure import marching_cubes
    ax=[np.arange(lo[i],hi[i]+step,step,dtype=np.float32) for i in range(3)]; ax[0]=np.concatenate([[-step],ax[0]]) if lo[0]==0 else ax[0]
    from concurrent.futures import ThreadPoolExecutor
    def part(xs): g=np.stack(np.meshgrid(xs,ax[1],ax[2],indexing='ij'),-1); g[...,0]=np.abs(g[...,0]); return sdf(g).astype(np.float32)
    with ThreadPoolExecutor(4) as ex: f=np.concatenate(list(ex.map(part,np.array_split(ax[0],16))))
    v,t,_,_=marching_cubes(f,0.); P=v*step+np.array([ax[0][0],ax[1][0],ax[2][0]]); t=t[:,::-1] if False else t
    if lo[0]==0:   # keep x>=0, weld at the middle, mirror
        on=P[:,0]<-1e-4; T=t[~on[t].any(1)]; P[:,0]=np.maximum(P[:,0],0); a=P[T]; T=T[np.linalg.norm(np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]),axis=1)>1e-9]
        u=np.unique(T); back=np.full(len(P),-1); back[u]=np.arange(len(u)); P=P[u]; T=back[T]; mid=P[:,0]<1e-4; n=len(P); m=np.where(mid,np.arange(n),np.arange(n)+n); P=np.concatenate([P,P*[-1,1,1]]); T=np.concatenate([T,m[T][:,::-1]])
        u=np.unique(T); back=np.full(len(P),-1); back[u]=np.arange(len(u)); P=P[u]; T=back[T]
    else: T=t
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components   # only the real shape, no crumbs
    l=connected_components(coo_matrix((np.ones(len(T)*2),(np.r_[T[:,0],T[:,1]],np.r_[T[:,1],T[:,2]])),shape=(len(P),)*2),directed=False)[1]; c=np.bincount(l[T[:,0]],minlength=l.max()+1); T=T[c[l[T[:,0]]]>.02*len(T)]; u=np.unique(T); back=np.full(len(P),-1); back[u]=np.arange(len(u)); P=P[u]; T=back[T]
    N=grad(sdf,P); a=P[T]; fn=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]); 
    if (fn*N[T[:,0]]).sum()<0: T=T[:,::-1]
    return P.astype(np.float32),T,N
def at(sdf,P): Q=P.astype(np.float32).copy(); Q[...,0]=np.abs(Q[...,0]); return sdf(Q)
def grad(sdf,P,h=.05):
    N=np.stack([at(sdf,P+h*np.eye(3)[i])-at(sdf,P-h*np.eye(3)[i]) for i in range(3)],-1); return N/(np.linalg.norm(N,axis=-1,keepdims=True)+1e-9)
def shade(sdf,P,N,hs=(.35,.8,1.6,3.2)):
    """how open each point is, 0 to 1"""
    o=0; 
    for h in hs: o=o+np.clip(at(sdf,P+N*h)/h,-.3,1)
    return np.clip(o/len(hs),0,1)
