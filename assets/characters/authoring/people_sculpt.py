"""Sculpts and paints the human heads and bare bodies on Polytope's rounded parts. Used by build_people.py.
All lengths are centimetres, the front faces -y and the wearer's left is +x."""
import bpy,bmesh,sys,math,os
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
A=os.environ.get('PARTS') or os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','polytope','smooth','')
TW,TH=2048,1024
ss=lambda a,b,x: (lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
G=lambda d:np.exp(-d*d)
L={ # landmarks
'male':dict(ei=(2.02,165.80),eo=(5.30,166.05),hu=1.22,hl=.78,brow=[(1.5,167.95),(3.4,168.80),(5.0,169.05),(6.45,168.25)],bw=.44,mz=157.62,mx=3.25,nz=161.0,chin=153.2,ax=4.5,ear=(5.35,163.0,2.05,3.75,-.30),zlo=143.,mscale=.90,top=178.5),
'female':dict(ei=(1.92,164.70),eo=(5.32,165.20),hu=1.42,hl=.82,brow=[(1.55,167.6),(3.1,168.3),(4.65,168.55),(6.1,167.75)],bw=.30,mz=157.72,mx=2.95,nz=160.9,chin=153.9,ax=2.5,ear=(3.0,162.0,1.75,3.3,-.20),zlo=141.,mscale=.96,top=177.9)}
def load(sex,part='head_01',whole=False):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=A+f'pt_{sex}_armor_{part}.glb')
    o=next(o for o in bpy.data.objects if o.type=='MESH' and o.vertex_groups); arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    for x in list(bpy.data.objects):
        if x not in(o,arm): bpy.data.objects.remove(x)
    bm=bmesh.new(); bm.from_mesh(o.data); bm.transform(o.matrix_world); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=2e-5)
    if whole: return o,arm,bm
    seen=set(); kill=[]   # the iris lenses go: eyes are painted on a real eyeball
    for v in bm.verts:
        if v in seen: continue
        st=[v]; isl=[]; seen.add(v)
        while st:
            a=st.pop(); isl.append(a)
            for e in a.link_edges:
                b=e.other_vert(a)
                if b not in seen: seen.add(b); st.append(b)
        if len(isl)<40: kill+=isl
    bmesh.ops.delete(bm,geom=kill,context='VERTS')
    bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,0,0),plane_no=(1,0,0),clear_inner=True,dist=2e-4)
    for v in bm.verts:
        if abs(v.co.x)<4e-4: v.co.x=0
    lay=bm.verts.layers.deform.active; keep={g.index:g.name for g in o.vertex_groups}; back={n:i for i,n in keep.items()}
    q=bmesh.ops.duplicate(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:]); new=[g for g in q['geom'] if isinstance(g,bmesh.types.BMVert)]; nf=[g for g in q['geom'] if isinstance(g,bmesh.types.BMFace)]
    for v in new:
        v.co.x=-v.co.x; d=v[lay]; w=dict(d.items()); d.clear()
        for i,x in w.items(): n=keep[i]; m=n.replace('Left','@').replace('Right','Left').replace('@','Right'); d[back.get(m,i)]=x
    bmesh.ops.reverse_faces(bm,faces=nf); mid=[v for v in bm.verts if v.co.x==0]; bmesh.ops.remove_doubles(bm,verts=mid,dist=1e-5)
    return o,arm,bm
def co(bm): return np.array([v.co for v in bm.verts])*100
def put(bm,P):
    for v,p in zip(bm.verts,P/100): v.co=p
def nrm(bm): bm.normal_update(); return np.array([v.normal for v in bm.verts])
def edges(bm): bm.verts.index_update(); return np.array([(e.verts[0].index,e.verts[1].index) for e in bm.edges])
def relax(bm,P,it,amt,mask=None):
    E=edges(bm); n=len(P); deg=np.bincount(E.ravel(),minlength=n)[:,None]; bd=np.array([v.is_boundary for v in bm.verts])
    m=np.ones(n) if mask is None else mask.copy(); m[bd]=0; m=m[:,None]
    for _ in range(it):
        for k in(amt,-amt*1.04) if amt<.6 else(amt,):
            S=np.zeros_like(P); np.add.at(S,E[:,0],P[E[:,1]]); np.add.at(S,E[:,1],P[E[:,0]]); P=P+(S/deg-P)*k*m
    return P
def almond(K,x,z):
    """signed: >0 inside the eye opening; also distances above the upper and below the lower lid line"""
    (xi,zi),(xo,zo)=K['ei'],K['eo']; t=(x-xi)/(xo-xi); tc=np.clip(t,0,1); base=zi+(zo-zi)*tc
    up=base+K['hu']*(np.maximum(tc,1e-6)**.62*(1-tc)**.75)*1.9; lo=base-K['hl']*(np.maximum(tc,1e-6)**.95*(1-tc)**.6)*2.0
    return t,up,lo
def seg(p,a,b):
    a=np.array(a,float); b=np.array(b,float); d=b-a; t=np.clip(((p-a)@d)/(d@d),0,1); return np.linalg.norm(p-(a+t[:,None]*d),axis=1),t
def poly(p,pts):
    D=np.full(len(p),1e9); T=np.zeros(len(p)); n=len(pts)-1
    for i in range(n):
        d,t=seg(p,pts[i],pts[i+1]); m=d<D; D[m]=d[m]; T[m]=(i+t[m])/n
    return D,T
def curve(pts,n=24):
    P=[np.array(p,float) for p in pts]; P=[2*P[0]-P[1]]+P+[2*P[-1]-P[-2]]; o=[]
    for i in range(1,len(P)-2):
        for k in range(n//(len(P)-3)):
            t=k/(n//(len(P)-3)); a,b,c,d=P[i-1:i+3]; o.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-3*c+d-a)*t**3))
    return o+[P[-2]]
def refine(bm,K):
    (xi,zi),(xo,zo)=K['ei'],K['eo']; ec=np.array([(xi+xo)/2,(zi+zo)/2]); ey=K['ear']
    def want(p):
        x,y,z=abs(p[0]),p[1],p[2]
        if y<1.5 and x<6.6 and abs(z-ec[1])<1.5 and abs(x-ec[0])<2.3: return .17
        if y<0 and x<7 and K['chin']<z<K['ei'][1]+4: return .34
        if x>6.3 and abs(y-ey[0])<2.8 and abs(z-ey[1])<4.6: return .32
        return .75
    for _ in range(4):
        es=[e for e in bm.edges if e.calc_length()*100>1.45*want(np.array((e.verts[0].co+e.verts[1].co)/2)*100)]
        if not es: break
        bmesh.ops.subdivide_edges(bm,edges=es,cuts=1,use_grid_fill=True); bmesh.ops.triangulate(bm,faces=bm.faces)
        bmesh.ops.beautify_fill(bm,faces=bm.faces,edges=[e for e in bm.edges if not e.is_boundary])
    for _ in range(2): bmesh.ops.dissolve_degenerate(bm,edges=bm.edges,dist=.0005); bmesh.ops.triangulate(bm,faces=bm.faces)
def calm(bm,P,it=3):
    """pulls single vertices that stick out of their neighbourhood back into it"""
    E=edges(bm); n=len(P); deg=np.bincount(E.ravel(),minlength=n)[:,None]; bd=np.array([v.is_boundary for v in bm.verts]); ln=np.linalg.norm(P[E[:,0]]-P[E[:,1]],axis=1); ml=np.zeros(n); np.add.at(ml,E[:,0],ln); np.add.at(ml,E[:,1],ln); ml/=deg[:,0]
    for _ in range(it):
        S=np.zeros_like(P); np.add.at(S,E[:,0],P[E[:,1]]); np.add.at(S,E[:,1],P[E[:,0]]); q=S/deg-P; m=(np.linalg.norm(q,axis=1)>.42*ml)&~bd; P=P+q*(.8*m)[:,None]
    return P
def unfold(bm,P,mask,face,least,tries=14):
    """smooths where the skin folds under itself, until it all faces the given way"""
    for _ in range(tries):
        put(bm,P); N=nrm(bm); bad=((N@np.array(face,float))<least)&(mask>.2)
        if not bad.any(): break
        E=edges(bm)
        for _ in range(2): b=bad.copy(); bad[E[:,0]]|=b[E[:,1]]; bad[E[:,1]]|=b[E[:,0]]
        P=relax(bm,P,6,.65,bad*mask)
    return P
def smooth_lips(bm,P,K):
    """The sculpted lips fold over themselves in places, which shades as crumbs: lay the skin there out flat, seen from
    the front, and shape the lips anew on the smooth face."""
    w=ss(3.,-2.,P[:,1])*np.exp(-(P[:,0]/4.)**6-((P[:,2]-K['mz'])/1.7)**6); w[w<.02]=0; y0=P.copy(); m=np.exp(-(P[:,0]/5.5)**6-((P[:,2]-K['mz'])/2.8)**6)*(P[:,1]<0)>.02; src=np.stack([y0[m,0],y0[m,2]],1); ys=y0[m,1]
    P=unfold(bm,P,w,(0,-1,0),.5,60); on=np.where(w>0)[0]
    flat=P.copy(); flat[:,1]=flat[:,1]*(1-w)+(-8.)*w; flat=relax(bm,flat,30,.5,w); P[:,0]=flat[:,0]; P[:,2]=flat[:,2]
    # the skin without its lips: a curved sheet fitted around each point, then the lips laid on it
    for i in on:
        d=src-P[i,[0,2]]; k=np.sqrt(np.exp(-(d**2).sum(1)/(2*.75**2))); A=np.stack([np.ones(len(d)),d[:,0],d[:,1],d[:,0]**2],1)*k[:,None]
        flat[i,1]=np.linalg.lstsq(A,ys*k,rcond=None)[0][0]
    x=np.abs(P[:,0]); dz=P[:,2]-K['mz']; q=np.clip(x/(K['mx']*K['mscale']),0,1); fu=(1-q**2.2)
    lip=.30*fu*np.exp(-((dz-.42)/.42)**2)+.34*fu*np.exp(-((dz+.52)/np.where(dz<-.52,.55,.45))**2)-.16*(1-q**6)*np.exp(-((dz+.02)/.17)**2)
    P[:,1]=P[:,1]*(1-w)+(flat[:,1]-lip)*w
    return P
# what every face gets before its own numbers: fuller lips and nose, softer cheeks, a little more width
EVERY={'male':dict(hollow=-.13,lips=.22,nosew=.12,wing=.05,eyes=.07,cheek=-.03,wide=.045,brow=-.04,long=-1.15,nose=-.22,jaw=-.22,chin=-.12,round=1.),
 'female':dict(hollow=-.17,lips=.16,nosew=.12,eyes=.03,wide=.045,cheek=-.07,jaw=.10,long=-1.0,nose=-.18,tip=.06,round=1.)}
CALM=dict(long=.55,nose=.6,wide=.6,jaw=.6)   # how much of a face's own number counts where faces grew too long and sharp
def person(sex,f): return {k:EVERY[sex].get(k,0)+f.get(k,0)*CALM.get(k,1) for k in {**EVERY[sex],**f}}
_seam={}
def seam(sex):
    """the line where the neck meets the bare body, from the pack part: points in cm and the way the skin faces there"""
    if sex not in _seam:
        bm=bmesh.new(); o0=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=A+f'pt_{sex}_armor_head_01.glb'); new=[x for x in bpy.data.objects if x not in o0]; o=next(x for x in new if x.type=='MESH' and x.vertex_groups); me=o.data; M=o.matrix_world
        n=np.zeros((len(me.vertices),3))
        for l in me.loops: n[l.vertex_index]+=me.corner_normals[l.index].vector
        p=np.array([M@v.co for v in me.vertices])*100; n=n@np.array(M.to_3x3()).T; bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=2e-5); e=np.array([M@v.co for v in bm.verts if v.is_boundary])*100; bm.free()
        e=e[e[:,2]<158]; d=np.linalg.norm(p[:,None]-e[None],axis=2).min(1); k=d<.01; p,n=p[k],n[k]; q=np.concatenate([p,p*[-1,1,1]]); m=np.concatenate([n,n*[-1,1,1]]); _seam[sex]=(q,m/np.maximum(np.linalg.norm(m,axis=1),1e-9)[:,None])
        for x in new: bpy.data.objects.remove(x)
    return _seam[sex]
def seam_far(sex,p):
    s=seam(sex)[0]; f=p.reshape(-1,3); out=np.full(len(f),99.); c=np.where((f[:,2]>138)&(f[:,2]<160))[0]
    for i in range(0,len(c),20000): j=c[i:i+20000]; out[j]=np.sqrt(((f[j,None]-s[None])**2).sum(2).min(1))
    return out.reshape(p.shape[:-1])
def seam_shade(me,sex,scale=1.):
    """neck and body face the same way along their join, so no line shows"""
    s,m=seam(sex); P=np.array([v.co for v in me.vertices])*scale; N=np.array([v.normal for v in me.vertices]); d=np.sqrt(((P[:,None]-s[None])**2).sum(2)); w=1/(d+.05)**4; q=(w[:,:,None]*m[None]).sum(1); q/=np.linalg.norm(q,axis=1)[:,None]; t=ss(3.,.3,d.min(1))[:,None]; N=N*(1-t)+q*t; N/=np.linalg.norm(N,axis=1)[:,None]
    me.normals_split_custom_set_from_vertices([tuple(x) for x in N])
def sculpt(bm,sex,f=None,k=1.):
    """f: face shape numbers added to the neutral face; k: strength of the anatomy"""
    f=person(sex,f or {}); K=L[sex]; M=sex=='male'; P=co(bm); raw=P.copy(); (xi,zi),(xo,zo)=K['ei'],K['eo']; ecx,ecz=(xi+xo)/2,(zi+zo)/2
    P=calm(bm,relax(bm,P,2,.35),4)
    x=np.abs(P[:,0]); front=ss(2.5,-1.5,P[:,1])
    # flatten the pack's eyes into the face before shaping new ones
    r=np.hypot((x-ecx)/2.1,(P[:,2]-ecz)/1.15); P=relax(bm,P,40,.65,ss(1.25,.8,r)*front)
    r=np.hypot(x/4.2,(P[:,2]-K['mz'])/1.9); P=relax(bm,P,60,.65,ss(1.15,.75,r)*front)
    P=unfold(bm,P,ss(1.15,.9,r)*front,(0,-1,0),.45)
    # a narrower, straighter mouth
    m=ss(4.6,2.2,x)*ss(3.2,1.2,np.abs(P[:,2]-K['mz']))*front; P[:,0]*=1-(1-K['mscale'])*m
    N=nrm(bm) if not put(bm,P) else 0
    def add(w,amt,d=None): 
        nonlocal P; P=P+(N if d is None else np.array(d,float)[None]*np.array([1,1,1.])*np.stack([np.sign(P[:,0]) if d[0] else np.ones(len(P)),np.ones(len(P)),np.ones(len(P))],1))*(w*amt*k)[:,None]
    X=np.abs(P[:,0]); Z=P[:,2]; Yv=P[:,1]; g=lambda cx,cz,rx,rz,a=0:(lambda dx,dz:np.exp(-((dx*math.cos(a)+dz*math.sin(a))/rx)**2-((-dx*math.sin(a)+dz*math.cos(a))/rz)**2))(X-cx,Z-cz)*front
    XZ=np.stack([X,Z],1); br=curve([(b[0],b[1]-.35) for b in K['brow']]); D,T=poly(XZ,br); j=1 if M else .45
    add(G(D/.75)*front*(1-.35*T),.30*j+f.get('brow',0),(0,-1,-.25)); add(g(0,K['ei'][1]+2.0,1.3,.9),.16*j,(0,-1,0))
    add(g(ecx-.2,ecz+.1,2.3,1.05),.20*(1 if M else .6)+f.get('socket',0),(0,1,0)); add(g(xi-.75,ecz+.2,.7,1.0),.22 if M else .08,(0,1,0))
    cz=ecz-2.9; add(g(5.7,cz,2.2,.95,.35),.20+f.get('cheek',0)); add(g(5.2,cz-3.2,2.1,2.3,-.35),(.16 if M else .20)-f.get('hollow',0))
    add(g(7.3,ecz+4.,1.2,2.4),-.22*j); add(g(3.3,ecz+4.9,1.8,1.3),.10*j)
    nl=curve([(1.95,K['nz']+.5),(3.0,K['nz']-1.2),(3.75,K['mz']-.1)]); D,T=poly(XZ,nl); add(G(D/.28)*front,-.07*j); add(g(3.3,K['nz']+.6,1.0,1.0),.13)
    # nose
    add(g(0,K['ei'][1]-1.5,.55,1.1),(.14 if M else -.06)+f.get('bridge',0),(0,-1,0)); add(g(.75,K['ei'][1]-1.0,.5,1.6),.10*j,(1,-.3,0)); add(g(1.6,K['nz']-.1,.5,.55),(.16 if M else .05)+f.get('wing',0)); add(g(0,K['nz']-.2,.8,.6),(.06 if M else -.22)+f.get('tip',0),(0,-1,.4))
    # mouth and chin
    mw=K['mx']*K['mscale']; q=np.clip(X/mw,0,1); fu=(1-q**2.2); add(np.exp(-((Z-(K['mz']+.38))/.40)**2)*fu*front,.34 if M else .46,(0,-1,0)); add(np.exp(-((Z-(K['mz']-.40))/np.where(Z<K['mz']-.4,.62,.42))**2)*(1-q**2.6)*front,.32 if M else .44,(0,-1,0))
    add(np.exp(-((Z-(K['mz']-.04-.10*q))/.13)**2)*(X<mw+.2)*front,.24,(0,1,0)); add(g(0,K['mz']+1.6,.30,.7),.10,(0,1,0))
    add(g(0,K['mz']-1.55,1.7,.5),-.13); add(g(1.0,K['chin']+.9,1.3,1.0),(.30 if M else .06)+f.get('chin',0),(.35,-1,0)); add(g(0,K['chin']+.6,.28,.7),(-.12 if M else 0)); add(g(K['mx']+.1,K['mz'],.45,.4),-.07)
    # jaw corner and edge
    jw=ss(5.5,8.,X+.3*np.abs(Yv-2))*0+np.exp(-((Yv-1.6)/2.6)**2-((Z-(K['chin']+2.6))/1.6)**2)*ss(3.5,5.5,X); add(jw,(.42 if M else -.40)+f.get('jaw',0),(1,0,-.35))
    # neck: the two cords and the throat
    e=K['ear']; a=np.array([7.0,e[0]+1.2,e[1]-6.]); b=np.array([1.2,-1.6 if M else -1.9,K['zlo']+(1.8 if M else 2.4)]); d,t=seg(np.stack([X,Yv,Z],1),a,b); add(G(d/.95)*ss(0,.15,t),.30 if M else .16); 
    if M: add(np.exp(-(X/.8)**2-((Z-149.4)/.9)**2)*ss(1,-1,Yv),.35,(0,-1,0))
    # ears: rim, bowl and lobe
    ey,ez,ry,rz,tl=e; dy=(Yv-ey)*math.cos(tl)-(Z-ez)*math.sin(tl); dz=(Yv-ey)*math.sin(tl)+(Z-ez)*math.cos(tl); rho=np.hypot(dy/ry,dz/rz); ear=ss(7.0,7.6,X)*(rho<1.6)*ss(-.2,.3,N[:,0]*np.sign(P[:,0]))
    add(ear*G((rho-.80)/.17),.20,(1,0,0)); add(ear*G(rho/.52)*(dz>-rz*.62),-.62,(1,0,0)); add(ear*G((rho-.5)/.10)*(dy>0),.18,(1,0,0))
    P[:,0]*=1-.05*ss(7.2,9.,X)*(rho<1.7) if M else 1
    if not M: w=ss(K['mz']+1.5,K['chin'],P[:,2])*ss(3.,-2.,P[:,1])*ss(147,151,P[:,2]); P[:,0]*=1-.08*w
    else: w=0
    if not M: P[:,0]*=1-.045*ss(2.,-2.,P[:,1])*ss(178,170,P[:,2])
    e7=ear*ss(7.,8.,X); P[:,0]-=np.sign(P[:,0])*np.maximum(np.abs(P[:,0])-7.2,0)*(.30 if M else .38)*ss(-.1,.4,ear)
    P=calm(bm,P); P=relax(bm,P,6,.5,ear); X=np.abs(P[:,0]); Z=P[:,2]
    P=unfold(bm,P,front*np.maximum(G(np.hypot(X/2.2,(Z-K['ei'][1]-.8)/1.3)),G(np.hypot(X/4.,(Z-K['mz'])/1.6))),(0,-1,0),.12,8)
    P=unfold(bm,P,front*ss(1.7,1.2,np.hypot((X-ecx)/2.1,(Z-ecz)/1.2)),(0,-1,0),.38,10)
    if not M: P=relax(bm,P,14,.5,front*np.exp(-(X/2.0)**4-((Z-K['ei'][1]-1.3)/1.7)**4)); X=np.abs(P[:,0]); Z=P[:,2]
    if M: P=smooth_lips(bm,P,K); X=np.abs(P[:,0]); Z=P[:,2]
    P=relax(bm,P,10,.5,front*np.exp(-((X-5.4)/2.3)**4-((Z-(ecz+K['mz'])/2)/3.6)**4)*ss(2.6,3.8,X)); X=np.abs(P[:,0]); Z=P[:,2]   # cheeks without creases
    jl=K['chin']+1.4+.40*np.clip(P[:,1]+7,0,9); P=relax(bm,P,26 if M else 16,.65,.8*np.exp(-((Z-jl)/1.9)**2)*ss(1.2,3.2,X)*ss(5.,2.5,P[:,1])); X=np.abs(P[:,0]); Z=P[:,2]   # the edge of the jaw rounded off
    if not M: P=relax(bm,P,24,.65,front*np.exp(-((X-4.5)/1.1)**4-((Z-K['mz']+.2)/1.5)**4)); X=np.abs(P[:,0]); Z=P[:,2]   # no crease beside the mouth
    w=ss(.0,3.,seam_far(sex,raw))[:,None]; P=raw*(1-w)+P*w; X=np.abs(P[:,0]); Z=P[:,2]   # the neck still meets the body
    # eyes: lids standing off a real ball
    put(bm,P); X=np.abs(P[:,0]); Z=P[:,2]; F=P[:,1]<1.; t,up,lo=almond(K,X,Z); near=(t>-.25)&(t<1.25)&(np.abs(Z-ecz)<2.)&F
    for nm,c in(('u',up),('l',lo)):   # rows of points come to lie exactly on the lid lines
        s=near&(t>.0)&(t<1.)&(np.abs(Z-c)<.085); P[s,2]=c[s]; Z=P[:,2]
    rim=P[:,1].copy(); inside=near&(t>.0)&(t<1.)&(Z<up-1e-4)&(Z>lo+1e-4)
    R=1.55; c=int(np.argmin(np.where(near,np.hypot(X-ecx,Z-ecz),9))); y0=rim[c]-.06+f.get('eye',0); ball=y0+R-np.sqrt(np.maximum(R*R-(X-ecx)**2-(Z-ecz)**2,.05))
    ball=np.minimum(ball,rim+.12*np.ones(len(P))+.18*np.clip(t,0,1)); 
    du=np.where(near&(Z>=up-1e-4),Z-up,9); dl=np.where(near&(Z<=lo+1e-4),lo-Z,9); wt=ss(-.22,.08,t)*ss(1.24,.94,t)
    P[:,1]-=wt*(du<8)*(.24*np.exp(-(du/.30)**2)-.15*G((du-.55)/.16)); P[:,1]-=wt*(dl<8)*(.15*np.exp(-(dl/.26)**2)-.05*G((dl-.5)/.2)); P[inside,1]=ball[inside]
    put(bm,P); bm.normal_update(); return P
def shape(P,sex,f):
    """the bigger differences between faces, over the finished sculpt: lower face width and length, eyes, nose, mouth"""
    f=person(sex,f); K=L[sex]; P=P.copy(); X=np.abs(P[:,0]); Z=P[:,2]; fr=ss(3.,-2.,P[:,1]); ez=(K['ei'][1]+K['eo'][1])/2; ex=(K['ei'][0]+K['eo'][0])/2; free=ss(150.5,153.5,Z)
    r=f.get('round',0)   # a fuller, rounder chin and jaw: the point of the chin goes back and up, its sides come out
    if r:
        c=np.exp(-((Z-(K['chin']+1.2))/2.3)**2)*fr*free; side=np.exp(-((X-3.6)/1.9)**2); P[:,0]+=np.sign(P[:,0])*.62*r*c*side; tip=np.exp(-(X/1.9)**2)*ss(K['chin']+2.2,K['chin'],Z)*fr*free; P[:,2]+=.45*r*tip; P[:,1]+=.22*r*tip
    low=ss(ez-1,K['mz'],Z); P[:,0]*=1+f.get('wide',0)*low*fr*free
    P[:,2]-=f.get('long',0)*ss(ez-1.5,K['chin']+1,Z)*fr*free
    w=np.exp(-((X-ex)/2.6)**4-((Z-ez)/1.7)**4)*fr; e=f.get('eyes',0); c=np.array([ex,ez+.05]); P[:,0]+=np.sign(P[:,0])*(X-ex)*e*w; P[:,2]+=(Z-ez)*e*1.3*w; P[:,2]+=f.get('tilt',0)*(X-ex)/1.5*w
    w=np.exp(-(X/2.7)**4-((Z-K['nz'])/2.4)**4)*fr*(P[:,1]<-6); P[:,2]-=f.get('nose',0)*w; P[:,0]*=1+f.get('nosew',0)*w
    w=np.exp(-(X/4.4)**4-((Z-K['mz'])/1.5)**4)*fr; P[:,2]+=(Z-K['mz'])*f.get('lips',0)*w; P[:,0]*=1+f.get('mouth',0)*w; P[:,2]+=f.get('smile',0)*w*(np.clip(X/K['mx'],0,1.2)**2-.35)
    return P
def uv2(P):
    th=np.arctan2(P[...,0],-(P[...,1]-1.5)); s=np.abs(th)/math.pi; return .5+.5*np.sign(th)*(1.75*s-.75*s*s),(P[...,2]-141.)/(179.-141.)
def raster(tri_uv,vals):
    """vals: triangles x 3 x channels, drawn into the paint sheet; returns the image and what is covered"""
    im=np.zeros((TH,TW,vals.shape[2]),np.float32); cov=np.zeros((TH,TW),bool)
    q=tri_uv*np.array([TW,TH])-.5; lo=np.floor(q.min(1)).astype(int); hi=np.ceil(q.max(1)).astype(int)
    for i in range(len(q)):
        x0,y0=np.maximum(lo[i],0); x1,y1=np.minimum(hi[i],[TW-1,TH-1])
        if x1<x0 or y1<y0: continue
        a,b,c=q[i]; d=(b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1])
        if abs(d)<1e-9: continue
        gx,gy=np.meshgrid(np.arange(x0,x1+1),np.arange(y0,y1+1)); w1=((gx-a[0])*(c[1]-a[1])-(c[0]-a[0])*(gy-a[1]))/d; w2=((b[0]-a[0])*(gy-a[1])-(gx-a[0])*(b[1]-a[1]))/d
        m=(w1>=-.02)&(w2>=-.02)&(w1+w2<=1.02); yy,xx=gy[m],gx[m]
        im[yy,xx]=(1-w1[m]-w2[m])[:,None]*vals[i,0]+w1[m][:,None]*vals[i,1]+w2[m][:,None]*vals[i,2]; cov[yy,xx]=True
    return im,cov
def blur(a,n):
    for _ in range(n): a=(np.roll(a,1,0)+np.roll(a,-1,0)+2*a)/4; a=(np.roll(a,1,1)+np.roll(a,-1,1)+2*a)/4
    return a
def ao(bm,P,N,n=48,dist=4.):
    t=BVHTree.FromBMesh(bm); rng=np.random.default_rng(3); out=np.zeros(len(P))
    d=rng.normal(size=(n,3)); d/=np.linalg.norm(d,axis=1)[:,None]
    for i,(p,q) in enumerate(zip(P/100,N)):
        o=Vector(p+q*.0006); h=0
        for r in d:
            r=r if r@q>0 else -r; hit=t.ray_cast(o,Vector(r),dist/100)[3]
            if hit is not None: h+=1-.6*hit*100/dist
        out[i]=1-h/n
    return out
def tris(bm):
    bmesh.ops.triangulate(bm,faces=bm.faces); bm.verts.index_update(); return np.array([[l.vert.index for l in f.loops] for f in bm.faces])
def tri_uv(P,F):
    u,v=uv2(P); q=np.stack([u[F],v[F]],2); wrap=(q[:,:,0].max(1)-q[:,:,0].min(1))>.5; s=q[wrap]; s[:,:,0]=np.where(s[:,:,0]<.5,s[:,:,0]+1,s[:,:,0]); q[wrap]=s; return q
def noise(s,seed,amp=1):
    r=np.random.default_rng(seed).normal(size=(TH//s+2,TW//s+2)); yy,xx=np.mgrid[0:TH,0:TW]/s; y=yy.astype(int); x=xx.astype(int); fy=yy-y; fx=xx-x; fy=fy*fy*(3-2*fy); fx=fx*fx*(3-2*fx)
    return amp*((r[y,x]*(1-fx)+r[y,x+1]*fx)*(1-fy)+(r[y+1,x]*(1-fx)+r[y+1,x+1]*fx)*fy)
def paint(bm,sex,bold=0.,fast=False,extras=False):
    """The paint sheets of a head. bold 0: soft painting, 1: flat colour with drawn lines"""
    K=L[sex]; M=sex=='male'; P=co(bm); N=nrm(bm); F=tris(bm); occ=ao(bm,P,N,10 if fast else 48); v=np.concatenate([P,N,occ[:,None]],1); im,cov=raster(tri_uv(P,F),v[F])
    for _ in range(6):   # bleed over the seams
        for ax,s in((0,1),(0,-1),(1,1),(1,-1)):
            r=np.roll(im,s,ax); c=np.roll(cov,s,ax)&~cov; im[c]=r[c]; cov|=c
    p=im[...,:3]; n=im[...,3:6]; o=im[...,6]; X=np.abs(p[...,0]); Y=p[...,1]; Z=np.repeat(141.+38.*(np.arange(TH)[:,None]+.5)/TH,TW,1); fr=ss(3.,-1.,Y); sh=X.shape
    m=np.exp(-(X/4.4)**4-((Z-K['mz'])/1.9)**4)*fr; o=o*(1-m)+blur(o,40)*m   # folded skin around the lips would leave crumbs
    pt=np.stack([X.ravel(),Z.ravel()],1); near=lambda pts:[q.reshape(sh) for q in poly(pt,pts)]
    g=lambda cx,cz,rx,rz:np.exp(-((X-cx)/rx)**2-((Z-cz)/rz)**2)*fr
    (xi,zi),(xo,zo)=K['ei'],K['eo']; ecx,ecz=(xi+xo)/2,(zi+zo)/2; t,up,lo=almond(K,X,Z); eye=(t>0)&(t<1)&(Z<up)&(Z>lo)&(Y<1)
    soft=lambda d,w:ss(w,-w,d)
    light=.74+.30*np.clip(o,0,1)**.8*1.0; light=np.where(eye,1.,light); light=light*(1-bold)+bold*(.93+.09*np.clip(o*1.4-.4,0,1))
    fl=.24*g(4.9,ecz-3.0,2.1,1.3)+.42*g(0,K['nz'],1.5,.9)+.16*g(0,K['chin']+1,1.6,1.)+.22*g(ecx,ecz-.7,2.2,.6)+.35*ss(7.2,8.6,X)*(np.abs(Y-K['ear'][0])<3)*ss(158,160,Z)+.12*g(0,ecz+5,5,1.6)
    fl=fl*(1 if M else 1.1)+np.abs(noise(46,1))*.05
    # form painted in: under the brow, beside the nose, the cheek hollow, under lip and jaw
    d,T=near(curve([(1.95,K['nz']+.5),(2.95,K['nz']-1.2),(3.65,K['mz']-.2)])); s=.55+.45*bold
    light-=s*.20*G(d/(.20+.25*(1-bold)))*fr*(1 if M else .35)
    light-=.20*g(ecx-.4,ecz+1.0,2.0,.5)+.12*g(ecx-.6,ecz-1.1,1.4,.35)+.03*g(5.2,ecz-6.1,1.5,2.0); light-=.16*g(0,K['mz']-1.55,1.5,.28); light+=.07*g(0,ecz-2,.35,2.5)+.06*g(5.5,ecz-2.6,1.3,.6)+.05*g(0,ecz+4.5,3,1.5)
    j=ss(.2,3.5,seam_far(sex,p)); light=light*j+.98*(1-j); fl=fl*j
    # nostrils and the wing crease
    light-=.75*np.exp(-((X-.85)/.42)**2-((Z-(K['nz']-.75))/.30)**2)*ss(-.2,-.55,n[...,2])*fr; d,_=near(curve([(1.55,K['nz']+.75),(2.1,K['nz']+.1),(1.9,K['nz']-.55)])); light-=.22*G(d/.13)*fr
    # lips
    mx=K['mx']*K['mscale']; q=np.clip(X/mx,0,1); uz=K['mz']+(.78 if M else .95)*(1-q**1.6)*(1-.25*G(X/.45)); lz=K['mz']-(.62 if M else .82)*(1-q**2.2); lip=soft(Z-uz,.10)*soft(lz-Z,.12)*soft(X-mx,.1)*fr*(Y<0); part=G((Z-(K['mz']-.02-.10*q+.05*np.cos(q*6)))/.075)*soft(X-mx-.1,.15)*fr
    light-=lip*(.10*(Z>K['mz'])-.05*G((Z-K['mz']+.5)/.2)); light=light*(1-.80*part); 
    # brows: hairs that sweep outwards
    d,T=near(curve(K['brow'])); w=K['bw']*(1.08-.75*T**2.2)*ss(-.02,.08,T); a=noise(5,5)*.5+noise(3,6)*.4; streak=np.sin((Z*1.0-X*.55)*22+a*2)*.5+.5
    brow=soft(d-w*(.88+.30*(streak-.5)*(1-bold)),.05+.05*(1-bold))*fr*(Y<1)
    # hairline and stubble
    y0=K['ear'][0]; az=np.degrees(np.arctan2(X,-(Y-2.))); tp=K['top']
    hz=np.interp(az,[0,18,36,50,62,74,84,92,122,132,145,180],[tp-4.7,tp-4.5,tp-4.1,tp-5.5,tp-8.0,tp-10.2,tp-12.2,tp-12.6,tp-12.4,tp-16.,tp-19.,tp-20.2])+noise(9,8)*.13+noise(24,4)*.16
    hair=ss(-.35,.35,Z-hz)
    burn=soft(np.abs(Y-(y0-2.9))-.75,.2)*ss(162.4,166.2,Z)*soft(Z-167.5,.4)*ss(5.5,6.5,X) if M else 0*X; hair=np.maximum(hair,burn*.9)
    jaw=ss(159.8+np.clip((Y+4)*.35,-1,2.6),158.2+np.clip((Y+4)*.3,-1,2.4),Z)*ss(149.6,151.5,Z)*ss(y0-1.2,y0-2.4,Y); must=np.exp(-((X-1.3)/1.9)**2-((Z-(K['mz']+1.45))/.6)**2)*fr; stub=np.clip(np.maximum(jaw,must)*(1-lip)*(1-.45*g(3.2,K['mz'],1.0,1.6)),0,1)*(.80+.20*noise(3,12)) if M else 0*X
    # the eye: ball, iris, pupil, a glint, and the dark upper lid line
    ix,iz=ecx-.05,ecz+.06; r=np.hypot(X-ix,(Z-iz)); ir=.90 if M else .97; iris=soft(r-ir,.045)*eye; scl=eye*1.
    el=np.where(eye,1-.62*G((up-Z)/.26)-.35*G((t-.02)/.14)-.30*G((t-1)/.16)-.14*G((Z-lo)/.12),1.); el=np.where(iris>.5,el*(1-.72*G((r-ir)/.13))*(.62+.62*ss(iz+.30,iz-.50,Z))*(.88+.12*np.sin(np.arctan2(Z-iz,X-ix)*17+3*noise(4,21))),el); el=np.where(eye,el*(1-.96*soft(r-ir*.42,.05)),el)
    sx=p[...,0]; gl=.85*soft(np.hypot(sx-np.sign(sx)*ix+.21,Z-(iz+.21))-.075,.05)*eye
    lid=np.where((t>-.02)&(t<1.03),G((Z-up-.02)/(.085+.07*np.clip(t,0,1)*(1 if not M else .3)+.03*bold)),0)*(Y<1)*(Z>ecz-.6); low=np.where((t>.25)&(t<1.0),G((Z-lo)/.05),0)*(Y<1)
    if not M: d,_=near([(xo-.25,zo+.12),(xo+.16,zo+.30)]); lid=np.maximum(lid,G(d/.07)*(Y<1))
    crease=np.where((t>.0)&(t<1.1),G((Z-up-.42)/.08),0)*(Y<1); light=np.where(eye,el,light-.24*crease*(.6+.4*bold)); light=light*(1-.90*np.clip(lid,0,1))*(1-.40*low)
    ob=np.clip(light,0,1.25)/1.25
    if bold:   # a clear step of shadow down the planes that turn away
        ob-=bold*.0
    A1=np.stack([np.clip(np.maximum(hair,brow),0,1),iris,np.clip(scl-iris,0,1),lip],-1); A2=np.stack([ob,np.clip(fl,0,1),np.clip(stub,0,1),gl],-1)
    if extras: return A1.astype(np.float32),A2.astype(np.float32),dict(p=p,X=X,Y=Y,Z=Z,sx=p[...,0],fr=fr,eye=eye,K=K,ec=(ecx,ecz))
    return A1.astype(np.float32),A2.astype(np.float32),cov
def stroke(d,w,soft=.035): return ss(w+soft,w-soft,d)
def face_marks(E):
    """Tattoos (8) and scars (4) for the face, each a sheet from 0 to 1, laid over the skin only."""
    K=E['K']; x,Z,X,Y=E['sx'],E['Z'],E['X'],E['Y']; ex,ez=E['ec']; sh=x.shape; fr=E['fr']>.02; pt=np.stack([x.ravel(),Z.ravel()],1); pa=np.stack([X.ravel(),Z.ravel()],1)
    line=lambda pts,w,both=True,taper=True:(lambda dt:stroke(dt[0].reshape(sh),w*(1-.75*np.abs(dt[1].reshape(sh)*2-1)**2.5 if taper else 1)))(poly(pa if both else pt,curve(pts) if len(pts)>2 else pts))*fr
    dot=lambda cx,cz,r,both=True:stroke(np.hypot((X if both else x)-cx,Z-cz),r)*fr; U=lambda *a:np.maximum.reduce(a); m,n,c,b=K['mz'],K['nz'],K['chin'],K['brow'][2][1]
    edge=.10*noise(6,31)
    T=[ # 1 war band across the eyes  2 twin claws down one cheek  3 chin and lip lines  4 brow dots and crescents
       ss(-.12,.12,1.15-np.abs(Z-ez-.05)-.09*X+edge)*ss(8.6,7.6,X)*fr,
       U(*[line([(3.0+.95*i,ez+3.6-.25*i),(3.35+.9*i,ez-.2),(3.0+.7*i,ez-4.4+.5*i)],.21,False) for i in range(3)]),
       U(line([(0,m-1.15),(0,c+.1)],.17),line([(.75,m-1.2),(.62,c+.2)],.15),line([(1.5,m-1.3),(1.2,c+.45)],.13),line([(0,m+1.0),(0,n-1.15)],.13)),
       U(dot(0,b+1.0,.20),*[dot(.85+.78*i,b+1.15+.10*i-.045*i*i,.15) for i in range(6)],line([(5.9,ez-.9),(5.2,ez-1.9),(3.9,ez-2.2)],.17),line([(6.6,ez-1.2),(5.6,ez-2.6),(3.9,ez-2.9)],.12)),
       # 5 a rune under one eye  6 curls over half the face  7 four-pointed star on the forehead  8 woven jaw
       U(line([(4.2,ez-1.4),(4.2,ez-4.0)],.13,False,False),line([(4.2,ez-1.5),(5.1,ez-2.2)],.12,False,False),line([(5.1,ez-2.2),(4.2,ez-2.9)],.12,False,False),line([(4.2,ez-3.3),(3.4,ez-2.7)],.12,False,False)),
       U(line([(.6,b+4.4),(3.4,b+4.0),(5.2,b+2.4),(4.2,b+1.1),(3.0,b+1.7),(3.5,b+2.6)],.24,False),line([(6.5,b+1.5),(7.0,ez-.5),(6.0,ez-2.6),(4.3,ez-3.0),(3.9,ez-4.2),(4.8,ez-4.7),(5.3,ez-4.0)],.24,False),line([(6.9,ez-3.4),(6.1,m+.2),(4.4,m-1.6),(2.4,m-2.6)],.22,False),line([(6.4,m+1.3),(5.4,m+.9),(5.0,m+1.6)],.14,False)),
       (lambda dx,dz:U(stroke(np.sqrt(np.abs(dx)/1.25)+np.sqrt(np.abs(dz)/1.75)-1,0,.05),stroke(np.abs(np.hypot(dx,dz)-1.25),.06)))(x,Z-(b+2.7))*fr,
       (lambda t,d:stroke(np.abs(d-.36*np.sin(t*9)),.10)*(t>.02)+stroke(np.abs(d+.36*np.sin(t*9)),.10)*(t>.02)+stroke(np.abs(np.abs(d)-.78),.055))(Y*.35+9,Z-np.interp(Y,[-9.5,-7,-2,2],[c+.8,c+1.1,c+2.0,c+4.6]))*(Y<1.2)*(Z>150)]
    S=[line([(4.9,b+2.0),(4.4,ez+1.2),(4.55,ez-1.2),(4.1,ez-3.0)],.15,False),line([(-6.2,ez-1.8),(-4.4,ez-3.3),(-2.6,m+1.5)],.16,False),
       U(*[line([(-1.4+1.35*i,b+2.4-.2*i),(.2+1.25*i,ez-1.0-.3*i),(1.7+1.1*i,m+2.6-.4*i)],.13,False) for i in range(3)]),U(line([(1.3,m+1.6),(1.7,m),(1.4,m-2.6)],.13,False),line([(-1.7,n+2.7),(0,n+2.4),(1.7,n+2.9)],.11,False))]
    ok=~E['eye']; return [np.clip(t,0,1)*ok for t in T],[np.clip(t,0,1)*ok for t in S]
# ---- the bare body ----
BW=2048
def arm_axis(x,J):
    """middle of the arm at a distance x from the middle of the body: y and z"""
    q=[J['LeftArm'],J['LeftForeArm'],J['LeftHand'],J['LeftHandMiddle1'],J['LeftHandMiddle3']]; q=np.array(q)*100; q[3,1]=q[4,1]=6.6; return np.interp(x,q[:,0],q[:,1]),np.interp(x,q[:,0],q[:,2])
def chart(C,J):
    """which part of the sheet a face belongs to: 0 left arm, 1 right arm, 2 trunk, 3 left leg, 4 right leg"""
    x,y,z=C.T; a=J['LeftArm'][0]*100-1.2; hip=J['LeftUpLeg'][2]*100-3; return np.where((np.abs(x)>a)&(z>120),np.where(x>0,0,1),np.where(z<hip,np.where(x>0,3,4),2))
def body_uv(P,k,J):
    x,y,z=P[...,0],P[...,1],P[...,2]; X=np.abs(x); ay,az=arm_axis(X,J); s=J['LeftArm'][0]*100-7; e=J['LeftHandMiddle3'][0]*100+4
    ta=np.arctan2(y-ay,z-az)/(2*math.pi)+.5   # 0.5 is the top of the arm in the T pose
    top=J['Neck'][2]*100+6; tt=np.arctan2(x,-(y-4.))/(2*math.pi)+.5
    hip=J['LeftUpLeg'][2]*100+9; c=(J['LeftUpLeg'][0]*100,J['LeftLeg'][0]*100); lx=np.interp(z,[J['LeftLeg'][2]*100,J['LeftUpLeg'][2]*100],[c[1],c[0]]); ly=np.interp(z,[8,J['LeftLeg'][2]*100,J['LeftUpLeg'][2]*100],[2.,1.2,2.5]); tl=np.arctan2(np.where(k==3,x-lx,-x-lx),-(y-ly))/(2*math.pi)+.5
    m=lambda t:.01+.98*t; u=np.where(k<2,(X-s)/(e-s),np.where(k==2,m(tt),np.where(k==3,.5*m(tl),.5+.5*m(tl)))); v=np.where(k==0,.25*m(ta),np.where(k==1,.25+.25*m(ta),np.where(k==2,.5+.25*np.clip((z-(hip-14))/(top-hip+14),0,1),.75+.25*np.clip(z/hip,0,1))))
    return u,v
def body_tri_uv(P,F,k,J):
    """per triangle, closed over the seams"""
    u,v=body_uv(P[F],np.repeat(k[:,None],3,1),J); r=np.stack([u,v],2)
    for i,ax,per in((0,1,.245),(1,1,.245),(2,0,.98),(3,0,.49),(4,0,.49)):
        q=r[k==i]; w=q[:,:,ax]; far=(w.max(1)-w.min(1))>per*.5; h=w.max(1)[:,None]; q[:,:,ax]=np.where(far[:,None]&(w<h-per*.5),w+per,w); mid=q[:,:,ax].mean(1); lim={0:.2475,1:.4975,2:.99,3:.495,4:.995}[i]; q[:,:,ax]-=np.where(mid>lim,per,0)[:,None]; r[k==i]=q
    return r
def compose(A1,A2,skin,hair,eyes,stub=.35):
    """What the shader does with the sheets, for previews. Linear colours."""
    skin,hair,eyes=(np.array(c,float) for c in(skin,hair,eyes)); c=np.broadcast_to(skin,A1.shape[:2]+(3,)).copy(); mix=lambda a,b,w:a+(b-a)*w[...,None]
    c=mix(c,c*[1.08,.70,.62],A2[...,1]); c=mix(c,skin*[.80,.42,.40],A1[...,3]*.75); c=mix(c,hair*.8+skin*.10,A2[...,2]*stub); c=mix(c,hair,A1[...,0]); c=mix(c,np.array([.46,.42,.385]),A1[...,2]); c=mix(c,eyes,A1[...,1]); c=c*(A2[...,:1]*1.25); return mix(c,np.array([1,1,1.]),A2[...,3])
def finish(o,bm,F,count):
    """uv2 layer, then fewer triangles"""
    ul=bm.loops.layers.uv.new('Paint') if 'Paint' not in bm.loops.layers.uv else bm.loops.layers.uv['Paint']; q=tri_uv(co(bm),F); bm.faces.ensure_lookup_table()
    for f,t in zip(bm.faces,q):
        for l,u in zip(f.loops,t): l[ul].uv=(u[0]+2,u[1])   # +2 tells the shader these are painted
    bm.to_mesh(o.data)
def around(d,r): return np.exp(-(d/r)**2)
def muscle(P,N,sex,J):
    """how far the bare body swells (+) or is grooved (-) at each point, in centimetres"""
    M=sex=='male'; X=np.abs(P[...,0]); Y=P[...,1]; Z=P[...,2]; f=ss(-.05,-.45,N[...,1]); b=ss(.05,.45,N[...,1]); sh=X.shape; H=np.zeros(sh); pt=np.stack([X.ravel(),Z.ravel()],1)
    zs=J['LeftArm'][2]*100; o=zs-137.9; k=1. if M else .38; kz=1. if M else .98
    g=lambda cx,cz,rx,rz,a=0.:(lambda dx,dz:np.exp(-((dx*math.cos(a)+dz*math.sin(a))/rx)**2-((-dx*math.sin(a)+dz*math.cos(a))/rz)**2))(X-cx,Z-cz*kz-o*(cz>95))
    l=lambda pts,w:around(poly(pt,curve([(x,z*kz+o*(z>95)) for x,z in pts]) if len(pts)>2 else [(x,z*kz+o*(z>95)) for x,z in pts])[0].reshape(sh),w); tr=(X<19)
    if M: H+=tr*f*(.75*g(7.3,128.5,5.2,4.2,-.25)-.55*l([(1.2,124.2),(6,122.6),(11.5,125.8)],.9)-.45*l([(0,134),(0,122)],.8)+.36*(g(3,118.3,2.2,1.9)+g(3,113.6,2.2,1.9)+g(3,108.4,2.2,2.3))-.35*l([(0,122),(0,104)],.6)-.30*l([(7.4,121),(7.2,113),(9.6,103.5)],.9)+.22*(g(10.5,119.5,1.6,.9,.5)+g(11.2,116.6,1.6,.9,.5)))
    else: H+=tr*f*(-.14*l([(0,117),(0,104)],.7)-.14*l([(6.5,115),(6.8,104)],1.))
    H+=tr*(f*(.38*l([(2.0,138.6),(8,140.0),(14,140.6)],.8)-.32*l([(3.,136.4),(8,137.4),(13,137.8)],1.1))+b*k*(-.75*l([(0,138),(0,102)],1.1)+.50*l([(5.6,136),(6.4,128),(9.5,125)],1.3)+.55*g(11,121,3.4,6)+.42*g(3.3,109,2.1,7)))
    arm=ss(17.5,21,X)*(Z>115)
    if np.any(arm>0):
        ay,az=arm_axis(X,J); s=J['LeftForeArm'][0]*100/45.7; nz=N[...,2]; ny=N[...,1]; c=lambda x0,r:around(X/s-x0,r)
        H+=arm*k*(.55*c(23,5)*ss(-.2,.8,nz)-.28*c(29.5,1.5)*ss(-.4,.4,nz)+.75*c(35.5,5)*ss(.1,-.8,ny)+.60*c(35,6)*ss(.1,.8,ny)-.25*c(45.7,2)+.55*c(51.5,5)*(1-.3*ny)-.12*c(66,5))
    leg=(Z<97)*(X<20)
    if np.any(leg): 
        H+=leg*k*(f*(.70*g(10,70,3.6,9)+.45*g(6.2,57.5,2,3.4)+.40*g(12.6,59,1.8,4)-.35*l([(8.2,72),(9.2,57)],1.0)+.42*g(9.6,51,2.2,2.3)-.28*g(9.6,46.6,2.4,1.)+.22*l([(9.4,43),(9.4,22)],1.0))+b*(.75*g(7.6,37.5,2.4,6)+.62*g(11.6,38.5,2.2,5.6)-.35*l([(9.6,42),(9.6,31)],.8)+.4*g(9.5,68,4,9)))
    return H
def linen(p,sex):
    """how far (cm) inside the underclothes a place is: men's shorts, women's band and briefs"""
    X=np.abs(p[...,0]); y,z=p[...,1],p[...,2]
    if sex=='male': return np.where(X<26,np.minimum(100.3-z,z-77.6),-9.)
    briefs=np.minimum(101.4-.4*around(X,4.)-z,(z-np.interp(X,[0,2,6,10,14,18],[80,81,86,91.4,95,96.5]))*.7)
    back=ss(3.,8.,y); band=np.minimum(np.interp(X,[0,3,6,10,13,16],[132.6,133.2,134,133.4,132,131.6])*(1-back)+131.6*back-z,z-np.interp(X,[0,4,8,12,15],[124.2,123.7,123.9,125.6,126.6])*(1-back)-126.6*back)
    return np.where(X<20,np.maximum(briefs,band),-9.)
def body_paint(bm,sex,J,k=None):
    """light, blush and nails for everything bare; also returns the map of positions for the tattoos"""
    global TW,TH; P=co(bm); N=nrm(bm); F=tris(bm); occ=ao(bm,P,N,24,7.); ch=chart(P[F].mean(1),J); keep=(TW,TH); TW=TH=BW//2
    try: im,cov=raster(body_tri_uv(P,F,ch,J),np.concatenate([P,N,occ[:,None]],1)[F])
    finally: TW,TH=keep
    for _ in range(8):
        for ax,s in((0,1),(0,-1),(1,1),(1,-1)): r=np.roll(im,s,ax); c=np.roll(cov,s,ax)&~cov; im[c]=r[c]; cov|=c
    p=im[...,:3]; n=im[...,3:6]; o=im[...,6]; H=muscle(p,n,sex,J); x=p[...,0]; X=np.abs(x); Z=p[...,2]
    h=p*0; li=.80+.22*np.clip(o,0,1)**.8+np.clip(H,-.6,.7)*np.where(H<0,.36,.13); li-=.05*ss(.2,.9,-n[...,2])
    hand=X>J['LeftHand'][0]*100-1; fl=np.zeros_like(li)
    for k_ in('LeftHandIndex','LeftHandMiddle','LeftHandRing','LeftHandPinky','LeftHandThumb'):
        a,b_,c=(np.array(J[k_+str(i)])*100 for i in(1,2,3)); tip=c+(c-b_)*.80; q=np.stack([X,p[...,1],Z],-1); up=ss(.1,.6,n[...,2])
        for j,w in((a,.55),(b_,.5),(c,.35)): d=np.linalg.norm((q-j)*np.array([1,1,.5]),axis=-1); fl+=w*around(d,1.1)*up; li-=.10*around(d,.35)*up*hand
        d=np.linalg.norm((q-tip)/np.array([.72,.50,1.6]),axis=-1); nail=ss(1.05,.85,d)*ss(.2,.5,n[...,2]); li+=.12*nail-.26*around(d-1.,.14)*ss(.2,.5,n[...,2]); fl+=.25*nail
    fl+=.38*around(X-J['LeftForeArm'][0]*100,3.)*(Z>115)*ss(-.2,.6,n[...,1])+.35*around(np.hypot(X-9.6,Z-50),3.6)*ss(0,-.5,n[...,1])+.35*ss(4,0,Z)+.30*around(np.hypot((X-9.6),Z-3),4)*ss(-10,-15,p[...,1])
    fl+=.22*np.exp(-((X-13)/5)**2-((Z-J['LeftArm'][2]*100-1)/4)**2)*(X<22)
    if sex=='male':
        z0=J['LeftArm'][2]*100-137.9; d=np.hypot(X-8.6,Z-125.8-z0); nip=ss(1.15,.75,d)*ss(0,-.4,n[...,1])*(X<20); li-=.20*nip; fl+=.65*nip; d=np.hypot(X/.55,(Z-109.8-z0)/.75); li-=.5*ss(1.2,.5,d)*ss(0,-.4,n[...,1])
    j=ss(.2,3.5,seam_far(sex,p)); li=li*j+.98*(1-j); fl*=j
    d=linen(p,sex); on=ss(-.15,.15,d); fl*=1-on; li=li*(1-on)+on*(.86+.5*(li-.95)+.05*np.sin(x*2.1+Z*.35)*ss(0,3,d)-.20*around(d-.9,.16)); li-=.22*around(d+.25,.35)*(1-on)   # a stitched hem, and its shadow
    A=np.stack([np.clip(li,0,1.25)/1.25,np.clip(fl,0,1),on,np.ones_like(li)],-1).astype(np.float32); return A,dict(p=p,n=n,cov=cov)
def body_marks(E,J):
    """Tattoos (8) for arms, chest and back"""
    p,n=E['p'],E['n']; x,y,z=p[...,0],p[...,1],p[...,2]; X=np.abs(x); sh=x.shape; ay,az=arm_axis(X,J); t=np.arctan2(y-ay,z-az); arm=ss(19,21,X)*(z>115); f=ss(-.05,-.3,n[...,1])*(X<20)*(z>98); b=ss(.05,.3,n[...,1])*(X<20)*(z>98)
    pt=np.stack([x.ravel(),z.ravel()],1); pa=np.stack([X.ravel(),z.ravel()],1); U=lambda *a:np.maximum.reduce(a)
    line=lambda pts,w,both=True,taper=True:(lambda d:stroke(d[0].reshape(sh),w*(1-.8*np.abs(d[1].reshape(sh)*2-1)**2.2 if taper else 1),.10))(poly(pa if both else pt,curve(pts) if len(pts)>2 else pts))
    saw=lambda k,ph=0:np.abs(((t*k/(2*math.pi)+ph)%1)*2-1); band=lambda c,w:stroke(np.abs(X-c),w,.12)*arm
    star=lambda cx,cz,r:stroke(np.sqrt(np.abs(x-cx)/r)+np.sqrt(np.abs(z-cz)/(r*1.35))-1,0,.05); wig=X+.7*np.sin(t*2+X*.35)
    rune=lambda cz,k:(lambda q:U(*[line([(a,cz+c),(d,cz+e)],.26,False,False) for a,c,d,e in q]))([[(0,-1.7,0,1.7),(0,1.6,1.5,.5),(1.5,.5,0,-.4)],[(-.9,-1.7,-.9,1.7),(.9,-1.7,.9,1.7),(-.9,.8,.9,-.8)],[(0,-1.7,0,1.7),(-1.3,1.2,0,.2),(1.3,1.2,0,.2)],[(-.9,1.7,.9,0),(.9,0,-.9,-1.7)],[(0,-1.7,0,1.7),(0,1.7,1.3,.8),(0,-1.7,-1.3,-.8)]][k%5])
    T=[U(band(30.5,1.1),band(27.9,.28),band(33.1,.28),arm*ss(-.1,.1,.9*saw(9)-np.abs(X-35.2)/1.5)*(X>33.4),arm*ss(-.1,.1,.9*saw(9)-np.abs(X-25.9)/1.5)*(X<27.6)),
       ss(-.06,.06,saw(4,X*.028)-.42-.35*np.abs(np.sin(X*.19))+.25*ss(56,68,X)*0)*arm*ss(66,62,X)*(x>0)*ss(20,24,X+3*saw(5)),
       U(*[stroke(np.abs(((t+s*X*.36)/(2*math.pi)+.5)%1-.5)*2*math.pi*3.9,.62*ss(43,48,X)*ss(69,63,X)+.02,.10)*(X>43)*(X<69) for s in(1,-1)])*arm,
       U(*[line([(1.3,136-1.9*i),(6.5,139.5-2.3*i),(12.5-.7*i,141.3-3.4*i),(16.2-1.4*i,137.6-3.9*i)],.62-.05*i) for i in range(5)])*f,
       U(star(0,136.5,4.9)*(1-stroke(np.hypot(x,z-136.5),.85)),stroke(np.abs(np.hypot(x,z-136.5)-3.9),.20),stroke(np.hypot(x,z-136.5),.40))*f,
       U(*[rune(136-5.*i,i) for i in range(7)],line([(2.6,138),(2.6,103)],.18,True,False))*b,
       U(*[line([(13.5-3.2*i,134.5),(7.5-3.0*i,124),(-1.5-2.4*i,112)],.62,False) for i in range(3)])*f,
       U(*[ss(-.12,.12,(1-np.abs(((X/3.1)%1)*2-1))*3.2-(np.interp(X,[0,6,12,18],[134.5,136.4,137.8,138.5])-z))*(z<np.interp(X,[0,6,12,18],[134.5,136.4,137.8,138.5]))*(X<18.5)],line([(0,135.4),(6,137.3),(12,138.7),(18,139.4)],.24,True,False),line([(0,130),(6,131.8),(12,133.2),(18,134)],.20,True,False))*np.maximum(f,b)]
    T[7]=U(T[7],T[0]*.999*(X<34)); return [np.clip(q,0,1) for q in T]
