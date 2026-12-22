"""Models the Militia armour, after the design in militia_armor.blend, directly on Polytope's male and female bodies.
Every strap, belt and trim is laid on the surface under it, so nothing cuts in and out. It does not read the .blend:
change the shapes here. First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_militia.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/militia
militia_uv.json names one plain spot on Polytope's texture per colour channel, so item colours work."""
import bpy,bmesh,sys,json,math
import numpy as np
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
MAIN,EDGE,LINEN,HIDE,DARK,HOSE,STEEL='cloth2','cloth1','cloth3','leather1','leather2','leather3','metal2'
class Shape:
    def __init__(s): s.v=[];s.f=[];s.c=[];s.w=[]
    def add(s,pts,faces,cols,weights):
        n=len(s.v); s.v+=[tuple(p) for p in pts]; s.f+=[tuple(i+n for i in f) for f in faces]; s.c+=cols if isinstance(cols,list) else [cols]*len(faces)
        s.w+=weights if isinstance(weights,list) else [weights(p) for p in pts] if callable(weights) else [weights]*len(pts)
    def grid(s,G,col,w,closed=False,flip=False):
        """G: rows of points, a row runs round the shape. col: name or f(row,column)."""
        G=np.asarray(G); a,b=G.shape[:2]; F=[];C=[]
        for i in range(a-1):
            for j in range(b if closed else b-1):
                k=(j+1)%b; q=(i*b+j,i*b+k,(i+1)*b+k,(i+1)*b+j); F.append(q[::-1] if flip else q); C.append(col(i,j) if callable(col) else col)
        s.add(G.reshape(-1,3),F,C,w)
    def sweep(s,path,side,up,prof,col,w,closed=False,caps=True):
        """A cross-section (across, out) carried along a path."""
        G=[[p+a*x+u*y for x,y in prof] for p,a,u in zip(path,side,up)]
        if closed: G.append(G[0])
        n=len(s.v); s.grid(G,col,w,True)
        if caps and not closed:
            b=len(prof); c=col if isinstance(col,str) else col(0,0); s.f+=[tuple(n+i for i in range(b))[::-1],tuple(n+(len(G)-1)*b+i for i in range(b))]; s.c+=[c,c]
def unit(v): v=np.asarray(v,float); return v/max(np.linalg.norm(v),1e-9)
def flat(w,t,b=.0025): return[(-w/2,-.004),(-w/2,t-b),(-w/2+b,t),(w/2-b,t),(w/2,t-b),(w/2,-.004)][::-1]
def run(sex):
    bpy.ops.wm.read_factory_settings(use_empty=True); base={}; rig=None
    for p in['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01','naked_body_01','naked_legs_01']:
        a=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{PT}/{sex}_{p}.glb'); bpy.context.view_layer.update()
        for o in[o for o in bpy.data.objects if o not in a]:
            if o.type=='MESH' and len(o.vertex_groups):
                me=o.data; co=np.array([o.matrix_world@v.co for v in me.vertices]); kd=KDTree(len(co));[kd.insert(c,i) for i,c in enumerate(co)];kd.balance()
                nm=[g.name for g in o.vertex_groups]; W=[{nm[g.group]:g.weight for g in v.groups if g.weight>.001} for v in me.vertices]
                base[p]=dict(co=co,kd=kd,W=W,ob=o,bvh=BVHTree.FromPolygons(co.tolist(),[tuple(q.vertices) for q in me.polygons]),polys=[tuple(q.vertices) for q in me.polygons])
            elif o.type=='ARMATURE' and rig is None: rig=o
    J={b.name[3:]:np.array(rig.matrix_world@b.head_local) for b in rig.data.bones if b.name.startswith('PT_')}
    def near(part,k=8):
        def f(c):
            r={}
            for _,i,d in base[part]['kd'].find_n(Vector(c),k):
                w=1/(d+.012)
                for b,x in base[part]['W'][i].items(): r[b]=r.get(b,0)+w*x
            r=dict(sorted(r.items(),key=lambda t:-t[1])[:4]); s=sum(r.values()); return{b:x/s for b,x in r.items()}
        return f
    def at(w,c): z=w(c); return lambda p:z
    S={k:Shape() for k in('body','shoulders','bracers','gloves','legs','boots','helmet')}
    # ---- torso: the body's outline with the arms cut off, sampled round a central line
    T=base['cloth_00_body']; cut=abs(J['LeftArm'][0])+.012
    bm=bmesh.new()
    vs=[bm.verts.new(c) for c in T['co']]
    for q in T['polys']:
        try: bm.faces.new([vs[i] for i in q])
        except ValueError: pass
    for s in(1,-1):
        bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(s*cut,0,0),plane_no=(s,0,0),clear_outer=True)
    tb=BVHTree.FromBMesh(bm); topz=1.60
    zs=np.linspace(.80,1.52,60); cy=[]
    for z in zs:
        h=[tb.ray_cast(Vector((.015,.03+s*.6,z)),Vector((0,-s,0)))[0] for s in(1,-1)]; cy.append((h[0].y+h[1].y)/2 if h[0] and h[1] else np.nan)
    cy=np.array(cy); ok=~np.isnan(cy); cy=np.interp(zs,zs[ok],cy[ok]); cy=np.convolve(np.pad(cy,4,'edge'),np.ones(9)/9,'valid'); C=lambda z: np.interp(z,zs,cy)
    N=72; th=np.linspace(0,2*np.pi,N,endpoint=False)-np.pi/2     # column 0 is the middle of the chest
    neck=np.array([J['Head'][0],J['Head'][1]]); zneck=J['Head'][2]; zsh=J['LeftArm'][2]
    zz=np.concatenate([np.linspace(.915,1.30,19),np.linspace(1.30,zsh+.045,12)[1:]])
    R=np.zeros((len(zz),N))
    for i,z in enumerate(zz):
        for j,t in enumerate(th):
            d=(math.cos(t),math.sin(t),0); h=tb.ray_cast(Vector((d[0]*.7,C(z)+d[1]*.7,z)),Vector((-d[0],-d[1],0)))[0]
            r=math.hypot(h.x,h.y-C(z)) if h else np.nan
            lim=cut/max(abs(d[0]),1e-6)
            R[i,j]=min(r,lim) if h and r>.05 else (min(lim,.2) if z<1.4 else np.nan)
    for i in range(len(zz)):
        k=~np.isnan(R[i]); R[i]=np.interp(np.arange(N),np.arange(N)[k],R[i][k],period=N) if k.sum()>8 else R[i-1]*.93
    def soft(R,n,edge=True):
        for _ in range(n):
            R=(np.roll(R,1,1)+np.roll(R,-1,1)+2*R)/4
            P=np.pad(R,((1,1),(0,0)),'edge'); R=(P[:-2]+P[2:]+2*P[1:-1])/4
        return R
    R0=R.copy(); R=np.maximum(soft(R,5),soft(np.maximum(R0,soft(R,5)),2)-.002)+.013
    # quilting: rounded channels with a seam between them, fading out at the collar
    ch=np.abs(np.sin((th+np.pi/2)*9)); quilt=(ch**.6-1)*.008
    pt=lambda z,t,r: np.array([math.cos(t)*r,C(z)+math.sin(t)*r,z])
    rows=[[pt(z,t,R[i,j]+quilt[j]*np.clip((zsh+.05-z)/.12,.35,1)) for j,t in enumerate(th)] for i,z in enumerate(zz)]
    # up over the shoulders to the neck and a standing collar
    last=np.array(rows[-1]); hd=base['naked_body_01']['co']; hh=base['head_01']['co']; nk=np.concatenate([hh[(hh[:,2]<hh[:,2].min()+.07)]]); nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2+.007
    zc=max(last[:,2].max()+.022,nk[:,2].min()+.028)
    ring=lambda k,z: np.array([[nc[0]+math.cos(t)*nr[0]*k,nc[1]+math.sin(t)*nr[1]*k,z] for t in th])
    c0=ring(1.10,zc)
    for f in(.22,.45,.68,.87): 
        q=last*(1-f)+c0*f; q[:,2]=last[:,2]+(zc-last[:,2])*(f**1.25); rows.append(q)
    rows+=[c0,ring(1.08,zc+.022),ring(1.10,zc+.040),ring(1.03,zc+.041),ring(.96,zc+.02)]
    A=np.array(rows); a0=len(zz)-9; a1=len(rows)-4   # one even slope from chest to collar
    for _ in range(14):
        B_=A.copy(); B_[a0:a1]=(A[a0-1:a1-1]+2*A[a0:a1]+A[a0+1:a1+1])/4; A=B_
    rows=list(A)
    n=len(rows); hem=np.array(rows[0]); inn=lambda q,k,dz: np.stack([q[:,0]*k,(q[:,1]-C(.92))*k+C(.92),q[:,2]+dz],1)
    rows=[inn(hem,.94,.012),inn(hem,.985,-.004),inn(hem,1.0,-.002)]+rows
    wT=near('cloth_00_body')
    def vestcol(i,j): return EDGE if i<4 or i>=n+3-5 else MAIN
    S['body'].grid(rows,vestcol,wT,True)
    V=np.array(rows); vb=BVHTree.FromPolygons(V.reshape(-1,3).tolist(),[(i*N+j,i*N+(j+1)%N,(i+1)*N+(j+1)%N,(i+1)*N+j) for i in range(len(rows)-1) for j in range(N)])
    def out(o,d,start=.6):
        h=vb.ray_cast(Vector(np.asarray(o)+np.asarray(d)*start),Vector(-np.asarray(d)))[0]; return np.array(h) if h else None
    # belt
    zb=.985
    def hoop(z,seg,off,bvh=None):
        P=[]
        for t in np.linspace(0,2*np.pi,seg,endpoint=False)-np.pi/2:
            d=np.array([math.cos(t),math.sin(t),0]); P.append(np.linalg.norm(out((0,C(z),z),d)-np.array([0,C(z),z])))
        P=np.array(P); P=np.maximum(P,(np.roll(P,1)+np.roll(P,-1))/2); P=(np.roll(P,1)+2*P+np.roll(P,-1))/4+off
        t=np.linspace(0,2*np.pi,seg,endpoint=False)-np.pi/2; return np.array([[math.cos(a)*r,C(z)+math.sin(a)*r,z] for a,r in zip(t,P)]),np.array([[math.cos(a),math.sin(a),0] for a in t])
    bp,bn=hoop(zb,56,.004); up=np.tile([0,0,1.],(56,1)); S['body'].sweep(bp,up,bn,flat(.044,.010),HIDE,wT,True)
    front=bp[0]+np.array([0,-.010,0])
    def buckle(sh,c,a,b,nrm,w,h,r,col,wt):
        """a rounded square frame with a pin"""
        P=[];A=[];U=[]
        for t in np.linspace(0,2*np.pi,20,endpoint=False):
            e=np.array([math.copysign(abs(math.cos(t))**.5,math.cos(t))*w/2,math.copysign(abs(math.sin(t))**.5,math.sin(t))*h/2]); P.append(c+a*e[0]+b*e[1]); A.append(unit(a*e[0]+b*e[1])); U.append(nrm)
        sh.sweep(P,A,U,[(r*math.cos(x),r*math.sin(x)) for x in np.linspace(0,2*np.pi,6,endpoint=False)],col,wt,True)
        sh.sweep([c-a*w/2,c+a*w/2],[b,b],[nrm,nrm],[(r*.7*math.cos(x),r*.7*math.sin(x)+r*.4) for x in np.linspace(0,2*np.pi,5,endpoint=False)],col,wt)
    X,Y,Z=np.eye(3); buckle(S['body'],front+[0,-.002,0],X,Z,-Y,.056,.060,.0045,STEEL,at(wT,front))
    # the belt's loose end hangs beside the buckle
    P=[]; 
    for k,z in enumerate(np.linspace(zb-.005,zb-.135,7)):
        q=out((0,C(max(z,.925)),max(z,.925)),unit([.30,-1,0])); P.append(np.array([q[0]+.004*k,q[1]-.011-(.002*k if z<.925 else 0),z]))
    S['body'].sweep(P,[X]*7,[unit([.3,-1,0])]*7,flat(.030,.006),HIDE,at(wT,P[1]))
    # harness: a strap over each shoulder, belt to belt
    for s in(1,-1):
        P=[]; x0=s*.092; zt=zsh-.05
        rays=[((-Y),z) for z in np.linspace(zb+.004,zt,20)]+[(np.array([0,-math.cos(a),math.sin(a)]),zt) for a in np.radians(np.linspace(8,172,22))]+[(Y,z) for z in np.linspace(zt,zb+.004,20)]
        for d,z in rays:
            x=x0+s*.016*max(d[2],0); h=vb.ray_cast(Vector((x,C(z)+d[1]*.6,z+d[2]*.6)),Vector(-d))[0]
            if h: P.append(np.array(h))
        P=np.array(P)
        for _ in range(8): Q=P.copy(); Q[1:-1]=(P[:-2]+2*P[1:-1]+P[2:])/4; P=Q
        tg=np.gradient(P,axis=0); nr_=[]
        for p,t in zip(P,tg):
            loc,nn,_,_=vb.find_nearest(Vector(p)); nn=np.array(nn); nn=nn if nn@(p-np.array([0,C(p[2]),1.2]))>0 else -nn; t=unit(t); nr_.append(unit(nn-t*(nn@t)))
        nr_=np.array(nr_)
        for _ in range(14): nr_[1:-1]=(nr_[:-2]+2*nr_[1:-1]+nr_[2:])/4
        nr_=np.array([unit(q) for q in nr_]); sd=np.array([unit(np.cross(a,b)) for a,b in zip(nr_,tg)])
        lift=[]
        for p,a,b in zip(P,sd,nr_):   # high enough to clear the quilting right across its width
            m=0
            for x in(-.018,-.009,0,.009,.018):
                h=vb.ray_cast(Vector(p+a*x+b*.05),Vector(-b))[0]
                if h: m=max(m,(np.array(h)-p-a*x)@b)
            lift.append(m)
        lift=np.convolve(np.pad(np.array(lift),2,'edge'),np.ones(5)/5,'valid'); P=P+nr_*lift[:,None]
        S['body'].sweep(P,sd,nr_,flat(.036,.007),HIDE,wT)
        i=int(np.argmin(abs(P[:len(P)//2,2]-1.27))); buckle(S['body'],P[i]+nr_[i]*.009,sd[i],unit(tg[i]),nr_[i],.050,.040,.0038,STEEL,at(wT,P[i]))
    # pouch on the right hip
    def box(sh,c,a,b,nrm,w,h,d,col,wt,r=.012):
        rows=[]
        for y,k in((-.001,1.),(d*.55,1.04),(d*.85,1.),(d,.86)):
            row=[]
            for t in np.linspace(0,2*np.pi,24,endpoint=False):
                e=(math.copysign(abs(math.cos(t))**.35,math.cos(t))*w/2*k,math.copysign(abs(math.sin(t))**.35,math.sin(t))*h/2*k); row.append(c+a*e[0]+b*e[1]+nrm*y)
            rows.append(row)
        n0=len(sh.v); sh.grid(rows,col,wt,True); sh.f.append(tuple(n0+3*24+i for i in range(24))); sh.c.append(col)
    d=unit([-.93,-.36,0]); q=out((0,C(zb),zb),d); a=unit(np.cross(Z,d)); c=q+d*.012-Z*.052; wp=at(wT,q)
    box(S['body'],c,a,Z,d,.092,.092,.045,HIDE,wp); box(S['body'],c+Z*.024+d*.008,a,Z,d,.100,.052,.044,DARK,wp)
    def stud(sh,c,nrm,r,col,wt,k=.6):
        nrm=unit(nrm); a=unit(np.cross(nrm,[.3,.5,.8])); b=np.cross(nrm,a); G=[[c+(a*math.cos(t)+b*math.sin(t))*r*math.cos(e)+nrm*r*k*math.sin(e) for t in np.linspace(0,2*np.pi,10,endpoint=False)] for e in(0,.6,1.1)]
        n0=len(sh.v); sh.grid(G,col,wt,True); sh.f.append(tuple(n0+20+i for i in range(10))); sh.c.append(col)
    stud(S['body'],c+d*.052+Z*.004,d,.008,STEEL,wp)
    # ---- arms
    for s,Sd in((1,'Left'),(-1,'Right')):
        A,F,H=J[Sd+'Arm'],J[Sd+'ForeArm'],J[Sd+'Hand']
        # shoulder guard: three overlapping curved plates
        wt=lambda p,Sd=Sd:{f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; sh=S['shoulders']
        cx=A+np.array([s*.026,0,-.016])
        for k,(u0,u1,g) in enumerate(((-.60,.22,.0),(.12,.62,.007),(.50,.98,.013))):
            us=np.linspace(u0,u1,7); G=[]
            def P_(u,ph,g):
                r=math.sqrt(max(1-(max(u,0)*.80)**2-(min(u,0)*.62)**2,.05)); arm=.118*r+g
                return cx+np.array([s*(u*.135),math.sin(ph)*arm*.98,math.cos(ph)*arm*1.02+.006])
            ph=np.radians(np.linspace(-88,88,25)); G=[[P_(u,p,g) for p in ph] for u in us]
            # a rolled rim at the lower edge, then the inside
            e=[P_(us[-1]+.012,p,g+.006) for p in ph]; e2=[P_(us[-1]+.035,p,g+.004) for p in ph]; e3=[P_(us[-1]+.03,p,g-.006) for p in ph]; ins=[[P_(u,p,g-.007) for p in ph] for u in us[::-1]]
            G=[[P_(us[0],p,g-.007) for p in ph]]+G+[e,e2,e3]+ins; m=len(us)
            sh.grid(G,lambda i,j,m=m:DARK if m<=i<=m+3 else HIDE,wt,flip=s<0)
            for side in(0,-1):   # close the two ends
                E=[g_[side] for g_ in G]; top=E[1:m+2]; bot=E[m+4:][::-1]; n0=len(sh.v); L=min(len(top),len(bot)); pts=list(top[:L])+list(bot[:L]); fs=[(i,i+1,L+i+1,L+i) for i in range(L-1)]
                sh.add(pts,[f[::-1] if (side==0)!=(s<0) else f for f in fs],DARK,wt)
            for p in(-62,62): p=math.radians(p); c=P_((u0+u1)/2+.06,p,g); stud(sh,c-unit(c-cx)*.001,c-cx,.008,STEEL,wt)
        # bracer
        L=H-F; ax=unit(L); ln=np.linalg.norm(L); wb={f'PT_{Sd}ForeArm':1.}; sh=S['bracers']; M=28; prof=[]
        xs=np.linspace(.20,.90,12)
        cen=[];rad=[]
        for f in xs:
            o=F+L*f; hs=[]
            for t in np.linspace(0,2*np.pi,M,endpoint=False):
                d=Y*math.cos(t)+Z*math.sin(t); h=T['bvh'].ray_cast(Vector(o+d*.2),Vector(-d))[0]; hs.append(np.linalg.norm(np.array(h)-o) if h else np.nan)
            hs=np.array(hs); hs[np.isnan(hs)]=np.nanmean(hs) if (~np.isnan(hs)).any() else .04; rad.append(hs)
        rad=np.array(rad)
        for _ in range(3): rad=(np.roll(rad,1,1)+2*rad+np.roll(rad,-1,1))/4; q=np.pad(rad,((1,1),(0,0)),'edge'); rad=(q[:-2]+2*q[1:-1]+q[2:])/4
        tt=np.linspace(0,2*np.pi,M,endpoint=False); ro=lambda f,j: np.interp(f,xs,rad[:,j%M])
        bp_=lambda f,j,g: F+L*f+(Y*math.cos(tt[j%M])+Z*math.sin(tt[j%M]))*(ro(f,j)+g)
        spec=[(.20,.002,0),(.195,.012,0),(.205,.0155,0),(.235,.0155,0),(.245,.011,1)]+[(f,.011,1) for f in np.linspace(.28,.82,8)]+[(.855,.011,0),(.865,.0155,0),(.895,.0155,0),(.905,.012,0),(.90,.002,0)]
        sh.grid([[bp_(f,j,g) for j in range(M)] for f,g,_ in spec],lambda i,j:HIDE if 4<=i<=11 else DARK,wb,True,flip=s<0)
        for f in(.40,.68):
            path=[bp_(f,j,.011) for j in range(M)]; nn=[Y*math.cos(t)+Z*math.sin(t) for t in tt]; sh.sweep(path,[ax*s*s]*M,nn,flat(.022,.006),DARK,wb,True)
            j=int(M*.75) if 0 else 14; buckle(sh,bp_(f,j,.018),ax,Z,-Y,.030,.030,.003,STEEL,lambda p:wb)
        # knee guard and its straps
        LG=base['cloth_00_legs']; K=J[Sd+'Leg']; wl=near('cloth_00_legs'); sh=S['legs']; wk=at(wl,K+[0,-.05,0])
        def leg(z,seg,off):
            m=LG['co'][(abs(LG['co'][:,2]-z)<.03)&(LG['co'][:,0]*s>0)]; c=(m.min(0)+m.max(0))/2; o=np.array([c[0],c[1],z]); P=[];D=[]
            for t in np.linspace(0,2*np.pi,seg,endpoint=False)-np.pi/2:
                d=np.array([math.cos(t),math.sin(t),0]); h=LG['bvh'].ray_cast(Vector(o),Vector(d),.3)[0]; r=np.linalg.norm(np.array(h)-o) if h else .06; P.append(r); D.append(d)
            P=np.array(P); P=np.maximum(P,(np.roll(P,1)+2*P+np.roll(P,-1))/4); return np.array([o+d*(r+off) for d,r in zip(D,P)]),np.array(D)
        kz=K[2]+.005
        for z in(kz+.050,kz-.050):
            P,D=leg(z,28,.002); sh.sweep(P,[Z]*28,D,flat(.020,.006),DARK,at(wl,np.array([K[0],K[1],z])),True)
        P,D=leg(kz,28,0); c=P[0]; r=.060
        G=[]
        for e,g,k in((0,-.012,1.),(.0,.004,1.03),(.15,.013,1.03),(.3,.014,.93),(.55,.024,.80),(.9,.034,.55),(1.2,.040,.25)):
            G.append([np.array([c[0]+math.cos(t)*r*.88*k,c[1]+.012+.028*(math.cos(t)*k)**2-g,kz+math.sin(t)*r*1.12*k]) for t in np.linspace(0,2*np.pi,24,endpoint=False)])
        n0=len(sh.v); sh.grid(G,lambda i,j:DARK if i<3 else HIDE,wk,True); sh.f.append(tuple(n0+6*24+i for i in range(24))); sh.c.append(HIDE)
        # boot cuff and straps
        B=base['cloth_00_boots']; m=B['co'][B['co'][:,0]*s>0]; top=m[:,2].max(); wo=near('cloth_00_boots'); sh=S['boots']
        def ankle(z,seg,off):
            q=m[abs(m[:,2]-z)<.02]; c=(q.min(0)+q.max(0))/2; o=np.array([c[0],c[1],z]); P=[];D=[]
            for t in np.linspace(0,2*np.pi,seg,endpoint=False)-np.pi/2:
                d=np.array([math.cos(t),math.sin(t),0]); h=B['bvh'].ray_cast(Vector(o+d*.085),Vector(-d),.085)[0]; P.append(np.linalg.norm(np.array(h)-o) if h else .062); D.append(d)
            P=np.array(P); P=np.max([np.roll(P,x) for x in(-2,-1,0,1,2)],0); P=(np.roll(P,2)+np.roll(P,1)+P+np.roll(P,-1)+np.roll(P,-2))/5; return np.array([o+d*(r+off) for d,r in zip(D,P)]),np.array(D)
        for z,wd in((top-.022,.040),(top-.085,.020)):
            P,D=ankle(z,28,.001); sh.sweep(P,[Z]*28,D,flat(wd,.007),DARK,at(wo,P.mean(0)),True)
            buckle(sh,P[7 if s>0 else 21]+D[7 if s>0 else 21]*.009,Y,Z,X*s,.026,wd+.006,.003,STEEL,at(wo,P.mean(0)))
        # glove cuff
        Gv=base['cloth_00_gauntlets']; m2=Gv['co'][Gv['co'][:,0]*s>0]; x0=abs(m2[:,0]).min()+.012; sh=S['gloves']; q=m2[abs(abs(m2[:,0])-x0)<.02]; c=(q.min(0)+q.max(0))/2; o=np.array([s*x0,c[1],c[2]]); P=[];D=[]
        for t in np.linspace(0,2*np.pi,24,endpoint=False):
            d=Y*math.cos(t)+Z*math.sin(t); h=Gv['bvh'].ray_cast(Vector(o+d*.2),Vector(-d),.2)[0]; P.append(o+d*((np.linalg.norm(np.array(h)-o) if h else .035)+.0005)); D.append(d)
        sh.sweep(P,[X]*24,D,flat(.024,.005),DARK,at(near('cloth_00_gauntlets'),o),True)
    # ---- helmet: a kettle hat turned round the head
    hc=hh[hh[:,2]>hh[:,2].max()-.13]; c=(hc.min(0)+hc.max(0))/2; hr=(hc.max(0)-hc.min(0))/2+np.array([.016,.016,0]); ztop=hh[:,2].max()+.030; zr=ztop-.090; wh={'PT_Head':1.}; M=48
    tt=np.linspace(0,2*np.pi,M,endpoint=False)-np.pi/2; hgt=ztop-zr; prof=[]
    for e in np.radians([88,75,62,50,38,26,14,4]): prof.append((math.cos(e)**.85,zr+hgt*math.sin(e),0,0))
    prof+=[(1.045,zr+.004,0,1),(1.045,zr-.016,0,1),(1.0,zr-.020,.004,0),(1.0,zr-.023,.018,0),(1.0,zr-.029,.040,0),(1.0,zr-.034,.056,0),(1.0,zr-.033,.062,1),(1.0,zr-.039,.063,1),(1.0,zr-.041,.056,1),(1.0,zr-.036,.040,0),(1.0,zr-.029,.016,0),(.97,zr-.026,0,0),(.96,zr+.03,0,0),(.75,zr+hgt*.6,0,0)]
    G=[[np.array([c[0]+math.cos(t)*(hr[0]*k+g),c[1]+math.sin(t)*(hr[1]*k+g),z]) for t in tt] for k,z,g,_ in prof]
    sh=S['helmet']; n0=len(sh.v); sh.grid(G,lambda i,j:'metal3' if prof[i][3] and prof[i+1][3] else STEEL,wh,True,flip=True); sh.f.append(tuple(n0+i for i in range(M))); sh.c.append(STEEL)
    P=[];U=[]
    for e in np.radians(np.linspace(1,179,25)):   # ridge from brow to nape
        q=np.array([c[0],c[1]-math.copysign(abs(math.cos(e))**.85,math.cos(e))*hr[1],zr+hgt*math.sin(e)]); P.append(q); U.append(unit([0,-math.cos(e)/hr[1],math.sin(e)/hgt]))
    S['helmet'].sweep(P,[X]*len(P),U,[(-.013,-.004),(-.009,.003),(0,.009),(.009,.003),(.013,-.004)][::-1],'metal3',wh)
    for t in tt[2::4]: d=np.array([math.cos(t),math.sin(t),0]); stud(S['helmet'],np.array([c[0]+math.cos(t)*hr[0]*1.045,c[1]+math.sin(t)*hr[1]*1.045,zr-.006]),d,.006,STEEL,wh)
    # ---- what the game's body lends: shirt, trousers, hands, feet
    dark=(UV[DARK],UV[HIDE])
    def lend(slot,part,colour,move=None,keep=lambda p,ids:True):
        o=base[part]['ob']; me=o.data; co=base[part]['co'].copy(); co=np.array([move(p) for p in co]) if move else co; ul=me.uv_layers[0].data; sh=S[slot]; use={}; F=[];K=[]
        for p in me.polygons:
            q=co[list(p.vertices)]
            if not keep(q.mean(0),p.vertices): continue
            for i in p.vertices: use.setdefault(i,len(use))
            F.append(tuple(use[i] for i in p.vertices)); K.append(colour(q.mean(0)) if colour else tuple(ul[p.loop_start].uv))
        ix=list(use); sh.add(co[ix],F,K,[base[part]['W'][i] for i in ix])
    def tuck(p):
        x,y,z=p
        if z<.93 or abs(x)>cut+.01: return p
        k=np.clip((z-.93)/.04,0,1)*np.clip((cut+.01-abs(x))/.03,0,1)*np.clip((1.60-z)/.02,0,1); r=np.hypot(x,y-C(z)); t=1-min(.030/max(r,.05),.4)*k; return np.array([x*t,C(z)+(y-C(z))*t,z])
    # (faces the vest hides, and the shirt's own belt, stay out)
    own=set()
    bm=bmesh.new(); bm.from_mesh(base['cloth_00_body']['ob'].data); bm.verts.ensure_lookup_table(); seen=set()
    for v in bm.verts:
        if v.index in seen: continue
        st=[v]; isl=[]
        seen.add(v.index)
        while st:
            a=st.pop(); isl.append(a.index)
            for e in a.link_edges:
                b=e.other_vert(a)
                if b.index not in seen: seen.add(b.index); st.append(b)
        q=base['cloth_00_body']['co'][isl]
        if q[:,2].min()>.80 and q[:,2].max()<1.10: own|=set(isl)
    for sh in S.values(): sh.own=len(sh.f)
    lend('body','cloth_00_body',None,tuck,lambda p,ids:not(ids[0] in own or abs(p[0])<cut-.04 and .955<p[2]<1.50))
    lend('legs','cloth_00_legs',lambda p:HOSE)
    lend('boots','cloth_00_boots',lambda p:HIDE)
    lend('gloves','cloth_00_gauntlets',lambda p:HIDE)
    # ---- write
    for sl,sh in S.items():
        me=bpy.data.meshes.new('Militia_'+sl); me.from_pydata([tuple(map(float,p)) for p in sh.v],[],sh.f); o=bpy.data.objects.new('Militia_'+sl,me); bpy.context.scene.collection.objects.link(o)
        uv=me.uv_layers.new(name='UVMap').data
        for p,c in zip(me.polygons,sh.c):
            u=UV[c] if isinstance(c,str) else c; p.use_smooth=True
            for l in p.loop_indices: uv[l].uv=u
        gs={}
        for i,w in enumerate(sh.w):
            for b,x in w.items():
                if b not in gs: gs[b]=o.vertex_groups.new(name=b)
                gs[b].add([i],x,'REPLACE')
        # turn every modelled piece the right way out (the lent ones already are)
        bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); mine=bm.faces[:sh.own]
        bmesh.ops.remove_doubles(bm,verts=list({v for f in mine for v in f.verts}),dist=1e-5); left=set(f for f in mine if f.is_valid)
        bmesh.ops.recalc_face_normals(bm,faces=list(left))
        while left:
            st=[left.pop()]; isl=[]
            while st:
                f=st.pop(); isl.append(f)
                for e in f.edges:
                    for g in e.link_faces:
                        if g in left: left.discard(g); st.append(g)
            c=sum((f.calc_center_median() for f in isl),Vector())/len(isl)
            if sum(f.normal.dot(f.calc_center_median()-c)*f.calc_area() for f in isl)<0: bmesh.ops.reverse_faces(bm,faces=isl)
        bm.to_mesh(me); bm.free()
        me.set_sharp_from_angle(angle=math.radians(42)); me.validate()
        o.parent=rig; o.matrix_parent_inverse=rig.matrix_world.inverted(); o.modifiers.new('Armature','ARMATURE').object=rig
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); rig.select_set(True); bpy.context.view_layer.objects.active=o
        bpy.ops.export_scene.gltf(filepath=f'{OUT}/militia_{sex.lower()}_{sl}.glb',export_format='GLB',use_selection=True,export_animations=False,export_materials='NONE',export_yup=True)
        print('OK',sex,sl,sum(len(p.vertices)-2 for p in me.polygons),flush=True)
for s in(sys.argv[4:] or['Male','Female']): run(s)
