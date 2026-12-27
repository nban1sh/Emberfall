"""Hair as big carved locks, each a solid leaf with a ridge, over a close cap."""
from paint import *
from scipy.interpolate import CubicSpline
unit=lambda v:v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-9)
class Locks:
    def __init__(s,sdf,seed=3): s.f=sdf; s.P=[];s.T=[];s.C=[];s.U=[];s.n=0; s.r=np.random.default_rng(seed)
    def push(s,P,T,C,U): s.P.append(P); s.T.append(T+s.n); s.C.append(C); s.U.append(U); s.n+=len(P)
    def skin(s,az,z,c=(0,2.5)):
        """the point on the head seen from outside at az degrees from the front (+ is the wearer's left), at height z"""
        a=math.radians(az); d=np.array([math.sin(a),-math.cos(a),0]); r=np.linspace(16,0,161); q=np.array([c[0],c[1],z])+d*r[:,None]; k=np.argmax(at(s.f,q)<0); return q[k]
    def out(s,P,least,pull=False):
        """pushes points until they stand at least so far off the head"""
        P=np.array(P,float); least=np.broadcast_to(least,len(P))
        for _ in range(4): d=at(s.f,P); n=grad(s.f,P,.2); e=least-d; P=P+n*(e if pull else np.maximum(e,0)+np.minimum(e+1.1,0)*.6)[:,None]
        return P
    def lock(s,pts,w,th,off=(.35,.8),root=.6,peak=.38,tip=.03,flat=None,n=11,tone=None,hug=True,curl=0.,pull=False):
        """pts: control points root to tip; w: width; th: thickness; off: height over the skin at root and tip"""
        P=CubicSpline(np.linspace(0,1,len(pts)),np.array(pts,float))(np.linspace(0,1,n)); t=np.linspace(0,1,n)
        if hug: P=s.out(P,off[0]+(off[1]-off[0])*t,pull)
        T=unit(np.gradient(P,axis=0)); N=grad(s.f,P,.3) if flat is None else (np.repeat(unit(np.array(flat,float))[None],n,0) if np.ndim(flat)==1 else unit(CubicSpline(np.linspace(0,1,len(flat)),np.array(flat,float))(np.linspace(0,1,n)))); S=unit(np.cross(N,T)); U=np.cross(T,S)
        k=np.where(t<peak,root+(1-root)*np.sin(t/peak*math.pi/2),np.maximum(np.clip(np.cos((t-peak)/(1-peak)*math.pi/2),0,1)**.8,tip)); hw=w/2*k; h=th*k**.75
        # section: a flat back, bevelled sides and a ridge a little off the middle
        prof=[(-1.,-.06),(-.55,.50),(.22,1.),(.80,.46),(1.,-.06),(0,-.30)]; prof=[prof[k] for k in(0,1,2,2,3,4,4,5,0)]; m=len(prof); tn=s.r.uniform(.90,1.08) if tone is None else tone; Q=[];C=[];Uv=[]; u0=s.r.uniform(0,.05)
        for i in range(n):
            for x,y in prof: Q.append(P[i]+S[i]*x*hw[i]+U[i]*(y*h[i]+curl*abs(x)*-hw[i])); C.append(tn*(.70+.34*min(t[i]*1.6,1))*(1.10 if y>.9 else (.58 if y<0 else .95))); Uv.append((u0,t[i]*2))
        F=[]
        for i in range(n-1):
            for j in(0,1,3,4,6,7): a=i*m+j; b=i*m+(j+1)%m; F+=[(a,b,b+m),(a,b+m,a+m)]
        F+=[((n-1)*m,(n-1)*m+j,(n-1)*m+j+1) for j in range(1,m-1)]+[(0,j+1,j) for j in range(1,m-1)]; Q=np.array(Q); F=np.array(F)
        s.push(Q,F,np.array(C),np.array(Uv)); return P
    def cap(s,mask,thick,waves=14,groove=.10,step=.42,flow=None,box=None):
        """the close hair: a skin lifted off the head where mask(P) is over a half, combed into broad waves"""
        K=mask; f0=s.f
        def g(p): return smax(f0(p)-thick(p),-K(p)*.8,.35)
        P,T,N=surface(g,(0,-13,146),(12,18,182),step); keep=(at(f0,P)[T]>-.12).any(1); T=T[keep]; u=np.unique(T); b=np.full(len(P),-1); b[u]=np.arange(len(u)); T=b[T]; P=P[u];N=N[u]
        # its edge tucks into the skin
        E=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]); k=np.sort(E,1); q,c=np.unique(k,axis=0,return_counts=True); rim=np.unique(q[c==1]); d=at(f0,P); e=np.zeros(len(P),bool); e[rim]=1
        for _ in range(14):   # a smooth edge
            Z=np.zeros_like(P); cn=np.zeros(len(P)); r_=q[c==1]; np.add.at(Z,r_[:,0],P[r_[:,1]]); np.add.at(Z,r_[:,1],P[r_[:,0]]); np.add.at(cn,r_[:,0],1); np.add.at(cn,r_[:,1],1); o=cn>0; P[o]=.5*P[o]+.5*Z[o]/cn[o][:,None]
        d=at(f0,P); P[e]-=N[e]*(d[e]+.12)[:,None]
        a,fl=flow(P) if flow else (np.arctan2(P[:,0],P[:,2]-164.),np.linalg.norm(P-[0,-7,172],axis=1)); wv=np.abs(((a*waves/math.pi)%1)*2-1); s.push(P+N*(groove*(wv-.5)*(~e))[:,None],T,.74+.26*wv,np.stack([np.zeros(len(P)),fl/6],1))
    def front(s,x,K,sex,up=.3):
        """where the hairline crosses the forehead, x to the side"""
        z=hairline(K,sex,np.float32([abs(x)]),np.float32([-7]),np.float32([170]))[0]+up; ys=np.linspace(-13,4,120); q=np.stack([np.full(120,x),ys,np.full(120,z)],1); return q[np.argmax(at(s.f,q)<0)]
    def done(s): return np.concatenate(s.P),np.concatenate(s.T),np.concatenate(s.C),np.concatenate(s.U)
def grown(K,sex,lift=0.):
    def m(P):
        X=np.abs(P[...,0]); Y,Z=P[...,1],P[...,2]; e=K['ear']; a=np.hypot((Y-e[1]+.3)/1.0,(Z-e[2])/1.7)-1.75; o=np.where(X>6.8,smin(Z-hairline(K,sex,X,Y,Z)-lift,a,.6),Z-hairline(K,sex,X,Y,Z)-lift); return np.where((np.abs(Z-e[2])<3.9)&(X>7.6)&(np.abs(Y-e[1])<5),np.minimum(o,(8.35-X)*1.2),o)      # none on the back of the ears
    return m
def swept_back(s,K):
    """a man's hair: close sides, a side parting, and big S-shaped locks thrown over the top to loose points"""
    s.cap(grown(K,'male'),lambda p:.24+.35*ss(171.5,175.5,p[...,2]),9,.03)
    for i,(y0,ln,h,w) in enumerate([(9.2,.72,-2.6,5.8),(6.0,.9,-1.0,6.4),(2.4,1.,0.,6.8),(-1.2,1.,.7,6.8)]):      # over the top, back ones first
        s.lock([(5.2,y0-.6,177.0+h*.6-.03*y0*y0),(2.0,y0-.1,180.2+h),(-3.2,y0+1.5,180.4+h),(-7.2*ln-.6,y0+3.6,177.2+h),(-9.4*ln-.8,y0+5.4,174.2+h*.8),(-11.*ln-.9,y0+7.,174.6+h*.8)],w,1.5,hug=False,flat=(-.35,-.05,1),root=.35,peak=.45,n=17)
    for x,a,z in((3.5,0,0),(-.5,.2,.3),(-4.2,.4,-.6)):       # falling at the back of the crown
        s.lock([(x*.6,7.5,177.6+z),(x,12.4,176.4+z),(x*1.15,16.0,171.8+z),(x*1.2-.3,16.6,167.6+z),(x*1.2-.8,18.0,165.6+z)],5.6,1.2,(.4,1.2),root=.3,peak=.42,n=14)
    q=s.front(5.0,K,'male',.3); r=s.front(2.2,K,'male',.3)
    s.lock([tuple(q+[0,.6,0]),(3.9,r[1]-.4,r[2]+3.4),(-.6,r[1]-.9,r[2]+5.6),(-5.0,-6.6,r[2]+4.6),(-8.6,-3.8,r[2]+1.4),(-10.8,-1.6,r[2]+1.8)],6.6,1.6,hug=False,flat=(-.15,-.75,.75),root=.3,peak=.45,n=19)
    s.lock([tuple(r+[-.6,.5,0]),(.2,r[1]-1.1,r[2]+1.9),(-3.6,r[1]-.5,r[2]+2.2),(-7.2,-5.4,r[2]-.2),(-9.2,-3.2,r[2]-1.4)],4.4,1.2,hug=False,flat=(-.2,-.85,.5),root=.3,peak=.42,n=15)
    s.lock([tuple(r+[-1.4,.3,.6]),(-.4,r[1]-1.3,r[2]+.5),(-1.6,r[1]-1.3,r[2]-1.2),(-.7,r[1]-1.0,r[2]-2.5)],2.0,.7,hug=False,flat=(-.1,-1,.1),root=.4,peak=.4,n=11)   # one loose curl
    for y,z,w in((-3.6,175.2,4.8),(.8,176.6,5.2),(5.0,176.4,5.2)):   # the short side of the parting
        s.lock([(4.2,y,z+1.6),(7.0,y+1.4,z+.3),(8.8,y+3.4,z-2.8),(9.2,y+5.6,z-5.0),(9.9,y+7.0,z-5.2)],w,1.0,(.3,1.1),root=.3,peak=.42,n=13)
def ponytail(s,K):
    """a woman's hair: broad locks from a middle parting to a high tail, two long curls at the face"""
    tie=np.array([0,12.6,173.4])
    def flow(P): q=P-np.array([0,-9,170.]); ax=unit(tie-np.array([0,-9,170.])); w=np.cross(ax,[1,0,0]); w=w*np.sign(w[2]); return np.arctan2(q[:,0],q@w),np.linalg.norm(P-tie,axis=1)
    s.cap(grown(K,'female'),lambda p:.30+.1*ss(171,176,p[...,2]),9,.03,flow=flow); e=tie
    for sg in(1,-1):
        for a,z,w in((112,162.4,5.2),(150,160.0,5.6)): p=s.skin(sg*a,z); q=s.skin(sg*(a*.55+80),(z+tie[2])/2); s.lock([p,q,tuple(tie+[sg*.6,-.2,-.6])],w,1.0,(.1,.8),root=.15,peak=.45,tip=.35)
        X=lambda x:sg*x+.7      # a parting a little off the middle; the locks run from it round to the tie, low ones first
        s.lock([(X(6.6),-5.4,170.6),(X(8.0),-1.2,169.8),(X(8.2),3.6,169.6),(X(6.0),9.4,171.0),tuple(e+[sg*1.0,-.3,-.5])],5.2,1.2,(.35,.8),root=.15,peak=.45,tip=.4,n=15)
        q=s.front(X(1.2),K,'female',.3); s.lock([tuple(q+[0,.4,.2]),(X(4.6),q[1]+.5,q[2]+1.7),(X(7.6),-2.2,174.2),(X(7.2),4.6,174.0),(X(3.6),10.4,173.8),tuple(e+[sg*.7,0,.2])],6.2,1.6,(.5,1.1),root=.3,peak=.42,tip=.4,n=17)
    for x,w,h in((-3.9,5.6,0),(4.6,5.6,0),(.4,6.4,.3)):      # three broad ones over the top
        q=s.front(x*.8,K,'female',.9); s.lock([tuple(q+[0,.9,.4]),(x,q[1]+2.4,q[2]+2.9+h),(x*1.0,-.4,178.6+h-.07*x*x),(x*.9,5.4,178.2+h-.06*x*x),(x*.5,10.4,175.9+.5*h),tuple(e+[x*.12,.1,.8])],w,1.5,hug=False,flat=(x*.09,-.1,1),root=.15,peak=.45,tip=.4,n=17)
    for a in range(0,360,45):   # the band
        c=math.radians(a); s.lock([tie+[math.cos(c)*1.15,-.2,math.sin(c)*1.15],tie+[math.cos(c)*1.75,.7,math.sin(c)*1.75],tie+[math.cos(c)*1.35,1.8,math.sin(c)*1.35]],1.7,.5,hug=False,flat=(math.cos(c),0,math.sin(c)),root=.95,tip=.95,n=5,tone=.5)
    for x,ln,b,w,z,k in((0,23,7.4,7.4,2.8,.6),(-3.4,18,5.8,6.6,1.4,-1.),(3.4,20,5.6,6.6,1.2,1.),(-1.6,22,3.2,5.6,-.4,-.4),(1.9,16,2.9,5.2,-.6,.6),(-2.2,11,8.6,5.2,3.4,-1.6),(1.6,13,9.2,5.4,3.8,1.6)):   # the tail
        s.lock([tie+[x*.2,1.2,z*.3],tie+[x*.8,b*.75,2.0+z],tie+[x*1.2,b+1.8,-ln*.28],tie+[x*1.0-k*.6,b-.9,-ln*.68],tie+[x*.8+k*1.8,b+2.2,-ln]],w,1.45,hug=False,flat=(x*.40,1,.35),root=.4,peak=.40,n=17)
    for sg,k in((1,1.),(-1,.80)):   # curls at the face
        q=s.front(sg*1.0,K,'female',.5); s.lock([tuple(q+[0,.5,.2]),(sg*4.2,q[1]-.2,q[2]+1.5),(sg*7.9,-7.2,q[2]-2.2),(sg*8.9,-6.4,q[2]-2.2-5.2*k),(sg*7.6,-7.4,q[2]-2.2-8.8*k),(sg*8.5,-8.3,q[2]-2.2-11.2*k)],4.0,.85,hug=False,flat=(sg*.75,-.75,.25),root=.25,peak=.38,n=19)
def full_beard(s,K):
    """a carved beard: rows of broad locks from the ears to the chin, and a moustache in two halves"""
    mz,mw=K['mouth']; e=K['ear']
    def m(P): 
        X=np.abs(P[...,0]); Y,Z=P[...,1],P[...,2]; top=np.interp(Y,[-9,-7,-4,-1,e[1]-2.3],[mz-1.0,mz+.2,mz+1.9,mz+3.6,mz+5.4]); return np.minimum.reduce([(top-Z)*.8,Z-152.4+np.clip(Y+3,0,9)*-.45,e[1]-2.0-Y,(np.hypot(X/(mw+.25),(Z-mz)/1.15)-1)*1.4])
    s.cap(m,lambda p:.45+0*p[...,0],14,.05,.36,lambda P:(np.arctan2(P[:,0],-(P[:,1]-3)),P[:,2]))
    for sg in(1,-1):
        for i,(a,z,ln,w) in enumerate([(66,162.6,3.6,1.9),(60,160.9,4.2,2.2),(53,159.4,4.8,2.3),(45,158.0,5.0,2.4),(36,157.0,5.2,2.4),(25,156.6,5.0,2.7),(12,156.6,5.4,2.7)]):
            p=s.skin(sg*a,z); q=s.skin(sg*(a-7),z-ln*.45); n=unit((q-[0,2,q[2]])[None])[0]; s.lock([p,q+n*.3,q+n*(.1 if a>30 else .3)+[-sg*(.8+.02*a),.35,-ln*(.50 if a<40 else .42)]],w,.85,(.35,.8),root=.6,peak=.4)
        s.lock([(sg*.05,-10.2,mz+1.55),(sg*1.7,-10.0,mz+1.25),(sg*3.2,-8.8,mz+.1),(sg*4.2,-7.6,mz-1.1)],1.7,.75,(.28,.5),root=.6,peak=.35,pull=True)
    s.lock([(0,-9.0,156.0),(0,-9.3,153.8),(0,-8.2,151.0)],3.0,1.0,(.4,.9),root=.6); s.lock([(0,-9.3,156.7),(0,-9.7,155.9),(0,-9.6,154.9)],1.3,.5,(.3,.5))
