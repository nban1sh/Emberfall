"""The bodies: the realistic woman and man of Blender's Human Base Meshes (CC0), brought into the game skeleton's pose (arms straight out, legs straight
down) and proportions. Centimetres, front -y, the wearer's left +x; only the left half is used, the other mirrors it."""
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from sdf import ss
from base import tris,normals
R=np.load('/tmp/ref/bodies.npz')
Q={'male':dict(sh=(18.0,.9,132.5),pit=(16.3,114.),top=(13.5,141.),hip=(9.2,-1.,87.),groin=(0.,76.),side=(18.5,93.),toe=(.354,-.935),sole=-.5),
 'female':dict(sh=(15.0,.6,130.5),pit=(13.6,115.),top=(11.5,137.5),hip=(9.0,.3,85.),groin=(0.,74.5),side=(18.5,91.),toe=(.231,-.973),sole=.25)}
def edges(F): return np.unique(np.sort(np.concatenate([F[:,[0,1]],F[:,[1,2]],F[:,[2,3]],F[:,[3,0]]]),1),axis=0)
def around(E,n): return coo_matrix((np.ones(2*len(E)),(np.r_[E[:,0],E[:,1]],np.r_[E[:,1],E[:,0]])),shape=(n,n)).tocsr()
def spread(A,w,n):
    c=np.asarray(A.sum(1)).ravel()
    for _ in range(n): w=.5*w+.5*(A@w)/c
    return w
def turn(P,o,a,b,w):
    """turns by w times the angle from a to b, round the point o"""
    a,b=np.array(a,float)/np.linalg.norm(a),np.array(b,float)/np.linalg.norm(b); k=np.cross(a,b); s=np.linalg.norm(k); th=np.arctan2(s,a@b)*w[:,None]; k=k/s; q=P-o
    return o+q*np.cos(th)+np.cross(k,q)*np.sin(th)+k*(q@k)[:,None]*(1-np.cos(th))
def side_of(E,P,mask,seed):
    """the connected part of mask that holds the seed vertex"""
    e=E[mask[E].all(1)]; l=connected_components(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(len(P),)*2),directed=False)[1]; return mask&(l==l[seed])
def straight(sex,say=False):
    K=Q[sex]; P=R[sex+'P'].copy(); F=R[sex+'F']; A=around(edges(F),len(P)); c=np.asarray(A.sum(1)); raw=P; soft=P.copy()
    # sharpen the muscles on the whole body, before anything moves
    for _ in range(6): soft=.5*soft+.5*(A@soft)/c
    S=soft.copy()
    for _ in range(90): S=.5*S+.5*(A@S)/c
    D=soft-S; M=D.copy()
    for _ in range(90): M=.5*M+.5*(A@M)/c
    D=D+(G[sex]['clear'])*(D-M); D=D*np.minimum(1,1.6/(np.linalg.norm(D,axis=1,keepdims=True)+1e-9))      # muscles stand out; the limbs do not swell
    P=soft+(G[sex]['sharp']*ss(2,14,P[:,2])*ss(150,140,P[:,2])*(1-.9*ss(33,36,np.abs(P[:,0]))))[:,None]*D; P[np.abs(raw[:,0])<.05,0]=0; F=F[(P[F][:,:,0]>.05).any(1)]; u=np.unique(F); b=np.full(len(P),-1); b[u]=np.arange(len(u)); P=P[u]; F=b[F]; P[P[:,0]<=.05,0]=0; E=edges(F); A=around(E,len(P)); x,y,z=P.T; sh=np.array(K['sh']); hip=np.array(K['hip'])
    # arm: everything on the hand's side of a line from the top of the shoulder to the armpit
    (tx,tz),(px,pz)=K['top'],K['pit']; arm=((x-px)*(tz-pz)-(z-pz)*(tx-px)>0)&(z>60); hand=np.where(z>60,x,0).argmax(); arm=side_of(E,P,arm,hand); far=np.linalg.norm(P-sh,axis=1)*arm; tip=P[far.argmax()]
    d=(tip-sh)/np.linalg.norm(tip-sh); cen=[]
    for t in np.arange(8,62,2.): q=P[arm&(np.abs((P-sh)@d-t)<1.)]; cen.append((t,*((q.min(0)+q.max(0))/2),len(q),*(np.ptp(q,0)/2)))
    cen=np.array(cen)
    (sx,sz),(gx,gz)=K['side'],K['groin']; leg=(z<gz+(sz-gz)*np.clip((x-gx)/(sx-gx),0,1.2))&(x>.2)&~arm; leg=side_of(E,P,leg,np.where((x>5)&(z<30),-z,-999).argmax())
    lc=[]
    for t in np.arange(6,76,4.): q=P[leg&(np.abs(z-t)<1.)]; lc.append((t,*((q.min(0)+q.max(0))/2)[:2],*(np.ptp(q,0)/2)[:2]))
    if say: print(sex,'arm tip',tip.round(1)); print(cen.round(1)); print('leg'); print(np.array(lc).round(1))
    return P,F,E,A,arm,leg,cen,np.array(lc)

G={'male':dict(foot=(.93,.96,11.8),pit=(2.5,0.,9.,10.5,-30.),elbow=26,arm=[(18.6,6.1,138.2),(45.7,7.0,136.3),(71.9,5.7,136.)], ax=[(18,18.6),(44,45.7),(64.5,71.9)], ar=[(0,1.0),(20,1.09),(31,1.26),(37,1.21),(44,1.05),(51,1.05),(64,1.02)],
    hip=(8.3,1.6,88.),knee=(9.7,.6,51.),kz=45.5,z=[(0,1.),(9,12.),(28,30.),(36,39.),(45.5,51.),(62,67.5),(76,81.3),(86,92.),(102,108.5),(117,123.),(133,138.7),(141,146.3),(150,155.)],
    x=[(76,.82),(88,.85),(103,.90),(112,1.03),(122,1.13),(133,1.10),(141,1.06)], y=[(76,.96,3.8),(90,.94,4.6),(105,.98,5.2),(118,1.03,5.4),(128,1.08,5.4),(141,1.05,6.2)], lx=[(0,.95),(9,.84),(18,.88),(30,.95),(36,.95),(45,.88),(65,.86),(80,.86)], sharp=.8,clear=1.6),
 'female':dict(foot=(.95,.93,10.8),pit=(2.5,-1.,7.,11.,-8.5),elbow=25,arm=[(16.7,5.2,138.),(41.6,5.7,135.3),(67.5,3.9,134.7)], ax=[(15,16.7),(40,41.6),(61,67.5)], ar=[(0,1.03),(20,1.10),(28,1.30),(34,1.26),(41,.97),(48,.95),(61,1.07)],
    hip=(9.3,1.3,87.),knee=(9.6,-.2,49.2),kz=44.5,z=[(0,1.),(9,11.),(28,30.),(36,38.5),(44.5,49.4),(62,67.5),(74.5,80.),(85,91.2),(105,113.6),(118,127.4),(131,138.9),(138,145.8),(150,157.)],
    x=[(74,.96),(85,1.05),(95,1.0),(105,.95),(115,1.0),(131,1.04),(138,1.0)], y=[(74,1.0,1.8),(85,1.0,2.2),(97,.95,3.3),(105,.93,3.7),(118,.95,4.6),(131,1.0,4.8),(140,1.,6.)], lx=[(0,.97),(9,.86),(18,.89),(30,.91),(36,.91),(45,.85),(65,.99),(80,1.0)], sharp=.6,clear=.6)}
u_=lambda v:np.array(v,float)/np.linalg.norm(v)
def tab(a,x): a=np.array(a,float); x=np.clip(x,a[0,0],a[-1,0]); r=[PchipInterpolator(a[:,0],a[:,j])(x) for j in range(1,a.shape[1])]; return r[0] if len(r)==1 else r
def lin(a,x): a=np.array(a,float); return PchipInterpolator(a[:,0],a[:,1],extrapolate=True)(x)
def line(P,m,ax,vals,step):
    """middle of a limb along one direction, smoothed"""
    o=[]
    for v in vals:
        q=P[m&(np.abs(P[:,ax]-v)<step)]
        if len(q)>8: o.append((v,*((q.min(0)+q.max(0))/2)))
    return np.array(o)
def stroke(P,pts,w):
    """1 on a line drawn on the front or the back, fading over w cm"""
    q=P[:,[0,2]]; d=np.full(len(P),99.); pts=np.array(pts,float)
    for a,b in zip(pts[:-1],pts[1:]): t=np.clip((q-a)@(b-a)/((b-a)@(b-a)),0,1); d=np.minimum(d,np.linalg.norm(q-a-t[:,None]*(b-a),axis=1))
    return np.exp(-(d/w)**2)
def muscles(P,N):
    """swellings (+) and grooves (-) in cm, for the clear, drawn muscles of the sheets"""
    f,b=ss(.0,-.5,N[:,1]),ss(.0,.5,N[:,1]); x,z=P[:,0],P[:,2]; g=lambda cx,cz,rx,rz,a=0.:np.exp(-(((x-cx)*np.cos(a)+(z-cz)*np.sin(a))/rx)**2-((-(x-cx)*np.sin(a)+(z-cz)*np.cos(a))/rz)**2); l=lambda pts,w:stroke(P,pts,w)
    back=-.62*l([(0,140),(0,103)],1.3)+.50*l([(3.2,119),(3.0,104)],1.7)+.75*g(11.5,130.5,4.2,2.8,-.35)-.60*l([(4.6,136),(5.8,129),(8.5,125.6),(14.,124.6)],1.1)-.45*l([(5.,136.4),(11,135.6),(16.5,137.2)],1.0)+.55*g(4.4,132,1.8,5.)+.60*g(13.2,119,3.2,5.4,.35)-.45*l([(.8,111),(6.5,120),(9.,124.5)],1.2)-.45*l([(17.5,142),(18.6,136),(18.2,131)],1.1)
    side=sum(-.42*l([(11.2+.5*i,121.8-3.7*i),(16.5,125.2-3.7*i)],.8) for i in range(4))*ss(8,11,x)*ss(18,16,x)-.35*l([(9.6,121),(9.3,112),(11.5,104)],1.1)
    front=side-.55*l([(0,139),(0,122)],1.1)-.45*l([(1.5,124.2),(6.5,122.8),(12.,125.6)],1.0)-.35*l([(16.8,141),(17.2,134),(15.5,128.5)],1.1)
    arm=-.45*l([(23.5,143),(30.5,138.2),(24.5,132.5)],1.0)*(1-.3*f)-.35*l([(31.,138.6),(42.,137.4)],.9)*b-.35*l([(30.,137.2),(43.,135.6)],.9)*f-.30*l([(47.,136.4),(58.,136.2)],.9)
    back=1.4*back; return arm+front*f+back*b+side*(1-f)*(1-b)
BUST=np.array([(114,-7.8),(117,-8.3),(118.6,-9.2),(119.8,-11.8),(121,-14.0),(122.5,-15.6),(124.3,-16.3),(126.5,-16.0),(129,-14.7),(132,-12.4),(135,-9.6),(138,-6.6),(141,-3.3),(144,-1.)])
def posed(sex):
    P,F,E,A,arm,leg,cen,lc=straight(sex); K,g=Q[sex],G[sex]; sh=np.array(K['sh']); a0=arm.astype(float); up=ss(-5,3,P[:,2]-sh[2]); wa=(ss(.35,.95,spread(A,a0,30))*(1-up)+spread(A,a0,70)*up)[:,None]; 
    X=P.copy(); c=np.asarray(A.sum(1))
    if sex=='female': wa=wa*(1-ss(-4.5,-9.5,P[:,1])*ss(128,121,P[:,2])*ss(18,15,P[:,0]))[:,None]
    # the arm: straighten the elbow, then lift
    d=u_(cen[(cen[:,0]>=14)&(cen[:,0]<=26)][:,1:4].mean(0)-sh); el=sh+d*g['elbow']; wr=cen[np.abs(cen[:,0]-46).argmin(),1:4]; t=(P-sh)@d; e=ss(-5,5,t-g['elbow'])*wa[:,0]; P=turn(P,el,wr-el,d,e); P=turn(P,sh,d,(1,0,0),wa[:,0])
    # the leg: straighten the knee, then hang from the hip
    hip=np.array(K['hip']); L=np.array(lc); kz=g['kz']; kn=np.array([np.interp(kz,L[:,0],L[:,1]),np.interp(kz,L[:,0],L[:,2])-1.0,kz]); an=np.array([*L[1][1:3],10.]); want=u_(np.array(g['knee'])-np.array(g['hip'])); fall=ss(97,70,X[:,2])*(1-wa[:,0])
    P=turn(P,kn,an-kn,(0,.045,-1),ss(5,-5,X[:,2]-kz)*(1-wa[:,0])); k0=kn-hip; P=turn(P,hip,k0,want,fall)
    # sizes: torso by height, limbs along and around their own middle lines
    x,y,z=P.T; tx=x*tab(g['x'],z); sy,oy=tab(g['y'],z); T=np.stack([tx,y*sy+oy,lin(g['z'],z)],1)
    al=line(P,arm&(wa[:,0]>.95),0,np.arange(26,66,2.),.8); a=np.array(g['arm']); cy=np.interp(x,al[:,0],al[:,2]); cz=np.interp(x,al[:,0],al[:,3]); cy=np.where(x<30,cy*ss(18,30,x)+sh[1]*(1-ss(18,30,x)),cy); cz=np.where(x<30,cz*ss(18,30,x)+sh[2]*(1-ss(18,30,x)),cz)
    nx=lin(g['ax'],x); r=tab(g['ar'],x); U=np.stack([nx,(y-cy)*r+np.interp(nx,a[:,0],a[:,1]),(z-cz)*r+np.interp(nx,a[:,0],a[:,2])],1); w=ss(12.,24.,x)*wa[:,0]; T=T*(1-w)[:,None]+U*w[:,None]
    ll=line(P,leg,2,np.arange(6,74,3.),1.); nz=lin(g['z'],z); cx=np.interp(z,ll[:,0],ll[:,1]); cy=np.interp(z,ll[:,0],ll[:,2]); gl=np.array([(14.,9.2,2.6 if sex=='male' else 1.4),(g['knee'][2],g['knee'][0]+.4,g['knee'][1]),(82,g['hip'][0]+.9,g['hip'][1])]); r=tab(g['lx'],z)*1.02
    Lg=np.stack([(x-cx)*r+np.interp(nz,gl[:,0],gl[:,1]),(y-cy)*r+np.interp(nz,gl[:,0],gl[:,2])+1.2*np.exp(-((nz-36)/12)**2),nz],1); w=ss(82,64,z)*(1-wa[:,0]); T=T*(1-w)[:,None]+Lg*w[:,None]
    T[X[:,0]<.02,0]=0; T[:,0]=np.where(X[:,0]>=0,np.maximum(T[:,0],0),-1.)
    # the foot: turned to point forward, flat on the ground, heel and toes where the game's foot has them
    ank=np.array(lc)[1][1:3]; ax=np.array(K['toe']); g0,g1=g['foot'],gl[0]; o=X[:,:2]-ank; al_=o@ax; cr=o@np.array([-ax[1],ax[0]]); f=1-.14*ss(4,14,al_); Ft=np.stack([g1[1]+cr*g0[1]*f,g1[2]-al_*g0[0],np.interp(X[:,2],[K['sole'],9,20],[.1,g0[2],lin(g['z'],20.)])],1); w=ss(15,8.5,X[:,2])*(X[:,2]<40); T=T*(1-w)[:,None]+Ft*w[:,None]
    # lifting the arm pulls the armpit out into a flap: a new armpit is drawn between the ribs and the arm
    from scipy.sparse import diags; from scipy.sparse.linalg import spsolve
    q=X-np.array([K['pit'][0]+g['pit'][0],0,K['pit'][1]+g['pit'][1]]); free=((q[:,0]/g['pit'][2])**2+(q[:,2]/g['pit'][3])**2<1)&(X[:,1]>g['pit'][4]); Lp=(diags(1/np.ravel(c))@A-diags(np.ones(len(c)))).tocsr(); B=(Lp.T@Lp).tocsr(); i,j=np.where(free)[0],np.where(~free)[0]; Bi=B[i]; T[i]=spsolve(Bi[:,i].tocsc(),-Bi[:,j]@T[j])
    if sex=='female': T[:,0]-=1.5*np.exp(-(((T-np.array([12.5,-7.,126.5]))/[5.,6.,6.])**2).sum(1))
    if sex=='female':       # the breastbone and ribs come forward, so the chest isn't hollow; then a fuller bust
        x,y,z=T.T.copy(); fr=ss(1.,-4.,y); near=np.exp(-(((T-np.array([3.5,-9.,124.]))/[3.,4.,3.])**2).sum(1))[:,None]
        for i in range(25): T+=near*.5*((A@T)/c-T); T[X[:,0]<.02,0]=0
        T[:,1]-=fr*(1.9*np.exp(-(x/13.)**4-((z-131.5)/7.5)**2)*ss(142,137,z)+2.9*np.exp(-((x-7.9)/4.9)**2-((z-126.8)/5.1)**2)); T[:,2]-=fr*.5*np.exp(-((x-7.9)/4.5)**2-((z-125.)/4.)**2)
    if sex=='female':       # the profile of the bust: a long slope from the collarbone to a low point, round underneath
        x,y,z=T.T.copy(); fr=ss(1.,-4.,y); m=(np.abs(x-7.9)<1.2)&(y<0)&(z>112)&(z<146); zz=np.arange(114,145,1.); now=np.array([np.average(y[m],weights=np.exp(-((z[m]-q)/.7)**2)+1e-9) for q in zz])
        want=np.interp(zz,BUST[:,0],BUST[:,1]); d=np.interp(z,zz,want-now,left=0,right=0); wx=np.interp(z,[118,124,132,140],[5.0,5.2,5.4,6.5]); T[:,1]+=fr*d*np.exp(-np.abs((x-7.9)/wx)**2.4)
        near=np.exp(-(((T-np.array([7.9,-11.,126.]))/[7.,8.,9.])**2).sum(1))[:,None]
        for i in range(12): T+=near*.5*((A@T)/c-T); T[X[:,0]<.02,0]=0
    # iron the fold that lifting the arm leaves above the shoulder and in the armpit
    near=np.exp(-((T-np.array([17.,5.,137.]))/[9.,14.,11.])**2@np.ones(3))[:,None]; mid=X[:,0]<.02
    for i in range(110): T+=near*(.5 if i%2==0 else -.42)*((A@T)/c-T); T[mid,0]=0
    import handfit; T=handfit.fit(T,E,A,sex)
    Tm=np.concatenate([T,T*[-1,1,1]]); N=normals(Tm,np.concatenate([F,F[:,::-1]+len(T)]))[:len(T)]; N[mid,0]=0; T=T+N*(muscles(T,N)*(1. if sex=='male' else .30))[:,None]; T[mid,0]=0
    return T,F,wa[:,0]
LO,ST,SH=np.array([-1.4,-22.,4.]),.35,(228,138,424)
BOX={False:(LO,ST,SH),True:(np.array([1.,-19.,-1.4]),.17,(106,176,142)),'hand':(np.array([62.,-10.,124.]),.13,(250,200,140))}      # the body, the foot and the hand, the small parts on finer grids
def grid(sex,foot=False):
    """how far each point of a grid is from the skin (minus inside), kept in a file"""
    import os,hashlib; from scipy.spatial import cKDTree; from scipy.ndimage import spline_filter
    fn=f"/tmp/ref/body_{hashlib.md5((open(__file__).read().split('if __name__')[0]+open('/tmp/work/handfit.py').read()+sex+str(foot)).encode()).hexdigest()[:10]}.npy"
    if os.path.exists(fn): return np.load(fn)
    T,F,_=posed(sex); T=np.concatenate([T,T*[-1,1,1]]); n=len(T)//2; F=np.concatenate([F,F[:,::-1]+n]); N=normals(T,F); mid=np.abs(T[:,0])<.01; N[mid,0]=0; ok=np.linalg.norm(N,axis=1)>.1; T,N=T[ok],N[ok]/np.linalg.norm(N[ok],axis=1,keepdims=True)
    LO,ST,SH=BOX[foot]
    G_=np.stack(np.meshgrid(*[LO[i]+ST*np.arange(SH[i]) for i in range(3)],indexing='ij'),-1).reshape(-1,3); t=cKDTree(T); d,i=t.query(G_,1,workers=4); v=np.sign(((G_-T[i])*N[i]).sum(1))*d; b=np.where(d<1.8)[0]; d,i=t.query(G_[b],14,workers=4); w=1/(d*d+(.02 if foot else .12)); u=np.zeros(len(b))
    for j in range(14): u+=w[:,j]*((G_[b]-T[i[:,j]])*N[i[:,j]]).sum(1)
    k=ss(.9,1.7,d[:,0]); v[b]=u/w.sum(1)*(1-k)+v[b]*k; from scipy.ndimage import gaussian_filter; np.save(fn,spline_filter(gaussian_filter(v.reshape(SH),{False:1.7,True:1.0,'hand':.8}[foot]).astype(np.float32),3).astype(np.float32)); return np.load(fn)
def skin(sex,foot=False):
    from scipy.ndimage import map_coordinates; A=grid(sex,foot); LO,ST,SH=BOX[foot]; lo,hi=LO,LO+ST*(np.array(SH)-1)
    def f(p):
        q=p.reshape(-1,3); c=np.clip(q,lo,hi); return (map_coordinates(A,((c-lo)/ST).T.astype(np.float32),order=3,prefilter=False,mode='nearest')+np.linalg.norm(q-c,axis=1)).reshape(p.shape[:-1]).astype(np.float32)
    return f
if __name__=='__main__':
    import sys,view; m=view.begin(); import bpy; bpy.context.scene.cycles.samples=10
    for r,s in enumerate(('male','female')):
        if '-v' in sys.argv: straight(s,True)
        T,F,w=posed(s); M=T*[-1,1,1]; P=np.concatenate([T,M]); t=tris(F); t=np.concatenate([t,t[:,::-1]+len(T)]); C=np.tile([.5,.38,.31],(len(P),1))
        for i,a in enumerate((0,50,180)): view.add(m,P,t,C,(i*165,0,-r*185),a,(0,3))
        print(s); 
        for z in(82,86,92,100,108,114,122,128,134,138): q=T[(np.abs(T[:,2]-z)<.6)&((T[:,0]<17.5)|(z<120))]; print(z,q.max(0).round(1)[0],q.min(0).round(1)[1],q.max(0).round(1)[1],end=' ; ')
        print()
    view.shot('/tmp/ref/posed.jpg',2000,1400,165,-2,560)
