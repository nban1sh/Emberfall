"""The hairstyles and beards by their number in the game (hud.gd: HAIR_STYLE_NAMES, BEARD_NAMES).
Rules followed: the outline first; big, then medium, then a few small locks; roots lift off the skull; no two neighbours alike;
tied hair follows the hairline and is thinnest at its band; long hair lies flatter on top, curls stand furthest out."""
from hair import *
C0=np.array([0,2.5,168.])
def top(s,x,y,up=0.):
    r=np.linspace(188,160,281); x0,y0=float(x),float(y)
    for _ in range(40):
        i=at(s.f,np.stack([np.full(281,x0),np.full(281,y0),r],1))<0
        if i.any() and r[np.argmax(i)]>172.: break
        x0*=.95; y0=2.5+(y0-2.5)*.95
    return np.array([x,y,r[np.argmax(i)]+up])
def dirn(a): a=math.radians(a); return np.array([math.sin(a),-math.cos(a),0])
def edge(s,K,sex,a):
    """the hairline seen at az degrees from the front"""
    if abs(a)<42: return s.front(a/42*5.2,K,sex,.3)
    z=np.interp(abs(a),[42,62,80,100,118,140,180],[173.2,171.6,169.6,164.6,161.2,160.2,159.4]); return s.skin(a,z)
def over(s,a,b,k):
    """points from a to b over the skull"""
    u,v=a-C0,b-C0; t=np.linspace(0,1,k); lu,lv=np.linalg.norm(u),np.linalg.norm(v); w=np.arccos(np.clip(u@v/lu/lv,-1,1))+1e-6; return [tuple(C0+(u*math.sin((1-q)*w)/lu+v*math.sin(q*w)/lv)/math.sin(w)*(lu*(1-q)+lv*q)) for q in t]
def hang(s,a,z1,w,root,th=1.3,lift=1.1,flare=.6,tuck=0.,wave=0.,sway=0.,n=19,tip=.03,peak=.45,low=None):
    """a lock that leaves the parting, goes over the skull and hangs free: a its side, z1 where it ends"""
    d=dirn(a); q=lambda z:s.skin(a,z); R=max(np.linalg.norm((q(z)-[0,2.5,z])[:2]) for z in(164,166,168,170)); r0=np.array(root,float); p1=q(174.5)+d*lift*.8+[0,0,lift*.6]; m=(r0+p1)/2; m=m+unit((m-C0)[None])[0]*.9; side=np.array([-d[1],d[0],0]); zs=np.linspace(166.5,z1,5)
    P=[r0,m,p1,q(170.5)+d*lift]; F=[(0,0,1),d*.5+[0,0,.9],d*.8+[0,0,.6],d]
    for i,z in enumerate(zs): t=i/4; P.append(np.array([0,2.5,z])+d*(R+lift*.9+flare*t-tuck*t**3+wave*math.sin(t*7+a))+side*(sway*t*t+wave*.8*math.cos(t*6+a))); F.append(d)
    return s.lock(P,w,th,hug=False,flat=F,root=.3,peak=peak,n=n,tip=tip)
def band(s,c,ax,r,h=1.2):
    ax=unit(np.array(ax,float)[None])[0]; u=unit(np.cross(ax,[1,0,.01])[None])[0]; v=np.cross(ax,u)
    for k in range(8): d=u*math.cos(k*math.pi/4)+v*math.sin(k*math.pi/4); s.lock([c+d*r-ax*h/2,c+d*(r+.25),c+d*r+ax*h/2],r*1.0,.4,hug=False,flat=d,root=.95,tip=.95,n=4,tone=.5)
def drawn(s,K,sex,tie,skip=()):
    """all the hair drawn from the hairline to one point"""
    ax=unit((tie-C0)[None])[0]; e1=unit(np.cross(ax,[1,0,0])[None])[0]; e2=np.cross(ax,e1); s.cap(grown(K,sex),lambda p:.30+.1*ss(171,176,p[...,2]),9,.03,flow=lambda P:(np.arctan2((P-C0)@e1,(P-C0)@e2),np.linalg.norm(P-tie,axis=1)))
    for a,w,o in((180,5.6,.6),(148,5.6,.75),(-148,5.6,.7),(116,5.4,.8),(-116,5.4,.85),(84,5.6,.95),(-84,5.6,.9),(56,5.6,1.2),(-56,5.6,1.15),(30,5.6,1.3),(-32,5.4,1.25),(0,6.2,1.4)):
        if a in skip: continue
        e=edge(s,K,sex,a); u=unit((e-C0)[None])[0]; s.lock(over(s,e+u*.1,np.array(tie)+[math.sin(math.radians(a))*.6,0,0],5),w,1.3,(.2,o),root=.35,peak=.45,tip=.35,n=14,pull=True)
def wisp(s,K,sex,sg,z1,w=2.6,x=3.4):
    q=s.front(sg*x,K,sex,.6); h=q[2]-z1; X=7.9 if sex=='female' else 8.2; s.lock([q+[0,.5,.2],q+[sg*2.6,-.4,-1.0],(sg*X,-6.2,q[2]-h*.40),(sg*(X-.5),-6.6,q[2]-h*.72),(sg*(X+.1),-7.2,z1)],w,.7,hug=False,flat=(sg*.75,-.75,.2),root=.3,peak=.4,n=14)
def plait(s,pts,w,k,th=1.0,out=(0,1,0)):
    """a braid: pieces from alternate sides, each lying over the last; a band and a loose end"""
    c=CubicSpline(np.linspace(0,1,len(pts)),np.array(pts,float)); N=unit(np.array(out,float)[None])[0]; dt=1/k
    for i in range(k):
        sg=1 if i%2 else -1; t=i*dt; g=1-.35*t; T=unit(c(min(t+.01,1))[None]-c(max(t-.01,0))[None])[0]; S=np.cross(T,N); f=lambda q,x,y:c(min(q,1.03))+S*sg*x*w*g+N*y*w*g
        for back in(0,1): m=-1 if back else 1; s.lock([f(t-.3*dt,.18,.10*m),f(t+.35*dt,.50,.30*m),f(t+1.1*dt,.34,.36*m),f(t+1.9*dt,-.16,.16*m)],w*.88*g,th*1.5*g,hug=False,flat=N*m+S*sg*.5,root=.55,peak=.45,tip=.4,n=7)
    e=c(1.); T=unit((c(1.)-c(.96))[None])[0]; band(s,e+T*.2,T,w*.22,1.0)
    for x,l in((-.3,3.2),(.35,3.8),(0,4.6)): S=np.cross(T,N); s.lock([e+T*.4+S*x*.6,e+T*(l*.45)+S*x*2.2+N*.3,e+T*l+S*x*1.0],w*.42,th*.7,hug=False,flat=N+S*x,root=.5,peak=.4,n=7)
def bun(s,c,r,seed=0):
    c=np.array(c,float); g=np.random.default_rng(seed+5)
    for i in range(8):
        a=i*math.pi*.77; tilt=.35+.9*((i*.37)%1); u=np.array([math.cos(a),math.sin(a),0]); v=np.array([-math.sin(a)*math.cos(tilt),math.cos(a)*math.cos(tilt),math.sin(tilt)]); D=[u*math.cos(t)+v*math.sin(t) for t in np.linspace(-.3,2.9,6)]; s.lock([c+d*r*(.74+.06*(i%3)) for d in D],r*1.3,r*.42,hug=False,flat=D,root=.35,peak=.5,tip=.25,n=12)
def tuft(s,p,d,ln,w,th=1.1,bend=(0,0,0),n=9,rise=.5):
    """a short lock that lifts off the scalp at p and leans along d"""
    p=np.array(p,float); N=unit(grad(s.f,p[None],.3))[0]; d=np.array(d,float); d=unit((d-N*(d@N))[None])[0]; b=np.array(bend,float); s.lock([p+N*.15,p+N*(.5+rise*.5)+d*ln*.33,p+N*(.6+rise)+d*ln*.68+b*.4,p+N*(.5+rise*1.1)+d*ln+b],w,th,hug=False,flat=[N,N,N-d*.25,N-d*.5],root=.4,peak=.38,n=n)
def scalp(s,K,sex,n,lo=0.):
    """evenly spread points of the hairy skin, from the nape up"""
    m=grown(K,sex); i=np.arange(n*3)+.5; ph=np.arccos(1-2*i/(n*3)); th=math.pi*(1+5**.5)*i; D=np.stack([np.cos(th)*np.sin(ph),np.sin(th)*np.sin(ph),np.cos(ph)],1); r=np.linspace(18,0,181); Q=[]
    for d in D: q=C0+d*r[:,None]; q=q[np.argmax(at(s.f,q)<0)]; Q.append(q) if m(q[None])[0]>lo else None
    return sorted(Q,key=lambda q:q[2])
# ---- the styles
def swept_loose(s,K,sex):
    s.cap(grown(K,sex),lambda p:.3+0*p[...,0],9,.03)
    for a,z,w in((180,150.5,6.6),(152,149.5,6.4),(-152,150.5,6.4),(126,151.5,6.0),(-126,150.5,6.0),(166,152.5,5.2),(-168,153.5,5.0),(106,153.5,4.6),(-106,152.5,4.6)): hang(s,a,z,w,top(s,math.sin(math.radians(a))*2,6.5,.5),lift=.9,flare=1.2,wave=.35,sway=(1 if a>0 else -1)*-.6)
    for x,w,h in((-6.0,5.0,-.2),(6.2,5.0,-.3),(-3.4,5.8,.1),(3.8,5.8,.2),(.2,6.4,.6)):       # thrown back from the forehead
        e=s.front(x*.85,K,sex,.3); s.lock([e+[0,.4,0],e+[x*.12,.5,2.3+h*.5],top(s,x*1.05,-.5,1.3+h),top(s,x*1.1,5.5,1.2+h*.8),np.array([x*1.25,11.4+h*.3,172.6]),np.array([x*1.35,12.9,167.0-abs(x)*.3]),np.array([x*1.3,14.2,161.8-abs(x)*.5])],w,1.5,hug=False,flat=[(x*.1,-.8,.6),(x*.12,-.4,1),(x*.12,0,1),(x*.14,.4,1),(x*.14,1,.5),(x*.14,1,0),(x*.14,1,-.1)],root=.35,peak=.45,n=20)
def layer(s,cr,a,z,w,lift=(.4,1.1),bend=0.,wave=0.,turns=2.,roll=0.,start=0.,th=1.05,n=13,ph=0.,peak=.5,tip=.03,fall=False):
    """a lock from the crown to the side a at height z, close to the head: bend = one sweep sideways, wave = S-shapes, roll = radius of the end that tucks under"""
    z0=max(z,166.) if fall else z; e=s.skin(a,z0); c=np.array(over(s,np.array(cr),e,24)); d=np.linalg.norm(np.diff(c,axis=0),axis=1).sum(); u=np.linspace(0,1,24); T=unit(np.gradient(c,axis=0)); N=unit(c-C0); S=np.cross(N,T); c=c+S*(bend*np.sin(u*math.pi)+wave*np.sin(u*turns*2*math.pi+ph)*np.minimum(u*3,1))[:,None]
    c=c[u>=start]; u=np.linspace(0,1,len(c)); c=s.out(c,lift[0]+(lift[1]-lift[0])*u,True); N=grad(s.f,c,.3)
    if fall and z<z0:      # past the widest part it hangs free
        k=int(max(3,(z0-z)/.8)); D=dirn(a); v=np.linspace(0,1,k+1)[1:]; L=(z0-z)*v; Sd=np.array([-D[1],D[0],0]); q=c[-1]+np.array([0,0,-1.])*L[:,None]+D*(.35*np.sin(v*2.5))[:,None]+Sd*(wave*(np.sin(L/5.2*2*math.pi+turns*2*math.pi+ph)-math.sin(turns*2*math.pi+ph)))[:,None]; c=np.concatenate([c,q]); N=np.concatenate([N,np.repeat(D[None],k,0)])
    if roll:
        t=unit((c[-1]-c[-3])[None])[0]; m=N[-1]; m=unit((m-t*(m@t))[None])[0]; th_=np.radians([35,70,105,140]); p=c[-1]; c=np.concatenate([c,[p+roll*t*math.sin(x)-roll*m*(1-math.cos(x)) for x in th_]]); N=np.concatenate([N,[m*math.cos(x)+t*math.sin(x) for x in th_]])
    x=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]); y=np.linspace(0,x[-1],n); P=np.stack([np.interp(y,x,c[:,i]) for i in range(3)],1); M=np.stack([np.interp(y,x,N[:,i]) for i in range(3)],1); return s.lock(P,w,th,hug=False,flat=M,root=.4,peak=peak,n=n,tip=tip)
def tousled(s,K,sex):
    s.cap(grown(K,sex),lambda p:.35+.35*ss(170,176,p[...,2]),11,.05); g=s.r; F=sex=='female'; J=lambda x:g.uniform(-x,x)
    ends=lambda a:float(np.interp(abs(a),[0,40,62,82,100,120,145,180],[169.0,169.4,168.6,167.0,166.2,163.4,161.6,161.]))      # how far down the first layer reaches
    for up,st,n,w,l in((0.,.0,17,3.9,(.35,.8)),(2.6,.12,15,3.5,(.7,1.15)),(5.0,.10,12,3.2,(1.0,1.5))):      # three layers, each shorter than the last; every piece bends its own way
        for i in range(n): a=-180+360*(i+.5*(up>1)*(up<4)+.25*(up>4))/n+J(6); z=ends(a)+up+J(.9); z=min(z,175.6); layer(s,top(s,1.+J(1.2),6.5+J(1.4),.3),a,z,w*g.uniform(.82,1.15),l,bend=g.choice([-1,1])*g.uniform(.7,2.5),start=st+g.uniform(0,.2),n=11,peak=.52)
def fringe(s,K,sex):
    F=sex=='female'; s.cap(grown(K,sex),lambda p:.4+.3*ss(170,176,p[...,2]),10,.04); cr=top(s,.6,6.5,.6)
    if F:
        for a,z,w in((180,157.5,6.),(150,157,6.),(-150,157.5,6.),(122,157.5,5.6),(-122,157,5.6),(96,159,4.6),(-96,159,4.6)): hang(s,a,z,w,cr,lift=.8,flare=.2,tuck=1.2)
    else:
        for a in(180,152,-152,126,-126,102,-102): e=s.skin(a,163.5 if abs(a)>110 else 167.2); s.lock(over(s,cr,e,5),5.4,1.1,(.5,.9),root=.2,peak=.5,n=13)
    for a,z in((78,169.0),(-78,168.8),(60,169.2),(-60,169.2)): e=s.skin(a,z-(2. if F else 0)); s.lock(over(s,cr,e+dirn(a)*.6,6),4.8,1.2,(.5,1.2),root=.2,peak=.52,n=14)
    y=s.front(0,K,sex)[1]
    for i,(x,w,z) in enumerate(((-5.6,3.6,168.0),(5.7,3.6,168.2),(-3.4,3.8,168.9),(3.7,3.8,168.7),(-1.1,3.6,168.4),(1.5,3.9,169.3),(.2,2.4,168.6))): e=s.front(x*.9,K,sex,1.4); b=s.skin(math.degrees(math.atan2(x*1.1,9.)),z); d=unit((b-[0,2.5,b[2]])[None])[0]; s.lock([cr+[x*.2,0,0],top(s,x*.6,.8,1.2),e+[0,-.4,1.3],e*.4+b*.6+d*1.2+[0,0,.4],b+d*.75],w*1.15,1.1,hug=False,flat=[(0,0,1),(x*.1,-.1,1),(x*.1,-.9,.8),d,d],root=.3,peak=.6,n=16)
def side_swept(s,K,sex):
    F=sex=='female'; s.cap(grown(K,sex),lambda p:.32+.3*ss(170,176,p[...,2]),10,.04); px=4.2
    part=lambda y:top(s,px-.05*(y+3),y,.35)
    if F:
        for a,z,w in((180,154.5,6.),(152,155.,5.8),(-152,153.5,6.2),(124,156,5.4),(-124,152.5,6.2),(100,157.,4.4),(-100,151.5,5.8)): hang(s,a,z,w,part(5.),lift=.9,flare=.5,tuck=.6,wave=.25)
    else:
        for a in(180,150,-150,122,-122): s.lock(over(s,part(6.),s.skin(a,162.5),5),5.4,1.0,(.4,.7),root=.25,peak=.5,n=12)
        for a in(98,74): s.lock(over(s,part(2.),s.skin(a,168.),5),4.6,1.0,(.4,.8),root=.3,peak=.5,n=11)
    e=s.front(px,K,sex,.3); zl=158. if F else 167.6     # the long side: from the parting over the top, down past the temple
    for y,h,l in((6.5,-.2,1.2),(3.0,.1,.6),(-.6,.4,0.)): b=s.skin(-96+y*-4,zl+l+(4 if F else 1.4)); s.lock([part(y),top(s,.4,y-.2,1.2+h),top(s,-4.2,y+.3,1.1+h),np.array([-9.3,y+1.2,171.6]),b+dirn(-96-y*4)*1.6,b+dirn(-96-y*4)*(1.7 if F else 1.1)+[0,.8,-4. if F else -2.8-l*.6]],6.0,1.5,hug=False,flat=[(.2,0,1),(0,0,1),(-.5,0,1),(-1,0,.5),(-1,0,.1),(-1,0,0)],root=.35,peak=.5,n=18)
    r=s.front(-1,K,sex,.3)
    s.lock([e+[.2,.3,.1],np.array([2.0,r[1]+.9,r[2]+2.3]),np.array([-2.6,r[1]+.7,r[2]+1.3]),np.array([-7.0,r[1]+2.2,r[2]-.7]),np.array([-9.0,-3.0,zl+2.2]),np.array([-9.0,-1.2 if not F else -3.6,zl-1.2])],6.2,1.6,hug=False,flat=[(.1,-.8,.6),(0,-.9,.5),(-.2,-.95,.35),(-.8,-.8,.3),(-1,-.4,.1),(-1,-.3,0)],root=.3,peak=.48,n=19)
    s.lock([e+[-.3,.2,0],np.array([.8,r[1]-.5,r[2]+.8]),np.array([-3.4,r[1]-.6,r[2]-.1]),np.array([-6.9,-5.6 if not F else -7.0,r[2]-3.4])],3.4,.9,hug=False,flat=[(0,-1,.4),(0,-1,.4),(-.3,-1,.2),(-.7,-.8,0)],root=.3,peak=.42,n=13)
def topknot(s,K,sex):
    t=top(s,0,5.5,.9); drawn(s,K,sex,t); ax=np.array([0,.28,1.]); band(s,t+ax*.4,ax,1.5,1.1); bun(s,t+ax*2.2,2.9 if sex=='male' else 3.3)
    s.lock([t+ax*4.6,t+[1.6,.8,6.2],t+[3.0,1.4,6.0]],1.7,.6,hug=False,flat=(0,-.4,1),n=8); s.lock([t+ax*4.0,t+[-1.4,2.2,5.6],t+[-2.4,3.6,4.8]],1.7,.6,hug=False,flat=(0,.4,1),n=8)
    if sex=='female': wisp(s,K,sex,1,158.); wisp(s,K,sex,-1,160.)
def bob(s,K,sex):
    F=sex=='female'; z0=154.6 if F else 156.2; s.cap(grown(K,sex),lambda p:.35+0*p[...,0],10,.04); X=.8
    for a,z,w,y in((180,.8,6.6,7.5),(156,.4,6.2,7),(-156,.6,6.2,7),(130,.2,6.2,5.5),(-130,.4,6.2,5.5),(106,.0,6.,3.5),(-106,.2,6.,3.5),(143,1.2,4.6,6),(-141,1.5,4.4,6),(168,1.7,4.4,7)): hang(s,a,z0+z,w,top(s,X+math.copysign(.5,a),y,.7),lift=1.1,flare=1.0 if F else .5,tuck=2.0 if F else .7,wave=0. if F else .3,tip=.45 if F else .03,peak=.6 if F else .45)
    for a,z,w,y in((84,-.7,5.6,1.),(-84,-.5,5.6,1.),(64,-1.4,4.8,-2.6),(-64,-1.1,4.8,-2.6)): hang(s,a,z0+z,w,top(s,X+math.copysign(.6,a),y,.7),lift=1.3,flare=.8,tuck=1.6 if F else .6,tip=.4 if F else .03,peak=.6 if F else .45)
def tail_low(s,K,sex):
    t=np.array([0,14.0,166.2]); drawn(s,K,sex,t); ax=np.array([0,.75,-.65]); band(s,t+ax*.5,ax,1.15,1.1)
    for x,ln,b,w in((0,12,2.6,4.4),(-1.8,10,1.6,3.8),(1.9,10.6,1.7,3.8),(.9,8,3.6,3.2),(-.9,13.4,1.2,3.4)): s.lock([t+ax*.6+[x*.2,0,0],t+[x*.9,1.6+b*.7,-2.2],t+[x*1.2,b+.6,-ln*.5],t+[x*.9,b-.4,-ln*.8],t+[x*.5,b+.6,-ln]],w,1.2,hug=False,flat=(x*.35,1,.2),root=.4,peak=.4,n=14)
def braid(s,K,sex):
    F=sex=='female'; t=np.array([0,13.2 if F else 14.4,167.5 if F else 167.0]); drawn(s,K,sex,t); ln=25 if F else 17; y=t[1]; plait(s,[t+[0,-.6,.6],[0,y+1.6,t[2]-3],[0.2,y+1.2,t[2]-ln*.45],[-.2,y+1.8,t[2]-ln*.75],[0,y+2.2,t[2]-ln]],4.6 if F else 3.8,11 if F else 9,1.2)
    if F: wisp(s,K,sex,1,157.); wisp(s,K,sex,-1,159.5,2.2)
def long(s,K,sex):
    F=sex=='female'; z0=145.5 if F else 149.; s.cap(grown(K,sex),lambda p:.3+0*p[...,0],10,.04); X=-.5
    for a,z,w,y in((180,-1.5,7.2,7.5),(157,-.6,6.8,7),(-157,-1.,6.8,7),(133,.4,6.4,5.5),(-133,.2,6.4,5.5),(111,1.6,6.,3.5),(-111,1.2,6.,3.5),(145,3.,4.8,6),(-147,4.2,4.8,6),(170,3.6,4.8,7),(-172,1.6,4.,7)): hang(s,a,z0+z,w,top(s,X+math.copysign(.5,a),y,.6),lift=.9,flare=1.6,wave=.35 if F else .25,sway=math.copysign(1.,-a))
    for a,z,w,y in((88,3.4,5.6,1.),(-88,3.,5.6,1.),(66,5.,4.6,-2.8),(-66,6.6,4.6,-2.8)): hang(s,a,z0+z,w,top(s,X+math.copysign(.6,a),y,.6),lift=1.1,flare=.6,wave=.35)
def shorn(K,sex): m=grown(K,sex); return m
def crest(s,K,sex):
    s.cap(grown(K,sex),lambda p:.10+.05*ss(172,177,p[...,2]),14,.02); g=s.r; n=13; y0=-5.8 if sex=='male' else -6.6
    for i in range(n-1,-1,-1):      # a crest of broad blades from the forehead to the nape, each lying back over the next
        t=i/(n-1); y=y0+t*13.4; p=top(s,0,y) if y<8.4 else s.skin(180,175.6-(y-8.4)*4.6); N=unit((p-[0,3.2,167])[None])[0]; B=np.array([0,N[2],-N[1]]); h=(4.6+2.6*math.sin(min(t*1.5,1)*math.pi/2))*(1-.45*ss(.6,1.,t))*g.uniform(.93,1.07); x=g.uniform(-.35,.35)
        for sg in(1,-1): s.lock([p+[sg*1.0,0,-.4],p+N*h*.36+B*h*.10+[sg*1.35,0,0],p+N*h*.72+B*h*.34+[sg*.85+x,0,0],p+N*h*.96+B*h*.78+[sg*.10+x,0,0]],6.0,1.3,hug=False,flat=(sg,0,.1),root=.7,peak=.35,n=9)
def undercut(s,K,sex):
    F=sex=='female'; s.cap(grown(K,sex),lambda p:.12+.55*ss(174.0,176.5,p[...,2]),14,.02); r=s.front(0,K,sex,.4); ln=1.35 if F else 1.
    for y,w,h,k in((8.0,5.4,-.7,.6),(5.0,6.2,-.2,1.25),(1.6,6.4,.2,.85),(-1.8,6.2,.5,1.15)):      # the long top, thrown to one side
        b=np.array([-8.4,y+2.2,172.4]); s.lock([top(s,4.6,y-.8,.1),top(s,2.6,y-.3,1.5+h),top(s,-1.8,y+.4,1.9+h),top(s,-5.2,y+1.2,1.7+h*.6),b+[0,0,h*.4],b+[-.4 if not F else .2,1.4*k,(-3.2*ln+h*.3-(3. if F else 0))*k]],w,1.5,hug=False,flat=[(.4,0,1),(.2,0,1),(-.1,0,1),(-.5,0,1),(-1,0,.4),(-1,0,.1)],root=.4,peak=.45,n=18)
    s.lock([s.front(4.6,K,sex,.6)+[0,.6,.2],np.array([2.6,r[1]+1.1,r[2]+3.2]),np.array([-1.8,r[1]+.8,r[2]+3.0]),np.array([-6.0,r[1]+1.0,r[2]+2.6]),np.array([-8.9,-3.8,r[2]-.6]),np.array([-9.2,-3.0,r[2]-4.2*ln])],6.,1.6,hug=False,flat=[(.2,-.8,.6),(0,-.95,.5),(-.1,-.95,.5),(-.5,-.7,.6),(-1,-.4,.2),(-1,-.3,0)],root=.4,peak=.45,n=18)
    s.lock([s.front(3.4,K,sex,.5)+[0,.3,0],np.array([.8,r[1]-.4,r[2]+1.5]),np.array([-3.0,r[1]-.2,r[2]+1.0]),np.array([-6.4,r[1]+.8,r[2]-1.4])],3.2,.9,hug=False,flat=[(0,-1,.4),(0,-1,.4),(-.3,-1,.3),(-.7,-.9,0)],root=.4,peak=.4,n=12)
def curls(s,K,sex):
    """loose curls: wavy locks from the crown in three layers, each ending in a round tip that tucks under"""
    F=sex=='female'; s.cap(grown(K,sex),lambda p:.5+.6*ss(168,176,p[...,2]),10,.05); g=s.r; J=lambda x:g.uniform(-x,x)
    ends=lambda a:float(np.interp(abs(a),[0,40,62,82,100,120,145,180],[170.6,170.6,169.6,160. if F else 168.2,157.6 if F else 166.6,157. if F else 164.4,156.6 if F else 163.,156.4 if F else 162.4]))
    for up,st,n,w,l in((0.,0.,15,4.0,(.5,1.2)),(3.2,.1,13,3.7,(1.0,1.8)),(6.2,.1,10,3.5,(1.4,2.3))):
        for i in range(n): a=-180+360*(i+.5*(3<up<4)+.25*(up>4))/n+J(5); z=ends(a)+up*(1.35 if F and abs(a)>75 else 1.)+J(.8); z=min(z,175.); layer(s,top(s,.8+J(1.),6.5+J(1.2),.3),a,z,w*g.uniform(.88,1.12),l,wave=g.uniform(.95,1.3)*(.9 if F else 1),turns=g.uniform(1.45,1.85),ph=(0 if i%2 else math.pi)+J(.5),roll=g.uniform(.95,1.3),start=st+g.uniform(0,.12),n=19,peak=.62,tip=.35,th=1.25,fall=F)
HAIR={'male':{1:lambda s,K:swept_back(s,K)},'female':{1:lambda s,K:swept_loose(s,K,'female')}}
for sex_ in HAIR:
    for i_,f_ in((2,tousled),(3,fringe),(4,side_swept),(5,topknot),(6,bob),(7,tail_low),(8,braid),(9,long),(10,crest),(11,undercut),(12,curls)): HAIR[sex_][i_]=lambda s,K,f=f_,x=sex_:f(s,K,x)
HAIR['female'][7]=lambda s,K:ponytail(s,K)

# ---- beards: 1 full (hair.py), 2 goatee, 4 moustache, 5 short, 6 long, 7 braided, 8 chops
def face_cap(s,K,thick,keep=None,low=152.4):
    mz,mw=K['mouth']; e=K['ear']
    def m(P):
        X=np.abs(P[...,0]); Y,Z=P[...,1],P[...,2]; t=np.interp(Y,[-9,-7,-4,-1,e[1]-2.3],[mz-1.0,mz+.2,mz+1.9,mz+3.6,mz+5.4]); L=[(t-Z)*.8,Z-low+np.clip(Y+3,0,9)*-.45,e[1]-2.0-Y,(np.hypot(X/(mw+.25),(Z-mz)/1.15)-1)*1.4]; return np.minimum.reduce(L+([keep(X,Y,Z)] if keep else []))
    s.cap(m,lambda p:thick+0*p[...,0],14,.04,.36,lambda P:(np.arctan2(P[:,0],-(P[:,1]-3)),P[:,2]))
def moustache(s,K,w=1.7,ln=4.2,drop=-1.1,up=0.,th=.75):
    mz,mw=K['mouth']
    for sg in(1,-1): s.lock([(sg*.05,-10.2,mz+1.55),(sg*ln*.4,-10.0,mz+1.25),(sg*ln*.76,-8.8,mz+.1+up*.3),(sg*ln,-7.6,mz+drop+up)],w,th,(.28,.55),root=.6,peak=.35,pull=True)
def rows(s,L,off=.8):
    for sg in(1,-1):
        for a,z,ln,w in L: p=s.skin(sg*a,z); q=s.skin(sg*(a-7),z-ln*.45); n=unit((q-[0,2,q[2]])[None])[0]; s.lock([p,q+n*.3,q+n*(.1 if a>30 else .3)+[-sg*(.8+.02*a),.35,-ln*(.50 if a<40 else .42)]],w,.85,(.35,off),root=.6,peak=.4)
def goatee(s,K):
    mz,mw=K['mouth']; face_cap(s,K,.40,lambda X,Y,Z:mw+1.05-X-.25*np.clip(Z-mz,0,3)); moustache(s,K,1.7,3.9,-2.0)
    for sg in(1,-1): s.lock([(sg*3.3,-8.2,mz-.6),(sg*3.2,-8.4,mz-2.6),(sg*2.0,-8.9,mz-5.0),(sg*.8,-8.6,mz-7.4)],2.0,.8,(.35,.8),root=.6,peak=.4)
    s.lock([(0,-9.0,156.0),(0,-9.6,153.4),(0,-8.8,149.2)],3.0,1.0,(.4,1.1),root=.6); s.lock([(0,-9.3,156.7),(0,-9.7,155.9),(0,-9.6,154.9)],1.3,.5,(.3,.5))
def moustache_only(s,K):
    mz,mw=K['mouth']; s.cap(lambda P:np.minimum((1-np.hypot(P[...,0]/3.0,(P[...,2]-mz-1.35)/.55))*.6,-5.5-P[...,1]),lambda p:.2+0*p[...,0],8,.02,.3)
    for sg in(1,-1): s.lock([(sg*.05,-10.3,mz+1.7),(sg*1.8,-10.2,mz+1.2),(sg*3.5,-9.0,mz-.4),(sg*4.9,-7.7,mz-.9),(sg*5.7,-7.4,mz+.6)],2.2,.95,(.3,.9),root=.6,peak=.32,pull=True,n=13)
def short_beard(s,K):
    face_cap(s,K,.38); moustache(s,K,1.4,3.9,-1.0,th=.55); rows(s,[(64,162.0,3.4,2.2),(55,160.0,3.8,2.4),(45,158.0,3.8,2.5),(33,156.6,3.8,2.7),(16,156.2,3.8,2.9)],.45); s.lock([(0,-9.0,156.0),(0,-9.2,154.2),(0,-8.4,152.6)],2.8,.8,(.35,.6),root=.6)
def long_beard(s,K):
    face_cap(s,K,.45); moustache(s,K,1.9,4.6,-2.6); rows(s,[(66,162.6,3.6,1.9),(60,160.9,4.2,2.2),(53,159.4,5.2,2.4)])
    for sg in(1,-1):
        for x,z,b,w in((5.2,157.4,148.6,2.9),(3.7,156.6,145.6,3.1),(2.0,156.6,143.6,3.1)): p=s.skin(sg*math.degrees(math.atan2(x,8.)),z); s.lock([p,p*[1,1,0]+[-sg*.2,-1.1,z-3.6],[sg*x*.72,-9.6,(z+b)/2],[sg*x*.45+sg*.3,-9.8,b+2.4],[sg*x*.40,-8.9,b]],w,1.15,hug=False,flat=[(sg*.5,-1,.1)]*5,root=.5,peak=.42,n=13)
    s.lock([(0,-9.0,156.6),(0,-10.4,152.6),(.3,-10.6,147.4),(-.2,-9.6,142.4)],3.3,1.3,hug=False,flat=(0,-1,.05),root=.5,peak=.42,n=13); s.lock([(0,-9.3,156.7),(0,-9.7,155.9),(0,-9.6,154.9)],1.3,.5,(.3,.5))
def braided_beard(s,K):
    face_cap(s,K,.45); moustache(s,K,1.8,4.4,-2.2); rows(s,[(66,162.6,3.6,1.9),(60,160.9,4.2,2.2),(53,159.4,4.6,2.3),(45,158.0,4.6,2.4),(33,157.0,4.4,2.6)])
    for sg in(1,-1): s.lock([(sg*2.4,-8.7,156.8),(sg*2.2,-9.4,154.6),(sg*1.7,-9.7,152.6)],3.0,1.1,(.4,1.2),root=.6,tip=.4); plait(s,[(sg*1.7,-9.5,153.6),(sg*1.75,-10.2,151.0),(sg*1.6,-10.0,147.6),(sg*1.5,-9.4,144.6)],2.3,6,.55,(0,-1,.1))
    s.lock([(0,-9.0,156.4),(0,-9.4,154.4),(0,-8.6,151.6)],2.4,.9,(.4,.9),root=.6); s.lock([(0,-9.3,156.7),(0,-9.7,155.9),(0,-9.6,154.9)],1.3,.5,(.3,.5))
def chops(s,K):
    mz=K['mouth'][0]; face_cap(s,K,.5,lambda X,Y,Z:np.minimum(X-4.4,Z-153.6)); rows(s,[(74,163.2,3.8,2.2),(67,161.4,4.4,2.6),(60,159.6,4.8,2.8),(53,158.2,4.6,2.8),(46,157.4,4.0,2.6)],1.0)
BEARD={1:full_beard,2:goatee,4:moustache_only,5:short_beard,6:long_beard,7:braided_beard,8:chops}
