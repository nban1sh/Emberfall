"""Hair and beards as tapered locks laid over the head. Centimetres."""
from people_sculpt import *
C0=np.array([0,2.,168.])
class Hair:
    def __init__(s,bm,seed=1):
        s.t=BVHTree.FromBMesh(bm); s.v=[];s.f=[];s.c=[];s.uv=[]; s.r=np.random.default_rng(seed); s.n=0
    def near(s,p):
        q,n,_,d=s.t.find_nearest(Vector(p/100)); q=np.array(q)*100; n=np.array(n); return q,n,(p-q)@n
    def root(s,az,el):
        """a point on the scalp: az degrees from the front to the wearer's left, el degrees above level"""
        a,e=math.radians(az),math.radians(el); d=np.array([math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)]); h=s.t.ray_cast(Vector((C0+d*30)/100),Vector(-d)); return np.array(h[0])*100
    def grow(s,p,dirf,length,n=7,lift=(.15,.6),wild=.06):
        """walks over the scalp: dirf(point, t) is where the hair wants to go; lift is its height over the skin from root to tip"""
        P=[];N=[];st=length/(n-1); q,m,_=s.near(p); jit=s.r.normal(size=3)*wild; d=None
        for i in range(n):
            t=i/(n-1); k,m,dd=s.near(p); want=lift[0]+(lift[1]-lift[0])*t
            if dd<want: p=k+m*want
            elif callable(dirf) and dd<want+1.2 and getattr(dirf,'hug',True): p=p+(k+m*want-p)*.6
            P.append(p.copy()); N.append(m); e=np.array(dirf(p,t),float)+jit
            if dd<want+.6: e=e-m*min(e@m,0)
            e/=np.linalg.norm(e)+1e-9; d=e if d is None else (d*.45+e*.55); p=p+d/np.linalg.norm(d)*st
        return np.array(P),np.array(N)
    def lock(s,P,N,w,th,tip=.12,root=.55,shade=(.62,1.),bias=0.):
        """one lock: a curved ribbon with a ridge, wide in the middle and pointed at the tip"""
        n=len(P); T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1)[:,None]+1e-9; S=np.cross(N,T); S/=np.linalg.norm(S,axis=1)[:,None]+1e-9; U=np.cross(T,S)
        tone=s.r.uniform(.78,1.12); prof=[(-1,-.35),(-.55,.55),(.0+bias,1.),(.55,.55),(1,-.35)]; b=len(s.v); u0=s.r.uniform(0,9)
        for i in range(n):
            t=i/(n-1); k=(root+(1-root)*min(t/.35,1)**.8)*(1 if t<.55 else max(1-((t-.55)/.45)**1.7,tip))
            for x,y in prof: s.v.append(P[i]+S[i]*x*w*k*.5+U[i]*y*th*k); s.c.append(tone*(shade[0]+(shade[1]-shade[0])*min(t*1.8,1)**.8)*(1 if y>0 else .55)); s.uv.append((u0+x*.5*w,t*np.linalg.norm(P[-1]-P[0])/6))
        m=len(prof)
        for i in range(n-1):
            for j in range(m-1): a=b+i*m+j; s.f.append((a,a+1,a+m+1,a+m))
        s.f.append(tuple(b+(n-1)*m+j for j in range(m))); s.n+=1
    def slim(s,o,goal):
        """fewer triangles in the lying hair only; the locks stay as built"""
        k=getattr(s,'shell',0)
        if not k: return o
        g=o.vertex_groups.new(name='shell'); g.add(range(k),1.,'REPLACE'); n=sum(1 for p in o.data.polygons if p.vertices[0]<k); m=o.modifiers.new('d','DECIMATE'); tot=len(o.data.polygons)
        bpy.ops.object.select_all(action='DESELECT'); bpy.context.view_layer.objects.active=o; o.select_set(True); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT'); bpy.ops.object.mode_set(mode='OBJECT')
        o.modifiers.clear(); o.data.vertices.foreach_set('select',np.arange(len(o.data.vertices))<k); o.data.polygons.foreach_set('select',np.array([p.vertices[0]<k for p in o.data.polygons]))
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.decimate(ratio=min(1,goal/max(n,1))); bpy.ops.object.mode_set(mode='OBJECT'); o.vertex_groups.clear(); return o
    def mesh(s,name,arm=None):
        me=bpy.data.meshes.new(name); me.from_pydata([tuple(v/100) for v in np.array(s.v)],[],s.f); me.update()
        ul=me.uv_layers.new(name='UVMap'); ca=me.color_attributes.new('Color','FLOAT_COLOR','POINT'); L_=np.array([l.vertex_index for l in me.loops]); ul.data.foreach_set('uv',np.array(s.uv,np.float32)[L_].ravel()); c=np.array(s.c,np.float32); ca.data.foreach_set('color',np.stack([c,c,c,np.ones_like(c)],1).ravel())
        o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); me.shade_smooth(); return o
V3=lambda *a:np.array(a,float)
def to(target,down=0.):
    t=np.array(target,float); return lambda p,k:(t-p)/max(np.linalg.norm(t-p),1e-6)+V3(0,0,-down*k)
def shell(H,bm,mask,across,flow,thick,groove=.13,waves=26,seed=2):
    """hair lying close: the skin inside mask, lifted off and combed into strands. across: strand number at each point (radians); flow: distance along the strand"""
    P=co(bm); N=nrm(bm); F=np.array([[v.index for v in f.verts] for f in bm.faces]); E=edges(bm); m=mask.copy(); nb=np.bincount(E.ravel(),minlength=len(P))
    for _ in range(4): S=np.zeros(len(P)); np.add.at(S,E[:,0],m[E[:,1]]); np.add.at(S,E[:,1],m[E[:,0]]); m=(m+S/nb)/2
    for _ in range(10): S=np.zeros_like(N); np.add.at(S,E[:,0],N[E[:,1]]); np.add.at(S,E[:,1],N[E[:,0]]); N=N+S/nb[:,None]; N/=np.linalg.norm(N,axis=1)[:,None]
    r=np.random.default_rng(seed); ph=across*waves+.35*np.sin(flow*.35+across*2); g=.6*np.sin(ph)+.4*np.sin(ph*.43+1.7); t=np.asarray(thick)*m**.6; Q=P+N*(t*(1+groove*2.2*g)-.07)[:,None]
    keep=(m[F]>.10).any(1); fe={}
    for f in F[keep]:
        for a,b_ in((f[0],f[1]),(f[1],f[2]),(f[2],f[0])): k=(min(a,b_),max(a,b_)); fe[k]=fe.get(k,0)+1
    rim=np.array([k for k,c in fe.items() if c==1])
    for _ in range(8):   # a clean edge instead of the teeth of the triangles
        S=np.zeros_like(Q); c=np.zeros(len(Q)); np.add.at(S,rim[:,0],Q[rim[:,1]]); np.add.at(S,rim[:,1],Q[rim[:,0]]); np.add.at(c,rim[:,0],1); np.add.at(c,rim[:,1],1); on=c>0; Q[on]=(Q[on]+S[on]/c[on][:,None])/2
    ix=np.unique(F[keep]); back=np.full(len(P),-1); back[ix]=np.arange(len(ix)); b=len(H.v)
    H.v+=list(Q[ix]); H.f+=[tuple(b+back[k] for k in f) for f in F[keep]]; H.c+=list(np.clip(.80+.20*g[ix]*m[ix],.5,1.1)*(.72+.28*np.clip(m[ix],0,1))); H.uv+=list(np.stack([ph[ix]*.32,flow[ix]/6],1)); H.shell=len(H.v)
def scalp(bm,sex,low=-20.2,ears=True):
    """where hair grows, 0..1, on the vertices of the head"""
    K=L[sex]; P=co(bm); X=np.abs(P[:,0]); Y=P[:,1]; Z=P[:,2]; tp=K['top']; az=np.degrees(np.arctan2(X,-(Y-2.)))
    hz=np.interp(az,[0,18,36,50,62,74,84,92,122,132,145,180],[tp-4.7,tp-4.5,tp-4.1,tp-5.5,tp-8.0,tp-10.2,tp-12.2,tp-12.0,tp-11.6,tp-16.,tp-19.,tp+low]); ey,ez=K['ear'][:2]
    return ss(-.3,.9,Z-hz)*(1-(X>6.9)*np.exp(-((Y-ey)/2.4)**4-((Z-ez)/3.7)**4))
# ---- hairstyles: each fills H, on the head bm of the given sex ----
def fields(bm,sex):
    P=co(bm); K=L[sex]; return P,P[:,0],P[:,1],P[:,2],K,K['top']
def cap(H,bm,sex,tie=None,thick=.5,waves=15,groove=.16,mask=None):
    """hair combed close, straight back or towards a tie"""
    P,x,y,z,K,tp=fields(bm,sex); m=scalp(bm,sex) if mask is None else mask
    if tie is None: ac=np.arctan2(x,z-tp+14.5); fl=np.linalg.norm(P-V3(0,-6,tp-7.5),axis=1)
    else:
        o=V3(0,-9,tp-6); ax=unit3(tie-o); w=np.cross(ax,V3(1,0,0)); w*=np.sign(w[2]) or 1; q=P-o; ac=np.arctan2(np.abs(x),q@w); fl=np.linalg.norm(P-tie,axis=1)
    shell(H,bm,m,ac,fl,thick,groove,waves)
unit3=lambda v:np.asarray(v,float)/np.linalg.norm(v)
def ontop(H,x,y):
    h=H.t.ray_cast(Vector((x/100,y/100,2)),Vector((0,0,-1)))[0]; return None if h is None else np.array(h)*100
def rows(H,sex,ys,xs,dirf,ln,width=2.9,th=.6,lift=(.5,1.4),jit=.4,n=8):
    r=H.r
    for k,y in enumerate(ys):
        for x in xs:
            x=x+r.uniform(-jit,jit)+(.5*(xs[1]-xs[0]) if k%2 else 0); p=ontop(H,x,y)
            if p is None or abs(x)>5.9: continue
            G_,N=H.grow(p,dirf(x,y,r),ln*r.uniform(.85,1.12),n,lift); H.lock(G_,N,width,th,shade=(.7,1.05))
def hang(H,bm,sex,part,to_z,az0=62,width=3.0,out=0.,wave=0.,lay=2):
    """long hair falling from a parting"""
    r=H.r; K=L[sex]; tp=K['top']
    for l in range(lay):
        for i,y in enumerate(np.linspace(-4.6,9.5,8)):
            for sg in(1,-1):
                p=ontop(H,part+sg*(.5+1.5*l),y+r.uniform(-.3,.3)); 
                if p is None: continue
                a=math.radians(np.interp(i,[0,7],[az0+4,172])); goal=V3(sg*math.sin(a)*(8.3+out),2.6-math.cos(a)*(9.2+out),0); end=to_z+r.uniform(-1.,1.)+(1.5 if i==0 else 0)+1.2*l; zear=K['ei'][1]+1.5
                pts=[p+V3(0,0,.35),None,None]; q=np.array(H.near(V3(goal[0]*.80,goal[1]*.55+p[1]*.35,tp-4.5))[0]); side=np.array(H.near(V3(goal[0],goal[1],zear))[0]); d=unit3(side-V3(0,2.6,zear)); lift=.95-.35*l
                P=curve([tuple(p+V3(0,0,.5)),tuple(q+unit3(q-V3(0,2,tp-10))*lift*1.1),tuple(side+d*lift),tuple(side+d*(lift+out*.4)+V3(0,0,-.45*(zear-end))),tuple(side+d*(lift+out*.7-.4)+V3(-sg*.6,0,end-zear))],28)
                P=np.array(P)[::2]; t=np.linspace(0,1,len(P)); s=np.cross(d,V3(0,0,1)); P=P+s*(wave*np.sin(t*9+i*1.7+l)*t)[:,None]+d*(.25*wave*np.sin(t*7+i)*t)[:,None]
                N=np.array([unit3(q_-V3(0,2.6,min(q_[2],tp-9))) for q_ in P]); H.lock(P,N,width*r.uniform(.9,1.15),.62,tip=.1,shade=(.72,1.05))
def knot(H,c,r0,ax=V3(0,1,0),w=1.6,n=9):
    e1=unit3(np.cross(ax,V3(1,0,.01))); e2=np.cross(ax,e1)
    for a in np.linspace(0,2*math.pi,n,endpoint=False):
        P=[]
        for t in np.linspace(0,1,7): ph=.25+t*2.6; b_=a+t*1.9; P.append(c+ax*(-math.cos(ph))*r0*.85+(e1*math.cos(b_)+e2*math.sin(b_))*r0*math.sin(ph))
        P=np.array(P); N=np.array([unit3(p-c) for p in P]); H.lock(P,N,w,.45,tip=.45,shade=(.8,1))
def tail(H,c,ln,back=1.7,n=9,spread=1.,wave=.5,w=1.8):
    r=H.r
    for i in range(n):
        a=i/n*2*math.pi; o=V3(math.cos(a)*1.0,math.sin(a)*.8,0)*spread; l_=ln*r.uniform(.82,1.05); t=np.linspace(0,1,10)
        P=np.array([c+o*(.5+1.05*math.sin(min(u*1.5,1)*math.pi*.72))+V3(wave*math.sin(u*5+i*.6),back*math.sin(min(u*3.2,math.pi*.62)),.9*math.sin(u*math.pi*1.1)*(u<.5)-l_*max(u-.06,0)) for u in t]); N=np.repeat(unit3(o+V3(0,.5,0))[None],10,0); H.lock(P,N,w,.55,shade=(.72,1))
def braid(H,path,w=1.5):
    """three strands crossing over"""
    path=np.array(path,float); n=len(path); T=np.gradient(path,axis=0); T/=np.linalg.norm(T,axis=1)[:,None]; S=np.repeat(V3(1,0,0)[None],n,0); S-=T*(S*T).sum(1)[:,None]; S/=np.linalg.norm(S,axis=1)[:,None]; B=np.cross(S,T)
    for k in range(3):
        a=np.arange(n)*2*math.pi/8+k*2*math.pi/3; t=np.linspace(0,1,n); sc=w*(1-.35*t); P=path+S*(np.sin(a)*sc*.62)[:,None]+B*(np.sin(2*a)*sc*.30)[:,None]; H.lock(P,B*np.sign((B*V3(0,1,0)).sum(1).mean() or 1),1.35*w,.62,tip=.5,shade=(.85,1))
def strands(H,sex,azs,ln,w=1.0):
    r=H.r
    for sg in(1,-1):
        for k,az in enumerate(azs): p=H.root(sg*az,20-7*k); f=lambda p,t,sg=sg:V3(sg*(.55-1.0*t),-.30+.35*t,-1.); f.hug=False; P,N=H.grow(p,f,ln-2*k,9,(.2,.55),.02); H.lock(P,N,w,.28,shade=(.85,1.05))
def swept(H,bm,chunk=1.):
    """short sides, longer top pushed up and back off the forehead"""
    r=H.r; P=co(bm); X,Y,Z=P.T; tp=L['male']['top']; top=ss(170.5,175.,Z)*ss(11.,5.,Y); back=np.linalg.norm(P-V3(0,-6,171),axis=1)
    shell(H,bm,scalp(bm,'male'),np.arctan2(X,Z-164.),back,.38+.62*top,.15,15/chunk**.5)
    for k,(y,up,ln) in enumerate([(5.6,.3,5.6),(3.0,.4,6.),(.8,.6,6.3),(-.6,1.1,6.8),(-1.7,1.6,6.8)]):
        for x in np.arange(-5.0,5.1,1.9*chunk):
            x=x+r.uniform(-.45,.45)+(.9 if k%2 else 0); h=H.t.ray_cast(Vector((x/100,y/100,2)),Vector((0,0,-1)))[0]
            if h is None or abs(x)>5.4: continue
            p=np.array(h)*100; d=V3(.10*x+.35+r.uniform(-.2,.2),1.0,0); f=lambda p,t,up=up,d=d:d+V3(0,0,up*max(0,1.3-t*2.6)-(.55*t))
            G_,N=H.grow(p,f,ln*r.uniform(.85,1.1),8,(.55+.25*(k>2),1.35+.55*(k>2))); H.lock(G_,N,3.0*min(chunk,1.5),.62,shade=(.7,1.05))
def tied(H,bm,chunk=1.):
    """swept back from a side parting into a low knot with a tail, loose locks at the face"""
    r=H.r; K=L['female']; tie=V3(0,12.6,163.6); px=-2.2
    P=co(bm); ax=tie-V3(0,-9,172.); ax/=np.linalg.norm(ax); q=P-V3(0,-9,172.); u=q[:,0]; w=np.cross(ax,V3(1,0,0)); h=q@w
    shell(H,bm,scalp(bm,'female'),np.arctan2(np.abs(u),h*np.sign(w[2])),np.linalg.norm(P-tie,axis=1),.55,.17,15/chunk**.5)
    for i,x in enumerate(np.arange(-5.2,5.3,1.5*chunk)):   # the hairline, rising off the parting
        q=np.array(H.t.ray_cast(Vector((x/100,-.30,(K['top']-3.4-.05*abs(x)**1.6)/100)),Vector((0,1,0)))[0])*100; sd=1 if x>px else -1
        f=lambda p,t,sd=sd:V3(sd*(1.1-1.3*t),.55+.9*t,.75*(1-1.9*t)); P,N=H.grow(q,f,10.5,9,(.2,1.05),.03); H.lock(P,N,2.3*chunk,.55,tip=.35)
        f=lambda p,t,sd=sd:V3(sd*(.5-.6*t),1.,.1-.5*t); q2=q+V3(sd*.6,2.6,1.5); P,N=H.grow(q2,f,12.,9,(.3,1.0),.03); H.lock(P,N,2.4*chunk,.55,tip=.35)
    for a in np.arange(0,360,40*chunk):   # the knot
        c=math.radians(a); P=np.array([tie+V3(0,1.0,0)+V3(math.cos(c+t*2.4)*1.75*math.sin(.35+t*2.4),1.6*math.cos(t*2.9)*-1+.4,math.sin(c+t*2.4)*1.75*math.sin(.35+t*2.4)) for t in np.linspace(0,1,7)]); N=P-(tie+V3(0,1,0)); N/=np.linalg.norm(N,axis=1)[:,None]; H.lock(P,N,1.7*chunk,.45,tip=.4,shade=(.75,1))
    for i in range(int(9/chunk)):   # the tail
        a=i/(9/chunk)*2*math.pi; o=V3(math.cos(a)*.95,1.1+math.sin(a)*.75,0); ln=r.uniform(11,15); P=np.array([tie+o*(.6+1.0*math.sin(min(t*1.4,1)*math.pi*.75))+V3(.5*math.sin(t*4+i),1.6*math.sin(t*2.2)-.4*t,-.4-ln*t) for t in np.linspace(0,1,9)]); N=np.repeat((o*V3(1,1,0)-V3(0,.9,0))[None],9,0); N/=np.linalg.norm(N[0]); H.lock(P,N,1.7*chunk,.5,shade=(.7,1))
    for sg in(1,-1):   # loose at the temples
        for k in range(2):
            p=H.root(sg*(66+9*k),20-8*k); f=lambda p,t,sg=sg:V3(sg*(.55-1.0*t),-.35+.35*t,-1.); f.hug=False; P,N=H.grow(p,f,9.5-2*k,9,(.2,.55),.02); H.lock(P,N,1.0,.28,shade=(.8,1.05))

def bearded(H,bm,kind):
    """kind: full, goatee, moustache, short, long, braided, chops"""
    K=L['male']; r=H.r; mz=K['mz']; ey=K['ear'][0]; P=co(bm); X=np.abs(P[:,0]); Y=P[:,1]; Z=P[:,2]; mw=K['mx']*K['mscale']; big={'long':1.35,'braided':1.2,'short':.55,'goatee':.95}.get(kind,1.)
    top=np.interp(Y,[-10,-8,-6,-3,0,ey-2.4],[mz-.95,mz-.6,mz+.6,mz+2.3,mz+3.6,mz+6.5]); low=np.interp(Y,[-10,-4,ey-2.4],[151.8,151.5,154.5]); lip=np.hypot(X/(mw+.05),(Z-mz)/1.02)
    chin=ss(-.4,.5,top-Z)*ss(-.5,.9,Z-low)*ss(ey-1.9,ey-2.9,Y)*ss(.95,1.2,lip); side=ss(mw-.2,mw+.5,X)*ss(mz+1.9,mz+.6,Z)*ss(K['chin'],K['chin']+1,Z)*(X<5)*(Y<-5)
    must=ss(.0,.45,Z-(mz+.85-.30*(X/mw)**2))*ss(.35,.0,Z-(K['nz']-.95-.20*X))*ss(mw+.65,mw+.1,X)*(Y<-5)
    if kind=='goatee': chin*=ss(3.6,2.6,X); side*=ss(4.0,3.4,X)
    if kind=='moustache': chin*=0; side*=0
    if kind=='chops': chin*=ss(2.4,3.6,X); side*=0; must*=0
    m=np.maximum(np.maximum(chin,side),must)*ss(.92,1.08,lip)
    shell(H,bm,m,np.arctan2(P[:,0],-(Y-3.)),Z*.9,(.40+.45*ss(mz+1,K['chin'],Z)*ss(1,-6,Y))*(1-.25*must)*(.6 if kind=='short' else 1.),.17,20,3)
    def edge(azs,ln,w=2.5,inw=.35):
        for a in azs:
            az=math.radians(a); d=V3(math.sin(az),-math.cos(az),0); h=H.t.ray_cast(Vector((V3(0,1,K['chin']+.9)+d*30)/100),Vector(-d))[0]; q=np.array(h)*100+d*.25
            f=lambda p,t,d=d:V3(-d[0]*inw,-.05+.25*t,-1.); f.hug=False; G_,N=H.grow(q,f,(ln-.022*abs(a))*r.uniform(.9,1.1),7,(.35,.6)); H.lock(G_,N,w,.62,shade=(.75,1.))
    if kind=='full': edge(np.arange(-50,51,12.5),3.6)
    if kind=='goatee': edge((-16,-5,6,16),3.6,2.0,.5)
    if kind=='long': edge(np.arange(-56,57,14),5.5,2.7,.45); edge((-28,-16,-5,6,17,28),9.5,2.7,.55)
    if kind=='braided':
        edge(np.arange(-50,51,14),3.4)
        for sg in(1,-1): q=np.array(H.near(V3(sg*1.6,-10,K['chin']+.6))[0]); braid(H,[q+V3(sg*.25*t,-.7-.4*math.sin(t*3)+.5*t,-.2-7.2*t) for t in np.linspace(0,1,20)],.95)
    if kind in('moustache','full','goatee','long','braided'):
        for sg in(1,-1):
            for i in range(3 if kind=='moustache' else 2):
                q=np.array(H.near(V3(sg*(.75+.95*i),-10.5,mz+1.35-.12*i))[0]); dn=.95 if kind=='moustache' else .75; f=lambda p,t,sg=sg:V3(sg*(1.1-.35*t),.25*t,-.30-dn*t); G_,N=H.grow(q,f,(4.2 if kind=='moustache' else 3.0)-.5*i,6,(.22,.40)); H.lock(G_,N,1.05,.34,shade=(.8,1.))
def style(H,bm,sex,i):
    """1..12: the numbers saved with a character; keep their order"""
    K=L[sex]; tp=K['top']; M=sex=='male'; P,x,y,z,_,_=fields(bm,sex); dz=0 if M else -1.; nape=V3(0,12.6 if not M else 13.2,163.6)
    fwd=lambda a,s=0:(lambda X_,Y_,r:(lambda p,t:V3(.16*X_+s+r.uniform(-.05,.05),-1.,a*(1-2.0*t)-1.1*t*t)))
    if i==1:
        if M: swept(H,bm)
        else: cap(H,bm,sex); hang(H,bm,sex,-1.6,152.5,66,3.1,.3,.35)      # shoulder length
    elif i==2:
        if M: cap(H,bm,sex,None,.36); rows(H,sex,(8,5.2,2.6,.2,-1.9,-3.1),np.arange(-5,5.1,1.9),lambda X_,Y_,r:(lambda p,t,c=r.uniform(-.8,.8),b=(1. if Y_>1 else -.35):V3(.15*X_+c,b,.9-1.9*t)),5.2,2.0,.5,(.45,.95),.5,7)   # tousled
        else: tied(H,bm)
    elif i==3: cap(H,bm,sex,None,.42); rows(H,sex,(7,4.2,1.6,-1.),np.arange(-5.2,5.3,1.9),fwd(.35),6.4,2.6,.5,(.45,.75)); rows(H,sex,(-2.6,),np.arange(-5,5.1,1.7),fwd(.4),4.6,2.2,.45,(.4,.6))   # crop with a fringe
    elif i==4: cap(H,bm,sex,None,.45); rows(H,sex,(7,4.4,2.0,-.4,-2.3,-3.3),np.arange(-4.6,5.2,2.0),lambda X_,Y_,r:(lambda p,t:V3(1.,-.35+.9*t,.75-2.9*t)),6.6,2.9,.6,(.5,1.0))   # swept to the side
    elif i==5: t=ontop(H,0,7.6)+V3(0,.2,.5); cap(H,bm,sex,t,.45); knot(H,t+V3(0,.55,1.15),1.75,unit3(V3(0,.5,1)),1.7); knot(H,t+V3(0,.1,.1),1.0,unit3(V3(0,.5,1)),1.1,7); strands(H,sex,(68,) if M else (64,73),6 if M else 9)   # topknot
    elif i==6: cap(H,bm,sex); hang(H,bm,sex,0. if M else -1.2,157.2,60,3.0,.45,.12)   # bob
    elif i==7: t=V3(0,11.6,tp-5.2); cap(H,bm,sex,t,.5); knot(H,t+V3(0,.5,.1),1.15,unit3(V3(0,1,.4)),1.3,7); tail(H,t+V3(0,1.2,.3),16 if M else 21,2.5,10,1.15); strands(H,sex,(70,) if M else (64,73),8)   # high ponytail
    elif i==8: cap(H,bm,sex,nape,.5); braid(H,[nape+V3(0,.9+1.1*math.sin(t*2.6),.6-(15 if M else 19)*t) for t in np.linspace(0,1,38)],1.75); strands(H,sex,(68,) if M else (64,73),9)   # braid
    elif i==9: cap(H,bm,sex); hang(H,bm,sex,1.0,147.5 if M else 146.,64,3.2,.35,.55,2)   # long and loose
    elif i==10:   # crest
        m=scalp(bm,sex)*ss(3.6,2.2,np.abs(x))*ss(tp-14,tp-9,z+.6*np.maximum(y-6,0)); cap(H,bm,sex,None,1.1,12,.14,m)
        for k,yy in enumerate((-3.0,-1.2,.8,3.,5.2,7.4,9.6,11.4)):
            for s in(-.8,.8):
                p=ontop(H,s,yy); 
                if p is None: continue
                f=lambda p,t,s=s:V3(-s*.10,.45+.5*t,1.1-.5*t); f.hug=False; P_,N=H.grow(p,f,5.4-.25*k,7,(.4,3.6)); N=np.repeat(V3(s,-.25,.15)[None],len(P_),0); H.lock(P_,N,3.0,.8,shade=(.6,1.08))
    elif i==11: cap(H,bm,sex,None,.16+.42*ss(tp-7,tp-3,z),18,.12); rows(H,sex,(7.4,5,2.6,.2,-1.9,-3.1),np.arange(-4.4,3.6,1.9),lambda X_,Y_,r:(lambda p,t:V3(-1.1,.25+.8*t,.95-3.1*t)),7.4,3.0,.65,(.6,1.1))   # shaved sides
    elif i==12:   # curls
        m=scalp(bm,sex); cap(H,bm,sex,None,1.0,9,.10,m); r=H.r; N0=nrm(bm); ix=[]; 
        for q in r.permutation(len(P)):
            if m[q]>.6 and all(np.linalg.norm(P[q]-P[w])>1.75 for w in ix): ix.append(q)
        for q in ix:
            c=P[q]+N0[q]*r.uniform(.9,1.5); u=unit3(np.cross(N0[q],r.normal(size=3))); w=np.cross(N0[q],u); a=np.linspace(0,5.4,6)+r.uniform(0,6); P_=np.array([c+(u*math.cos(k)+w*math.sin(k))*.92+N0[q]*(.30-.12*j) for j,k in enumerate(a)]); H.lock(P_,np.repeat((N0[q]*1.)[None],6,0)+(P_-c)*.5,1.55,.62,tip=.45,shade=(.75,1.08))
