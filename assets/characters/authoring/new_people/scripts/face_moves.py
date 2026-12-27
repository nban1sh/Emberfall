"""The mouth that opens and the five expressions of a face, as movements of its points (cm)."""
from paint import *
import __main__ as B
def seam_z(K,X): return np.interp(X,*K['seam'])
def mouth_cut(P,T,K):
    """parts the lips: the line between them becomes an edge with a point of its own for each lip. rim: pairs (upper, lower) from one corner to the other"""
    mz,mw=K['mouth']; xs=[0,.6,1.2,1.8,mw-.2]
    for s in(1,-1):
        for a,b in zip(xs[:-1],xs[1:]):
            za,zb=(float(seam_z(K,np.float64(v))) for v in(a,b)); P,T=B.split(P,T,np.array([a*s,0,za]),np.array([-(zb-za)*s,0,b-a])/np.hypot(b-a,zb-za),lambda c,a=a,b=b:a-.4<=c[0]*s<=b+.3 and c[1]<-5 and abs(c[2]-mz)<1.1)
    P,T=B.clean(P,T); X=np.abs(P[:,0]); pts=np.array([seam_z(K,np.float64(v)) for v in xs]); line=np.interp(X,xs,pts); near_=np.min([np.where((X>=a-.45)&(X<=b+.35),np.abs(P[:,2]-(za+(X-a)*(zb-za)/(b-a))),9) for a,b,za,zb in zip(xs[:-1],xs[1:],pts[:-1],pts[1:])],0); on=(near_<.03)&(X<=xs[-1]+.02)&(P[:,1]<-5)
    E=np.unique(np.sort(np.concatenate([T[:,:2],T[:,1:],T[:,[2,0]]]),1),axis=0); E=E[on[E].all(1)]
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import dijkstra
    off=np.abs(P[:,2]-line); w=np.linalg.norm(P[E[:,0]]-P[E[:,1]],axis=1)*(1+60*(off[E[:,0]]+off[E[:,1]])); from scipy.sparse.csgraph import connected_components; l=connected_components(coo_matrix((w,(E[:,0],E[:,1])),shape=(len(P),)*2),directed=False)[1]; ids=np.where(on)[0]; ids=ids[l[ids]==l[ids[X[ids].argmin()]]]; left,right=ids[P[ids,0].argmin()],ids[P[ids,0].argmax()]
    d,pr=dijkstra(coo_matrix((w,(E[:,0],E[:,1])),shape=(len(P),)*2),directed=False,indices=left,return_predecessors=True); assert np.isfinite(d[right]),'Error: the lips are not one line'; path=[right]
    while path[-1]!=left: path.append(pr[path[-1]])
    path=path[::-1]; px=P[path]
    print('mouth',len(path),'points, from',P[path[0]].round(2),'to',P[path[-1]].round(2)); inner=path[1:-1]; new={v:len(P)+i for i,v in enumerate(inner)}; P=np.concatenate([P,P[inner]]); T=T.copy(); c=P[T].mean(1); low=c[:,2]<np.interp(c[:,0],px[:,0],px[:,2])
    for t in np.where(low&np.isin(T,inner).any(1))[0]: T[t]=[new.get(v,v) for v in T[t]]
    return P,T,[(path[0],path[0])]+[(v,new[v]) for v in inner]+[(path[-1],path[-1])]
def lower_lip(P,T,rim): m=np.zeros(len(P)); m[[b for a,b in rim[1:-1]]]=1; m[[a for a,b in rim[1:-1]]]=-1; return m
def spare(cov,n,s=24):
    """empty places on the painted sheet for the inside of the mouth"""
    out=[]; H_,W_=cov.shape
    for y in range(0,H_-s,s):
        for x in range(0,W_-s,s):
            if not cov[max(y-8,0):y+s+8,max(x-8,0):x+s+8].any() and all(abs(y-a)+abs(x-b)>=2*s for a,b in out):
                out.append((y,x))
                if len(out)==n: return out
    raise SystemExit('Error: no room on the sheet')
def mouth_bag(P,rim,dark,white):
    """a dark pocket behind the lips and a row of upper teeth. side: -1 moves with the skull, 1 with the jaw"""
    U=np.array([P[a] for a,b in rim]); L=np.array([P[b] for a,b in rim]); n=len(rim); mid=(1-np.linspace(-1,1,n)**4)[:,None]; bk=lambda A,d,z:A*[.92,1,1]+mid*[0,d,z]
    V=[U,bk(U,1.2,.5),bk(U,3.2,-.1),bk(L,1.2,-.5),L]; Q=np.concatenate(V); T=[]
    for r in range(4):
        for i in range(n-1): a=r*n+i; T+=[(a,a+1,a+n+1),(a,a+n+1,a+n)]
    side=np.concatenate([-np.ones(n),-np.ones(n),0*np.ones(n),np.ones(n),np.ones(n)])
    k=np.interp(np.linspace(0,1,9),np.linspace(0,1,n),np.arange(n)); C=np.stack([np.interp(k,np.arange(n),U[:,j]) for j in range(3)],1)*[.86,1,1]; tee=np.concatenate([C+[0,.55,.35],C+[0,.60,-.28]]); T0=len(Q); T1=[t for i in range(8) for t in((T0+i,T0+i+1,T0+i+10),(T0+i,T0+i+10,T0+i+9))]
    Q=np.concatenate([Q,tee]); side=np.r_[side,-np.ones(18)]; TW,TH=B.S.TW,B.S.TH; at_=lambda b,m:np.tile([(b[1]+12)/TW,(b[0]+12)/TH],(m,3,1)); T=np.array(T); T1=np.array(T1); m=len(Q); T=np.concatenate([T,T[:,::-1]+m,T1,T1[:,::-1]+m]); a=len(T)-2*len(T1); return np.concatenate([Q,Q]),T,np.tile([0,-1.,0],(2*m,1)),np.concatenate([at_(dark,a),at_(white,2*len(T1))]),np.r_[side,side]
def expressions(P,K,sex,side,n0):
    M=sex=='male'; x,Y,Z=P.T; X=np.abs(x); s=np.sign(x); fr=ss(1.,-3.,Y); ex,ez=K['eye']; mz,mw=K['mouth']; g=lambda cx,cz,rx,rz:np.exp(-((X-cx)/rx)**2-((Z-cz)/rz)**2)*fr; vec=lambda a,b,c:np.stack([a*np.ones_like(X),b*np.ones_like(X),c*np.ones_like(X)],1)
    t,up,lo=almond(K,X,Z); ry=ballfront(K,X,Z); hw=K['open'][0]; ball=(np.abs(X-ex)<hw+.05)&(Z<up+.02)&(Z>lo-.02)&(np.abs(Y-ry)<.10)&(Y<-2); free=~ball
    above=ss(np.maximum(up,ez)+.25,np.maximum(up,ez)+1.5,Z); by=168.1 if M else 168.9; inn=np.arange(len(P))>=n0; D={}
    c=g(mw+.1,mz+.1,1.5,1.3); ck=g(K['cheek'][0][0]-.3,K['cheek'][0][2]-.2,2.,1.3)*(Z<ez-1.); q=np.clip(X/mw,0,1.0); past=ss(mw+2.3,mw,X); line0=seam_z(K,X); band=np.exp(-(np.abs(Z-line0)/2.1)**3)*fr*past; curve=q**(1.7 if M else 1.3)
    up_=(.68 if M else .30)*curve+(-.04 if M else .10)*(1-q); lipz=np.exp(-((Z-line0)/.9)**2)*past*fr      # the corners go out, back and a little up in one even curve
    D['Smile_01']=vec(s,0,0)*((.40 if M else .62)*q*band)[:,None]+vec(0,1,0)*(.30*q**2*band)[:,None]+vec(0,0,1)*(up_*band-.12*(Z-line0)*lipz)[:,None]
    ap=g(4.0,ez-4.1,2.0,1.5)*(1-.6*band); D['Smile_01']+=vec(.12*s,-.26,.34)*ap[:,None]                                                     # the cheeks lift
    low_=ss(lo-1.5,lo-.05,Z)*(Z<ez+.1)*np.exp(-((X-ex)/(hw*1.05))**4)*fr; D['Smile_01']+=vec(0,-.05,.26)*low_[:,None]                       # and push the lower lids up
    D['Smile_01']+=((vec(.10*s,0,.85)*(g(1.8,by-.4,2.2,1.4)*above)[:,None]+vec(0,0,-.22)*(g(6.4,by,1.7,1.2)*above)[:,None]) if M else vec(0,0,.22)*(np.exp(-((X-4.2)/3.4)**4-((Z-by+.2)/1.5)**2)*fr*above)[:,None])   # brows at ease
    b1=g(1.9,by-.2,1.9,1.2)*above; b2=g(6.2,by,1.6,1.1)*above; D['Angry_01']=vec(-.28*s,-.22,-.85)*b1[:,None]+vec(0,0,.35)*b2[:,None]+vec(-.05*s,0,-.38)*c[:,None]+vec(0,-.05,.18)*g(1.4,161.6,1.1,.8)[:,None]
    D['Brow_Up']=vec(0,0,1.0)*(np.exp(-((X-4.)/3.8)**4-((Z-by-.2)/1.7)**2)*fr*above)[:,None]
    # the upper lid slides down over the eye
    skin=ss(.04,.14,ry-Y)*(Z>ez-.6); w=ss(up+1.35,up+.12,Z)*(1-ss(.92,1.12,np.abs(X-ex)/hw))*skin*fr*(Z>up-.12); nz=Z-(up-lo+.04)*w; ny=ballfront(K,X,nz)-.22; D['Blink']=np.stack([0*X,np.where(w>.02,np.minimum(ny-Y,.25)*np.minimum(w*1.4,1),0),nz-Z],1)
    # the jaw turns on a hinge in front of the ear
    hy,hz=K['ear'][1]-1.5,161.3; a=math.radians(13); dy,dz=Y-hy,Z-hz; J=np.stack([-.03*x,dy*(math.cos(a)-1)-dz*math.sin(a),dy*math.sin(a)+dz*(math.cos(a)-1)],1); line=seam_z(K,X)
    lip=ss(mw+.9,mw-.35,X)*(Y<-4); wide=ss(mz+2.6,mz-1.6,Z); hard=(Z<line).astype(float); from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import dijkstra   # near the mouth: whichever lip is closer along the skin
    T=B.T; q=P[:n0]; E=np.concatenate([T[:,:2],T[:,1:],T[:,[2,0]]]); G_=coo_matrix((np.linalg.norm(q[E[:,0]]-q[E[:,1]],axis=1)+1e-6,(E[:,0],E[:,1])),shape=(n0,n0)).tocsr(); far=[dijkstra(G_,directed=False,indices=np.where(side[:n0]==s_)[0],min_only=True,limit=4.) for s_ in(-1,1)]; ok=np.isfinite(far[0])|np.isfinite(far[1]); hard[:n0]=np.where(ok&(far[0]!=far[1]),far[1]<far[0],hard[:n0]); hard=np.where(side>0,1,np.where(side<0,0,hard)); w=(wide*(1-lip)+hard*lip)*ss(hy,hy-7.5,Y)*ss(150.5,154.,Z); w=np.where(inn,np.where(side>0,1,np.where(side<0,0,.5))*ss(mw+.9,mw-.35,X)+(1-ss(mw+.9,mw-.35,X))*w,w); D['Jaw_Open']=J*w[:,None]
    for k in D: D[k]=np.where(ball[:,None],0,D[k])
    return {k:D[k] for k in('Smile_01','Angry_01','Blink','Jaw_Open','Brow_Up')}
