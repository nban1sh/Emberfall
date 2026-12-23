"""Tools for modelling armour straight onto Polytope's male and female bodies. Used by the build_*.py scripts.
Angles round the body start at the front and grow towards the character's left (+x); the front faces -y."""
import bpy,bmesh,json,math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
X,Y,Z=np.eye(3)
HAIR=(.0928,.0327)   # a colour: the wearer's own hair, for hats that bring some (UV2.x 7.5 in the shader)
QUILT=200   # added to a mail coordinate: the armour shader draws quilting instead of rings
def unit(v): v=np.asarray(v,float); return v/max(np.linalg.norm(v),1e-9)
def smooth(a,n,closed=True):
    a=np.asarray(a,float)
    for _ in range(n): q=np.concatenate([a[-1:],a,a[:1]]) if closed else np.concatenate([a[:1],a,a[-1:]]); a=(q[:-2]+2*q[1:-1]+q[2:])/4
    return a
def hull(r,ang):
    """Fills the hollows of a ring given as radii, as a stiff plate would."""
    p=np.stack([np.cos(ang)*r,np.sin(ang)*r],1); out=np.array(r,float); n=len(r)
    for i in range(n):
        d=np.array([math.cos(ang[i]),math.sin(ang[i])]); 
        for a in range(1,n//3):
            for b in(a-1,a,a+1):
                if b<1: continue
                A,B=p[(i-a)%n],p[(i+b)%n]; e=B-A; D=d[0]*e[1]-d[1]*e[0]
                if abs(D)>1e-9: out[i]=max(out[i],(A[0]*e[1]-A[1]*e[0])/D)
    return out
class Shape:
    def __init__(s): s.v=[];s.f=[];s.c=[];s.w=[];s.m=[];s.own=None;s.lit=[]
    def add(s,pts,faces,cols,weights,mail=None):
        """mail: per face, a list of ring coordinates per corner, or None for plain faces"""
        n=len(s.v); pts=[tuple(map(float,p)) for p in pts]; s.v+=pts; s.f+=[tuple(i+n for i in f) for f in faces]
        s.c+=cols if isinstance(cols,list) else [cols]*len(faces); s.m+=mail if mail else [None]*len(faces)
        s.w+=weights if isinstance(weights,list) else [weights(p) for p in pts] if callable(weights) else [weights]*len(pts)
    def grid(s,G,col,w,closed=False,mail=None):
        """G: rows of points, a row runs round the shape. mail=(rings round, rings per metre): chainmail. A third number, QUILT, makes it quilting."""
        G=np.asarray(G,float); a,b=G.shape[:2]; F=[];C=[];M=[]
        if mail: L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(G,axis=0),axis=2).mean(1))])*mail[1]
        for i in range(a-1):
            for j in range(b if closed else b-1):
                k=(j+1)%b; F.append((i*b+j,i*b+k,(i+1)*b+k,(i+1)*b+j)); C.append(col(i,j) if callable(col) else col)
                if mail: u0,u1=(x/(b if closed else b-1)*mail[0]+(mail[2] if len(mail)>2 else 0) for x in(j,j+1)); M.append([(u0,L[i]),(u1,L[i]),(u1,L[i+1]),(u0,L[i+1])])
        s.add(G.reshape(-1,3),F,C,w,M if mail else None)
    def cap(s,ring,col,w): s.add(ring,[tuple(range(len(ring)))],col,w)
    def sweep(s,path,side,up,prof,col,w,closed=False):
        G=[[p+a*x+u*y for x,y in prof] for p,a,u in zip(path,side,up)]
        if closed: G.append(G[0])
        s.grid(G,col,w,True)
        if not closed: s.cap(G[0],col,w); s.cap(G[-1],col,w)
    def plate(s,fn,w,nu,nv,col,trim=None,rim=.010,lift=.0035,thick=.006,closed=False,edges='uv',only=None,solid=False,mail=None):
        """A metal plate: fn(u,v) gives its outer face for u,v in 0..1; the rim is a raised band of its own colour.
        mail=(across, up[, QUILT]): rings or quilting on the outer face, inside the rim."""
        P=lambda u,v: np.asarray(fn(u,v),float); R=s.rows
        def spread(n,length,on):
            if not on: return list(np.linspace(0,1,n+1)),[]
            k=min(rim/max(length,1e-6),.22); e=min(.0022/max(length,1e-6),k*.4); mid=list(np.linspace(k+e,1-k-e,n+1)); return([0,k*.5,k]+mid+[1-k,1-k*.5,1] if R==3 else [0,k]+mid+[1-k,1]),[0,1,2]
        Lu=np.mean([sum(np.linalg.norm(P((i+1)/12,v)-P(i/12,v)) for i in range(12)) for v in(.1,.5,.9)]); Lv=np.mean([sum(np.linalg.norm(P(u,(i+1)/12)-P(u,i/12)) for i in range(12)) for u in(.1,.35,.65)])
        us,bu=(list(np.linspace(0,1,nu,endpoint=False)),[]) if closed else spread(nu,Lu,'u' in edges); vs,bv=spread(nv,Lv,'v' in edges)
        if only and bv:   # rim along one long edge only: 'top' or 'bottom'
            bv=[]; k=min(rim/Lv,.22); e=min(.0022/Lv,k*.4); vs=list(np.linspace(0,1-k-e,nv+1))+[1-k,1-k*.5,1][::1 if R==3 else 2] if only=='top' else [0,k*.5,k][::1 if R==3 else 2]+list(np.linspace(k+e,1,nv+1))
            edge=(lambda j:j>=len(vs)-R) if only=='top' else (lambda j:j<R)
        else: edge=lambda j:bool(bv) and (j<R or j>=len(vs)-R)
        eu=lambda i:bool(bu) and (i<R or i>=len(us)-R)
        out=np.array([[P(u,v) for u in us] for v in vs]); nrm=np.zeros_like(out); h=.004
        cen=out.reshape(-1,3).mean(0)
        for j,v in enumerate(vs):
            for i,u in enumerate(us):
                a=P(u+h if closed else min(u+h,1),v)-P(u-h if closed else max(u-h,0),v); b=P(u,min(v+h,1))-P(u,max(v-h,0)); nrm[j,i]=unit(np.cross(a,b))
        if s.sign is None: raise ValueError
        ref=s.sign; flip=np.mean([n@(p-ref(p)) for p,n in zip(out.reshape(-1,3),nrm.reshape(-1,3))])<0
        if flip: nrm=-nrm
        A=out.copy()
        for j in range(len(vs)):
            for i in range(len(us)):
                if edge(j) or eu(i):
                    outer=(bv or only) and (j==len(vs)-1 if only=='top' else j==0 if only=='bottom' else j in(0,len(vs)-1)) or bu and i in(0,len(us)-1)
                    A[j,i]+=nrm[j,i]*(lift*.35 if outer else lift)
        B=out-nrm*thick; tc=trim or col; a,b=len(vs),len(us); n=a*b
        band=lambda i,j:(edge(i) and edge(i+1) and (i<R-1 or i>=a-R)) or (not closed and eu(j) and eu(j+1) and (j<R-1 or j>=b-R))
        F=[];C=[];M=[]
        for i in range(a-1):
            for j in range(b if closed else b-1):
                k=(j+1)%b; F.append((i*b+j,i*b+k,(i+1)*b+k,(i+1)*b+j)); C.append(tc if band(i,j) else col)
                if mail: q=mail[2] if len(mail)>2 else 0; u0,u1=us[j]*mail[0]+q,(us[k] if k>j else 1)*mail[0]+q; M.append(None if band(i,j) else [(u0,vs[i]*mail[1]),(u1,vs[i]*mail[1]),(u1,vs[i+1]*mail[1]),(u0,vs[i+1]*mail[1])])
        # the back is only seen near the edge, so it stays coarse there and is left out deeper in
        for i in range(a-1):
            for j in range(b if closed else b-1):
                if not solid and 1<=i<a-2 and (closed or 1<=j<b-2): continue
                k=(j+1)%b; F.append((n+(i+1)*b+j,n+(i+1)*b+k,n+i*b+k,n+i*b+j)); C.append(col)
        for x,y in[(i,(i+1)%b) for i in range(b if closed else b-1)]: F+=[(n+x,n+y,y,x),((a-1)*b+x,(a-1)*b+y,n+(a-1)*b+y,n+(a-1)*b+x)]; C+=[tc,tc]
        if not closed:
            for i in range(a-1): F+=[(i*b,(i+1)*b,n+(i+1)*b,n+i*b),(n+i*b+b-1,n+(i+1)*b+b-1,(i+1)*b+b-1,i*b+b-1)]; C+=[tc,tc]
        s.add(np.concatenate([A.reshape(-1,3),B.reshape(-1,3)]),F,C,w,M+[None]*(len(F)-len(M)) if mail else None)
    sign=None; rows=3   # rows=2 gives plates a plainer rim, for models that must stay light
    def tube(s,ring,r,col,w,seg=6,closed=True):
        """a round wire along a path"""
        P=np.asarray(ring); t=np.gradient(np.concatenate([P[-1:],P,P[:1]]) if closed else P,axis=0); t=t[1:-1] if closed else t; n=unit(np.cross(t[0],t[len(t)//3]) if np.linalg.norm(np.cross(t[0],t[len(t)//3]))>1e-9 else np.cross(t[0],[.3,.5,.8])); A=[];U=[]
        for q in t: q=unit(q); a=unit(n-q*(n@q)); n=a; A.append(a); U.append(np.cross(q,a))
        s.sweep(P,A,U,[(r*math.cos(x),r*math.sin(x)) for x in np.linspace(0,2*np.pi,seg,endpoint=False)],col,w,closed)
    def stud(s,c,nrm,r,col,w,k=.6,seg=8):
        nrm=unit(nrm); a=unit(np.cross(nrm,[.3,.5,.8])); b=np.cross(nrm,a); G=[[c+(a*math.cos(t)+b*math.sin(t))*r*math.cos(e)+nrm*r*k*math.sin(e) for t in np.linspace(0,2*np.pi,seg,endpoint=False)] for e in(0,.65,1.15)]
        s.grid(G,col,w,True); s.cap(G[-1],col,w)
    def link(s,c,along,nrm,L,W,r,col,w,n=10,seg=4):
        """one chain link, a stretched ring lying across nrm"""
        a=unit(along); b=unit(np.cross(nrm,a)); h=(L-W)/2; s.tube([c+a*(math.copysign(h,math.cos(t)) if abs(math.cos(t))>1e-6 else 0)*(1 if abs(math.cos(t))>.2 else abs(math.cos(t))*5)+a*math.cos(t)*W/2+b*math.sin(t)*W/2 for t in np.linspace(0,2*np.pi,n,endpoint=False)+.13],r,col,w,seg)
    def chain(s,path,normals,pitch,L,W,r,col,w):
        """links laid along a path, every other one turned on edge"""
        P=np.asarray(path); N=np.asarray(normals); d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))]); n=int(d[-1]/pitch); n-=n%2
        at=lambda A,x: np.array([np.interp(x,d,A[:,k]) for k in range(3)])
        for i in range(n):
            x=(i+.5)*d[-1]/n; p=at(P,x); t=unit(at(P,min(x+.004,d[-1]))-at(P,max(x-.004,0))); q=unit(at(N,x)); q=unit(q-t*(q@t)); s_=np.cross(t,q); a=math.radians(28 if i%2 else -62)
            s.link(p+q*W*.42,t,q*math.cos(a)+s_*math.sin(a),L,W,r,col,w(p) if callable(w) else w)
    def buckle(s,c,a,b,nrm,w,h,r,col,wt):
        P=[c+a*math.copysign(abs(math.cos(t))**.5,math.cos(t))*w/2+b*math.copysign(abs(math.sin(t))**.5,math.sin(t))*h/2 for t in np.linspace(0,2*np.pi,16,endpoint=False)+.01]; s.tube(P,r,col,wt,5); s.tube([c-a*w/2+nrm*r*.5,c+nrm*r*.5,c+a*w/2+nrm*r*.5],r*.7,col,wt,5,False)
def strap(w,t,b=.0025): return[(-w/2,-.004),(-w/2,t-b),(-w/2+b,t),(w/2-b,t),(w/2,t-b),(w/2,-.004)]
class Body:
    """One of the two bodies: its parts, joints, and the torso and limbs as smooth measured outlines."""
    def __init__(s,parts,sex,names):
        bpy.ops.wm.read_factory_settings(use_empty=True); s.sex=sex; s.base={}; s.rig=None
        for p in names:
            a=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{parts}/{sex}_{p}.glb'); bpy.context.view_layer.update()
            for o in[o for o in bpy.data.objects if o not in a]:
                if o.type=='MESH' and len(o.vertex_groups):
                    me=o.data; co=np.array([o.matrix_world@v.co for v in me.vertices]); kd=KDTree(len(co));[kd.insert(c,i) for i,c in enumerate(co)];kd.balance()
                    nm=[g.name for g in o.vertex_groups]; polys=[tuple(q.vertices) for q in me.polygons]
                    s.base[p]=dict(co=co,kd=kd,W=[{nm[g.group]:g.weight for g in v.groups if g.weight>.001} for v in me.vertices],ob=o,polys=polys,bvh=BVHTree.FromPolygons(co.tolist(),polys))
                elif o.type=='ARMATURE' and s.rig is None: s.rig=o
        s.J={b.name[3:]:np.array(s.rig.matrix_world@b.head_local) for b in s.rig.data.bones if b.name.startswith('PT_')}
        s._torso()
    def near(s,part,k=8):
        def f(c):
            r={}
            for _,i,d in s.base[part]['kd'].find_n(Vector(c),k):
                w=1/(d+.012)
                for b,x in s.base[part]['W'][i].items(): r[b]=r.get(b,0)+w*x
            r=dict(sorted(r.items(),key=lambda t:-t[1])[:4]); q=sum(r.values()); return{b:x/q for b,x in r.items()}
        return f
    def ring(s,part,z):
        """weights for a stiff hoop: the average round the body at one height"""
        r={}; f=s.near(part)
        for a in s.A[::6]:
            for b,x in f(s.torso(a,z,0)).items(): r[b]=r.get(b,0)+x
        for b in list(r):   # both sides alike
            o=b.replace('Left','#').replace('Right','Left').replace('#','Right'); m=(r[b]+r.get(o,0))/2; r[b]=m; r[o]=m
        r=dict(sorted(r.items(),key=lambda t:-t[1])[:4]); q=sum(r.values()); return{b:x/q for b,x in r.items()}
    def _torso(s):
        T=s.base['cloth_00_body']; s.cut=cut=abs(s.J['LeftArm'][0])+.012; bm=bmesh.new(); vs=[bm.verts.new(c) for c in T['co']]
        for q in T['polys']:
            try: bm.faces.new([vs[i] for i in q])
            except ValueError: pass
        for k in(1,-1): bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(k*cut,0,0),plane_no=(k,0,0),clear_outer=True)
        tb=BVHTree.FromBMesh(bm); zs=np.linspace(.76,1.52,60); cy=[]
        for z in zs:
            h=[tb.ray_cast(Vector((.015,.03+k*.6,z)),Vector((0,-k,0)))[0] for k in(1,-1)]; cy.append((h[0].y+h[1].y)/2 if h[0] and h[1] else np.nan)
        cy=np.array(cy); ok=~np.isnan(cy); cy=smooth(np.interp(zs,zs[ok],cy[ok]),6,False); s.C=lambda z: np.interp(z,zs,cy)
        N=72; s.A=np.linspace(0,2*np.pi,N,endpoint=False); s.Zs=np.linspace(.76,s.J['LeftArm'][2]+.05,40); R=np.full((40,N),np.nan)
        for i,z in enumerate(s.Zs):
            for j,a in enumerate(s.A):
                d=(math.sin(a),-math.cos(a),0); h=tb.ray_cast(Vector((d[0]*.7,s.C(z)+d[1]*.7,z)),Vector((-d[0],-d[1],0)))[0]; r=math.hypot(h.x,h.y-s.C(z)) if h else np.nan; lim=cut/max(abs(d[0]),1e-6)
                R[i,j]=min(r,lim) if h and r>.05 else (min(lim,.2) if z<1.4 else np.nan)
            k=~np.isnan(R[i]); R[i]=np.interp(s.A,s.A[k],R[i][k],period=2*np.pi) if k.sum()>8 else R[i-1]*.93
        raw=R.copy()
        def soft(R,n):
            for _ in range(n): R=(np.roll(R,1,1)+np.roll(R,-1,1)+2*R)/4; P=np.pad(R,((1,1),(0,0)),'edge'); R=(P[:-2]+P[2:]+2*P[1:-1])/4
            return R
        s.R=np.maximum(soft(R,5),soft(np.maximum(raw,soft(R,5)),2)-.002); H=np.array([hull(r,s.A) for r in s.R]); s.H=soft(H,4)
    def _at(s,T,a,z):
        a=a%(2*np.pi); f=np.clip((z-s.Zs[0])/(s.Zs[-1]-s.Zs[0])*(len(s.Zs)-1),0,len(s.Zs)-1.001); i=int(f); f-=i; g=a/(2*np.pi)*len(s.A); j=int(g)%len(s.A); g-=int(g); k=(j+1)%len(s.A)
        return(T[i,j]*(1-g)+T[i,k]*g)*(1-f)+(T[i+1,j]*(1-g)+T[i+1,k]*g)*f
    def torso(s,a,z,off,stiff=True):
        """a point off the torso; stiff bridges the hollows like a plate"""
        r=s._at(s.H if stiff else s.R,a,z)+off; return np.array([math.sin(a)*r,s.C(z)-math.cos(a)*r,z])
    def limb(s,part,o,ax,f0,f1,n,seg,e1,e2,iters=3,reach=.2,side=0):
        """outline of an arm or leg from o along ax: returns fn(angle, fraction, offset); angle 0 points along e1"""
        fs=np.linspace(f0,f1,n); T=np.linspace(0,2*np.pi,seg,endpoint=False); R=[]; b=s.base[part]['bvh']; cs=[]
        for f in fs:
            c=o+ax*f; hs=[]
            for t in T:
                d=e1*math.cos(t)+e2*math.sin(t); h=b.ray_cast(Vector(c+d*reach),Vector(-d),reach)[0]; hs.append(np.linalg.norm(np.array(h)-c) if h else np.nan)
            hs=np.array(hs); m=np.nanmedian(hs) if (~np.isnan(hs)).any() else .05; hs[np.isnan(hs)|(hs>m*1.9)]=m; R.append(smooth(np.maximum(hs,smooth(hs,2)),iters))
        R=smooth(np.array(R),iters,False)
        def fn(t,f,off):
            g=np.clip((f-f0)/(f1-f0)*(n-1),0,n-1.001); i=int(g); g-=i; q=lambda r: np.interp(t%(2*np.pi),T,r,period=2*np.pi); return o+ax*f+(e1*math.cos(t)+e2*math.sin(t))*(q(R[i])*(1-g)+q(R[i+1])*g+off)
        return fn
    def lend(s,sh,part,colour=None,move=None,keep=None,lit=False):
        """puts one of the body's own pieces into a shape; lit keeps it bright although it lies under other cloth"""
        if sh.own is None: sh.own=len(sh.f)
        b=s.base[part]; co=np.array([move(p) for p in b['co']]) if move else b['co']; me=b['ob'].data; ul=me.uv_layers[0].data; use={};F=[];K=[]
        for p in me.polygons:
            c=co[list(p.vertices)].mean(0)
            if keep and not keep(c): continue
            for i in p.vertices: use.setdefault(i,len(use))
            F.append(tuple(use[i] for i in p.vertices)); K.append((colour(c) if callable(colour) else colour) if colour else tuple(ul[p.loop_start].uv))
        ix=list(use); sh.lit+=[tuple(co[i]) for i in ix] if lit else []; sh.add(co[ix],F,K,[b['W'][i] for i in ix])
    def write(s,shapes,uvs,path,wear=1.,alone=(),patina=(),glow=()):
        """Welds, turns every piece the right way out, bakes creases and worn edges into the vertex colour, exports.
        Shapes named in alone take no shadow from the others (a helmet turns away from the shoulders).
        Colours named in patina get green patches, which the armour shader draws where UV2.x is 6; those in glow shine by themselves (5.5)."""
        obs={}
        for sl,sh in shapes.items():
            me=bpy.data.meshes.new(sl); me.from_pydata(sh.v,[],sh.f); o=bpy.data.objects.new(path.format(sl).split('/')[-1],me); bpy.context.scene.collection.objects.link(o)
            uv=me.uv_layers.new(name='UVMap').data; u2=me.uv_layers.new(name='Rings').data
            for p,c,m in zip(me.polygons,sh.c,sh.m):
                q=uvs[c] if isinstance(c,str) else c; p.use_smooth=True
                for k,l in enumerate(p.loop_indices): uv[l].uv=q; u2[l].uv=(10+m[k][0]*.01,m[k][1]*.01) if m else (6 if c in patina else 5.5 if c in glow else 7.5 if c==HAIR else 8,0)
            gs={}
            for i,w in enumerate(sh.w):
                for b,x in w.items():
                    if b not in gs: gs[b]=o.vertex_groups.new(name=b)
                    gs[b].add([i],x,'REPLACE')
            bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); mine=bm.faces[:sh.own if sh.own is not None else len(bm.faces)]
            bmesh.ops.remove_doubles(bm,verts=list({v for f in mine for v in f.verts}),dist=1e-5); left=set(f for f in mine if f.is_valid); bmesh.ops.recalc_face_normals(bm,faces=list(left))
            while left:
                st=[left.pop()]; isl=[]
                while st:
                    f=st.pop(); isl.append(f)
                    for e in f.edges:
                        for g in e.link_faces:
                            if g in left: left.discard(g); st.append(g)
                c=sum((f.calc_center_median() for f in isl),Vector())/len(isl)
                if sum(f.normal.dot(f.calc_center_median()-c)*f.calc_area() for f in isl)<0: bmesh.ops.reverse_faces(bm,faces=isl)
            bm.to_mesh(me); bm.free(); me.set_sharp_from_angle(angle=math.radians(42)); obs[sl]=o
        V=[];F=[]
        for o in obs.values(): n=len(V); V+=[tuple(v.co) for v in o.data.vertices]; F+=[tuple(i+n for i in p.vertices) for p in o.data.polygons]
        tree=BVHTree.FromPolygons(V,F); g=(1+5**.5)/2; dirs=[Vector((math.cos(2*math.pi*i/g)*math.sqrt(1-((i+.5)/32*2-1)**2),math.sin(2*math.pi*i/g)*math.sqrt(1-((i+.5)/32*2-1)**2),(i+.5)/32*2-1)) for i in range(32)]
        every=tree
        for sl,o in obs.items():
            tree=BVHTree.FromPolygons([tuple(v.co) for v in o.data.vertices],[tuple(p.vertices) for p in o.data.polygons]) if sl in alone else every
            lit=KDTree(len(shapes[sl].lit)); [lit.insert(c,i) for i,c in enumerate(shapes[sl].lit)]; lit.balance()
            me=o.data; bm=bmesh.new(); bm.from_mesh(me); col=me.color_attributes.new('Col','FLOAT_COLOR','POINT'); bm.normal_update()
            for v in bm.verts:
                p=v.co+v.normal*.003; hit=tot=0
                for d in dirs:
                    c=d.dot(v.normal)
                    if c<=.05: continue
                    tot+=c; h=tree.ray_cast(p,d,.10)[3]
                    if h is not None: hit+=c*(1-h/.10)**.5
                if shapes[sl].lit and lit.find(v.co)[2]<1e-5: hit=min(hit,.15*tot)
                b=[e.calc_face_angle_signed(0) for e in v.link_edges if len(e.link_faces)==2]; k=max(b) if b else 0
                n=.5+.5*math.sin(v.co.x*61+math.sin(v.co.z*47)*2)*math.sin(v.co.z*83+v.co.y*39)
                col.data[v.index].color=(1-hit/max(tot,1e-6),min(max((k-.25)/.9,0),1)*(.45+.55*n)*wear,n,1)
            bm.free(); me.validate(); o.parent=s.rig; o.matrix_parent_inverse=s.rig.matrix_world.inverted(); o.modifiers.new('Armature','ARMATURE').object=s.rig
            bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); s.rig.select_set(True); bpy.context.view_layer.objects.active=o
            bpy.ops.export_scene.gltf(filepath=path.format(sl),export_format='GLB',use_selection=True,export_animations=False,export_materials='NONE',export_yup=True,export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True)
            print('OK',s.sex,sl,sum(len(p.vertices)-2 for p in me.polygons),flush=True)
# ---- small shapes and curves shared by the sets
bump=lambda x,w: math.exp(-(x/w)**2)
lerp=lambda a,b,t:a+(b-a)*t
step=lambda x:(lambda t:t*t*(3-2*t))(min(max(x,0.),1.))
def wrap(a): return(a+math.pi)%(2*math.pi)-math.pi
def horn(sh,P,R,col,w,seg=10,flat=1.):
    """a tapering, curving horn along P with radii R"""
    P=np.asarray(P,float); T=np.gradient(P,axis=0); n=unit(np.cross(T[0],[.31,.52,.79])); G=[]
    for p,t,r in zip(P,T,R): t=unit(t); a=unit(n-t*(n@t)); n=a; b=np.cross(t,a); G.append([p+a*r*math.cos(q)+b*r*flat*math.sin(q) for q in np.linspace(0,2*np.pi,seg,endpoint=False)])
    sh.grid(G,col,w,True); sh.cap(G[-1],col,w)
def hook(sh,c,d,up,r,L,col,w,seg=7):
    """a short thorn that bends towards up"""
    d=unit(d); up=unit(up); t=np.linspace(0,1,6); horn(sh,[c-d*.005+d*L*x*(1-.25*x)+up*L*.55*x*x for x in t],[r*(1-x)**.8+.0008 for x in t],col,w,seg)
def ribbon(sh,P,ref,w,t,col,wt,closed=False):
    P=np.asarray(P); T=np.gradient(P,axis=0) if not closed else np.roll(P,-1,0)-np.roll(P,1,0); U=[];Sd=[]
    for p,q in zip(P,T): q=unit(q); u=unit(p-ref(p)); u=unit(u-q*(u@q)); U.append(u); Sd.append(np.cross(u,q))
    sh.sweep(P,Sd,U,strap(w,t),col,wt,closed)
# ---- ornaments, stones and fur
def crystal(sh,p,d,r,L,wt,col='metal1',n=6):
    """a six-sided point"""
    d=unit(d); a=unit(np.cross(d,[.31,.52,.79])); b=np.cross(d,a); G=[[p+d*L*k+(a*math.cos(t)+b*math.sin(t))*r*q for t in np.linspace(0,2*np.pi,n,endpoint=False)] for k,q in((-.10,.8),(.0,.85),(.62,1.),(1.,.04))]; sh.grid(G,col,wt,True); sh.cap(G[-1],col,wt)
def slab(sh,c,n,up,w,h,d,col,wt,p=2.6,seg=18):
    """a flat rounded stone or plate"""
    n=unit(n); a=unit(np.cross(up,n)); b=np.cross(n,a); sg=lambda x:math.copysign(abs(x)**(2/p),x); G=[[c+a*sg(math.cos(t))*w*k+b*sg(math.sin(t))*h*k+n*o for t in np.linspace(0,2*np.pi,seg,endpoint=False)] for k,o in((1.,-.004),(1.,d*.6),(.88,d),(.02,d))]; sh.grid(G,col,wt,True)
def disc(sh,c,n,rings,wt,seg=22,shape=lambda t:1.):
    """a round ornament: rings of (radius, height, colour) from the edge inwards; shape(angle) bends the outline"""
    n=unit(n); a=unit(np.cross(Z,n)); b=np.cross(n,a); G=[[c+(a*math.sin(t)+b*math.cos(t))*r*shape(t)+n*h for t in np.linspace(0,2*np.pi,seg,endpoint=False)] for r,h,_ in rings]
    sh.grid(G,lambda i,j:rings[i+1][2],wt,True); sh.cap(G[-1],rings[-1][2],wt)
def lock(sh,p,d,L,r,col,wt):
    """a flat lock of fur that falls away along d"""
    d=unit(d); horn(sh,[p+d*L*t-Z*L*.45*t*t for t in(0,.35,.7,1.)],[r,r*.95,r*.6,.0008],col,wt,5,.45)
def crown(sh,c,n,up,R,r,col,wt):
    """the kings' mark in round wire: a band, and five points that each carry a bead"""
    n=unit(n); a=unit(np.cross(up,n)); b=np.cross(n,a); at=lambda x,y:c+a*x*R+b*y*R
    for y in(-.62,-.40): sh.tube([at(x,y-.10*(1-x*x)) for x in(-.74,-.40,0,.40,.74)],r,col,wt,5,False)
    T=((-.95,.38),(-.36,-.02),(-.52,.66),(-.17,.02),(0,.95),(.17,.02),(.52,.66),(.36,-.02),(.95,.38)); sh.tube([at(-.74,-.40),*[at(x,y) for x,y in T],at(.74,-.40)],r*.9,col,wt,5,False)
    for x,y in T[::2]: sh.stud(at(x,y),n,r*1.7,col,wt,.8,7)
def pelt(sh,fn,nu,nv,L,r,cols,wt,ref,rs,lift=.30,closed=False,back=None):
    """a thick fur: rows of locks over fn(u,v), combed along v and standing off from ref(p); a plain skin of cols[0] lies beneath.
    back(u): how flat the fur lies there, 0..1, for the places a cloak covers"""
    P=lambda u,v:np.asarray(fn(u,v),float); U=np.linspace(0,1,nu,endpoint=False) if closed else np.linspace(0,1,nu+1)
    sh.grid([[P(u,v) for u in U] for v in np.linspace(0,1,nv+2)],cols[0],wt,closed)
    for k in range(nv+1):
        for i in range(nu):
            u=(i+.5*(k%2)+rs.uniform(-.2,.2))/nu; u=u%1 if closed else min(max(u,0),1); v=min(k/nv,.97); f=back(u) if back else 0
            p=P(u,v); d=unit(P(u,v)-P(u,v-.04)); n=unit(p-ref(p)); s=unit(np.cross(d,n)); lock(sh,p-n*.003,d+n*lift*(1-.8*f)+s*rs.uniform(-.25,.25),L*rs.uniform(.8,1.2)*(1-.3*f),r,cols[rs.randint(len(cols))],wt)
