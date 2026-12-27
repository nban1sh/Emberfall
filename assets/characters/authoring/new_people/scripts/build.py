"""python3 build.py OUT male|female : new head, hair, beard and bare body for the game, on the pack's skeleton"""
import sys,os,json,time; sys.path.insert(0,'/tmp/work'); sys.path.append('/tmp/game/assets/characters/authoring'); os.environ.setdefault('PARTS','/tmp/game/assets/characters/polytope/smooth/')
import people_sculpt as S, bpy, bmesh
from hair import *; from body import *; from PIL import Image; from ml import slim; from scipy.spatial import cKDTree
out,sex=sys.argv[1],sys.argv[2]; what=sys.argv[3:] or ['head','hair','body']; M=sex=='male'; K=H[sex]; F=head(K,sex); t0=time.time(); os.makedirs(out,exist_ok=True); say=lambda *a:print(*a,round(time.time()-t0,1),flush=True)
# the pack's own parts, for the skeleton and the skin weights
SP=[];SW=[]; names=None
for part in('head_01','naked_body_01','naked_legs_01','naked_boots_01','naked_gauntlets_s_01'):
    o,arm,bm=S.load(sex,part,True); gn=[g.name for g in o.vertex_groups]; names=names or gn; bmesh.ops.triangulate(bm,faces=bm.faces); lay=bm.verts.layers.deform.active; W=np.zeros((len(bm.verts),len(names))); 
    for i,v in enumerate(bm.verts):
        for g,w in v[lay].items(): W[i,names.index(gn[g])]=w
    P=S.co(bm); bm.verts.index_update(); T=np.array([[v.index for v in f.verts] for f in bm.faces]); r=np.random.default_rng(1).dirichlet([1,1,1],(len(T),12)); SP.append((P[T][:,None]*r[...,None]).sum(2).reshape(-1,3)); SW.append((W[T][:,None]*r[...,None]).sum(2).reshape(-1,len(names)))
SP=np.concatenate(SP);SW=np.concatenate(SW); near_=cKDTree(SP); J={b.name.replace('PT_',''):[float(v*100) for v in arm.matrix_world@b.head_local] for b in arm.data.bones}
JM={k:[x/100 for x in v] for k,v in J.items()}
def weights(P,T,smooth=6):
    d,i=near_.query(P,8); w=1/(d+.15)**2; W=(SW[i]*w[...,None]).sum(1)/w.sum(1)[:,None]; E=np.unique(np.sort(np.concatenate([T[:,:2],T[:,1:],T[:,[2,0]]]),1),axis=0); n=np.bincount(E.ravel(),minlength=len(P))[:,None]
    for _ in range(smooth): Z=np.zeros_like(W); np.add.at(Z,E[:,0],W[E[:,1]]); np.add.at(Z,E[:,1],W[E[:,0]]); W=.5*W+.5*Z/np.maximum(n,1)
    k=np.sort(W,1)[:,-4][:,None]; W=np.where(W>=k,W,0); W[W<.01]=0; return W/W.sum(1,keepdims=True)
def obj(P,T):
    me=bpy.data.meshes.new('m'); me.vertices.add(len(P)); me.vertices.foreach_set('co',(P/100).astype(np.float32).ravel()); me.loops.add(len(T)*3); me.loops.foreach_set('vertex_index',T.astype(np.int32).ravel()); me.polygons.add(len(T)); me.polygons.foreach_set('loop_start',np.arange(0,len(T)*3,3,dtype=np.int32)); me.update(calc_edges=True); o=bpy.data.objects.new('m',me); bpy.context.scene.collection.objects.link(o); return o
def arrays(o): me=o.data; P=np.empty(len(me.vertices)*3,np.float32); me.vertices.foreach_get('co',P); me.calc_loop_triangles(); T=np.empty(len(me.loop_triangles)*3,np.int32); me.loop_triangles.foreach_get('vertices',T); return P.reshape(-1,3).astype(float)*100,T.reshape(-1,3)
def cut(P,T,co,no,where=None):
    """keeps the side the normal points to"""
    o=obj(P,T); bm=bmesh.new(); bm.from_mesh(o.data); sel=lambda v:where is None or where(v.co*100); g=[f for f in bm.faces if all(sel(v) for v in f.verts)]; es={e for f in g for e in f.edges}; vs={v for f in g for v in f.verts}
    bmesh.ops.bisect_plane(bm,geom=list(vs)+list(es)+g,plane_co=np.array(co)/100,plane_no=no,clear_inner=True,dist=1e-6); bmesh.ops.triangulate(bm,faces=bm.faces); bm.to_mesh(o.data); bm.free(); r=arrays(o); bpy.data.objects.remove(o); return r
def clean(P,T):
    T=T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2])]; T=T[np.unique(np.sort(T,1),axis=0,return_index=True)[1]]; u=np.unique(T); b=np.full(len(P),-1); b[u]=np.arange(len(u)); return P[u],b[T]
def split(P,T,co,no,where):
    """adds a line of edges along a plane, for the seams of the painted sheets"""
    o=obj(P,T); bm=bmesh.new(); bm.from_mesh(o.data); g=[f for f in bm.faces if where(np.array(f.calc_center_median())*100)]; bmesh.ops.bisect_plane(bm,geom=list({v for f in g for v in f.verts})+list({e for f in g for e in f.edges})+g,plane_co=np.array(co)/100,plane_no=no,dist=1e-4); bmesh.ops.triangulate(bm,faces=bm.faces); bm.to_mesh(o.data); bm.free(); r=arrays(o); bpy.data.objects.remove(o); return r
def halves(P,T,goal,keep,f,first=5):
    """fewer triangles, the same on both sides, with an edge down the middle"""
    if np.abs(P[:,0]).min()<1: P,T=cut(P,T,(0,0,0),(1,0,0))
    else: P,T=clean(P,T[(P[T][:,:,0]>0).all(1)])
    mid=lambda P:ss(.5,.05,P[:,0]); P,T=slim(P,T,goal*first//2); P,T=slim(P,T,goal//2,np.maximum(keep(P),.9*mid(P))); P,T=clean(P,T); on=P[:,0]<.04; P=snap(P,f); P[on,0]=0
    n=len(P); m=np.where(on,np.arange(n),np.arange(n)+n); P=np.concatenate([P,P*[-1,1,1]]); return clean(P,np.concatenate([T,m[T][:,::-1]]))
def tuck(P,f,past,by=.07):
    """what runs on under the neighbouring part lies a hair deeper"""
    return P-grad(f,P,.15)*(by*ss(0,.35,past))[:,None]
SHORT=2.6
def save(name,P,T,N,W,uv=None,uv2=None,C=None,shapes=None):
    T=T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2])] if uv2 is None else T
    if 'naked' not in name: P=P-np.array([0,0,1.])*(SHORT*ss(147.3,154.,P[:,2]))[:,None]     # the head sits lower on the neck
    o=obj(P,T); me=o.data; me.polygons.foreach_set('use_smooth',np.ones(len(T),bool)); L=T.ravel(); a=me.uv_layers.new(name='UVMap'); a.data.foreach_set('uv',(np.tile([.027,.035],(len(L),1)) if uv is None else uv[L]).astype(np.float32).ravel())
    if uv2 is not None: b=me.uv_layers.new(name='Paint'); b.data.foreach_set('uv',uv2.reshape(-1,2).astype(np.float32).ravel())
    if C is not None: c=me.color_attributes.new('Color','FLOAT_COLOR','POINT'); c.data.foreach_set('color',np.stack([C,C,C,np.ones_like(C)],1).astype(np.float32).ravel()); me.color_attributes.active_color=c
    me.normals_split_custom_set_from_vertices([tuple(map(float,n)) for n in N]) if N is not None else None
    for j in np.where(W.max(0)>0)[0]:
        g=o.vertex_groups.new(name=names[j]); [g.add([int(i)],float(W[i,j]),'REPLACE') for i in np.where(W[:,j]>0)[0]]
    if shapes:
        o.shape_key_add(name='Basis',from_mix=False)
        for k,D in shapes.items(): o.shape_key_add(name=k,from_mix=False).data.foreach_set('co',((P+D)/100).astype(np.float32).ravel())
    o.name=me.name='beard_'+name.split('_')[2] if name.startswith('beard') else name; S_write(o,name,C is not None); bpy.data.objects.remove(o); say(name,len(T))
def S_write(o,name,colour):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); arm.select_set(True); arm.matrix_world.identity(); o.parent=arm; o.matrix_world.identity(); m=o.modifiers.new('Armature','ARMATURE'); m.object=arm
    bpy.ops.export_scene.gltf(filepath=f'{out}/{name}.glb',export_format='GLB',use_selection=True,export_animations=False,export_materials='NONE',export_yup=True,export_try_sparse_sk=False,export_vertex_color='ACTIVE' if colour else 'NONE')
c0,cy,cx=(144.43,.201,.196) if M else (142.46,.209,.332)
def at_neck(P,T,up):
    """cut along the line where the pack's necks meet its bodies, so that collars still fit"""
    for s in(1,-1): P,T=cut(P,T,(0,0,c0-(1.6 if up>0 else 0)),unit(np.array([[-s*cx,-cy,1.]])*up)[0],(lambda v,s=s:v.x*s>=-1e-5))
    return P,T
def snap(P,f,most=.12): d=at(f,P); n=grad(f,P,.08); return P-n*np.clip(d,-most,most)[:,None]
def sheet(a,name): Image.fromarray((np.clip(a[::-1],0,1)*255+.5).astype(np.uint8),'RGBA').save(f'{out}/{name}')
def bleed(im,cov,n):
    """carries the paint a little past the edges of each piece, so that no seam shows"""
    from scipy.ndimage import distance_transform_edt as edt; d,(y,x)=edt(~cov,return_indices=True); g=(d>0)&(d<=n*3); im[g]=im[y[g],x[g]]; cov|=g; return im
from face_moves import mouth_cut,lower_lip,spare,mouth_bag,expressions,web,even_light
BF=body(F,sex,J); one=lambda p:smin(F(p),BF(p),2.)
def seam_even(P): d=np.abs(P[...,2]-(c0+cy*P[...,1]+cx*np.abs(P[...,0]))); return ss(.4,4.,d)
def mesh_normals(P,T,f,w):
    """the hand's own normals, passing into the arm's at the wrist"""
    _,i=np.unique(P.round(4),axis=0,return_inverse=True); i=i.ravel(); a=P[T]; fn=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]); n=np.zeros((i.max()+1,3)); [np.add.at(n,i[T[:,k]],fn) for k in range(3)]; n=unit(n)[i]; k=ss(w+2.5,w+.3,np.abs(P[:,0]))[:,None]; return unit(n*(1-k)+grad(f,P,.15)*k)
PIT=np.array([21.,4.,130.])
def skinned(name,P,T):
    W=weights(P,T,3 if 'gaunt' in name else 6); X=np.abs(P[:,0]); n=lambda b:names.index('PT_'+b)
    if 'gaunt' in name:      # every finger follows its own bones, never its neighbour's
        from handfit import BONES; h=np.load(f'/tmp/ref/handw_{sex}.npz'); d,i=cKDTree(h['P']).query(np.stack([X,P[:,1],P[:,2]],1),4); v=1/(d+.05)**2; H_=(h['W'][i]*v[...,None]).sum(1)/v.sum(1)[:,None]; Z=np.zeros_like(W)
        for s_,sd in((1,'Left'),(-1,'Right')):
            m=P[:,0]*s_>0
            for j,b in enumerate(BONES): Z[m,n(sd+b)]=H_[m,j]
        k=ss(B[sex]['wrist']-.5,B[sex]['wrist']+3.5,X)[:,None]; W=W*(1-k)+Z*k
    if 'body' in name:       # the chest stays with the ribs when the arms reach forward
        k=ss(18.,12.,X)*ss(1.,-4.,P[:,1])*ss(140,134,P[:,2])*(1. if sex=='female' else .7)
        for sd in('Left','Right'):
            for b in('Arm','ForeArm','Shoulder'): g=W[:,n(sd+b)]*k; W[:,n(sd+b)]-=g; W[:,n('Spine3')]+=g
        E=np.unique(np.sort(np.concatenate([T[:,:2],T[:,1:],T[:,[2,0]]]),1),axis=0); c_=np.maximum(np.bincount(E.ravel(),minlength=len(P)),1)[:,None]; m=np.exp(-(((np.stack([X,P[:,1],P[:,2]],1)-PIT)/[9.,12.,10.])**2).sum(1))[:,None]      # arm and chest share the armpit softly, or its skin folds into a dark nick
        for _ in range(200): Z=np.zeros_like(W); np.add.at(Z,E[:,0],W[E[:,1]]); np.add.at(Z,E[:,1],W[E[:,0]]); W=W+.6*m*(Z/c_-W)
    if 'legs' in name:       # the underclothes stay with the hips, so both sides match when one leg steps out
        k=ss(9.,1.,X)*ss(77.,84.,P[:,2])
        for sd in('Left','Right'): g=W[:,n(sd+'UpLeg')]*k; W[:,n(sd+'UpLeg')]-=g; W[:,n('Hips')]+=g
        E=np.unique(np.sort(np.concatenate([T[:,:2],T[:,1:],T[:,[2,0]]]),1),axis=0); c_=np.maximum(np.bincount(E.ravel(),minlength=len(P)),1)[:,None]; m=(ss(74,80,P[:,2])*ss(100,96,P[:,2]))[:,None]
        for _ in range(14): Z=np.zeros_like(W); np.add.at(Z,E[:,0],W[E[:,1]]); np.add.at(Z,E[:,1],W[E[:,0]]); W=W+.6*m*(Z/c_-W)
    q=np.sort(W,1)[:,-4][:,None]; W=np.where(W>=q,W,0); W[W<.01]=0; return W/W.sum(1,keepdims=True)
if 'head' in what:
    nb=lambda p:np.where(p[...,2]<153.,np.minimum(F(p),BF(p)),F(p))
    P,T,N=surface(nb,(0,-13.5,140.5),(13,17,180),.15); P,T=at_neck(P,T,1); say('sculpted',len(T)); ex,ez=K['eye']
    def eyes_(P): X=np.abs(P[:,0]); return np.maximum(np.maximum(np.exp(-((X-ex)/2.9)**4-((P[:,2]-ez-1.)/2.7)**4),.9*np.exp(-(X/3.6)**4-((P[:,2]-158.8)/3.4)**4))*(P[:,1]<-2),.5*ss(1.2,.2,np.abs(P[:,2]-(c0+cy*P[:,1]+cx*X))))
    P,T=halves(P,T,7000,eyes_,nb); P=tuck(P,nb,c0+cy*P[:,1]+cx*np.abs(P[:,0])-P[:,2]); P,T,rim=mouth_cut(P,T,K); N=grad(nb,P,.10); a_=P[T]; fn=np.cross(a_[:,1]-a_[:,0],a_[:,2]-a_[:,0]); vn=np.zeros_like(P); [np.add.at(vn,T[:,i],fn) for i in range(3)]; vn=unit(vn); w_=np.clip(1-eyes_(P),0,1)[:,None]*.35*(np.abs(P[:,0])>.05)[:,None]*(P[:,2]>153)[:,None]; N=unit(N*(1-w_)+vn*w_); q=S.tri_uv(P,T); q=q-(q.mean(1,keepdims=True)>1); q=np.clip(q,.0015,.9985); W=weights(P,T); h=ss(1.6,.2,prof(P[:,1],K['under'])-P[:,2])*(P[:,1]<K['ear'][1]+1.5)+ss(158,161,P[:,2])*(P[:,1]>=K['ear'][1]+1.5); hi=names.index('PT_Head'); W=W*(1-h)[:,None]; W[:,hi]+=h; W[W<.01]=0; W/=W.sum(1,keepdims=True)
    r_=np.argsort(np.hypot(P[:,0],P[:,1]-1.5)[T].mean(1)); im,cov=S.raster(q[r_],np.concatenate([P,N,shade(nb,P,N)[:,None]],1)[T][r_]); im=bleed(im,cov,6); 
    dark,white=spare(cov,2); n0=len(P); P2,T2,N2,Q2,side=mouth_bag(P,K,dark,white); D=expressions(np.concatenate([P,P2]),K,sex,np.r_[lower_lip(P,T,rim),side],n0); w_b=web(T,P,K,D); print('threads between the lips taken out:',w_b.sum()); T=T[~w_b]; q=q[~w_b]; W2=np.zeros((len(P2),W.shape[1])); W2[:,hi]=1; import faces; A_=np.concatenate([P,P2]); AN=np.concatenate([N,N2])
    import pickle; pickle.dump(dict(P=P,T=T,N=N,W=W,q=q,P2=P2,T2=T2,N2=N2,Q2=Q2,W2=W2,D=D,n0=n0,cov=cov,pix=im[cov],dark=dark,white=white,names=names),open(f'/tmp/ref/head_{sex}.pkl','wb')); say('kept')
if 'head' in what or 'faces' in what:      # the eight faces from the one head: each its own shape and its own painted sheet
    import pickle,faces; k_=pickle.load(open(f'/tmp/ref/head_{sex}.pkl','rb')); names=k_['names']; n0=k_['n0']; cov=k_['cov']; px=k_['pix']; A_=np.concatenate([k_['P'],k_['P2']]); AN=np.concatenate([k_['N'],k_['N2']]); T_=np.concatenate([k_['T'],k_['T2']+n0]); W_=np.concatenate([k_['W'],k_['W2']]); Q2_=np.concatenate([k_['q'],k_['Q2']])+np.array([2,0]); e=seam_even(px[:,:3])[:,None]; only=[int(w[4:]) for w in what if w[:4]=='only'] or range(8)
    for i_ in only:
        w_=lambda p,i_=i_:faces.shape(p,sex,i_,K); Q_=w_(A_); D_={k:w_(A_+d)-Q_ for k,d in k_['D'].items()}; D_['Masked']=faces.masked(Q_,sex,SHORT,n0)
        save(f'head_{sex}_{i_}',Q_,T_,faces.turned(A_,AN,w_),W_,None,Q2_,None,D_); even_light(f'{out}/head_{sex}_{i_}.glb',[((s_[1]+12)/S.TW,(s_[0]+12)/S.TH) for s_ in(k_['dark'],k_['white'])])
        mk=np.zeros((S.TH,S.TW,4),np.float32); pt=np.ones((S.TH,S.TW,4),np.float32)*np.float32([.78,0,0,0]); a,b=paint(K,sex,px[:,:3],px[:,3:6],px[:,6],i_); mk[cov]=a; pt[cov]=b*e+np.array([.78,0,0,0])*(1-e)
        for (y_,x_),m_,p_ in((k_['dark'],[0,0,0,.8],[.06,0,0,0]),(k_['white'],[0,0,1,0],[.70,0,0,0])): mk[y_:y_+24,x_:x_+24]=m_; pt[y_:y_+24,x_:x_+24]=p_
        t_=f'_{i_}' if i_ else ''; sheet(mk,f'face_{sex}_mask{t_}.png'); sheet(pt,f'face_{sex}_paint{t_}.png'); say('painted',i_)
hw=[w for w in what if w.startswith('hair')]      # hair, or some of it: hair:1,2,b4 (b for beards)
if hw:
    import styles; pick=hw[0].split(':')[1].split(',') if ':' in hw[0] else [str(i) for i in styles.HAIR[sex]]+['b%d'%i for i in styles.BEARD]*M
    todo=[(f'beard_0_{i[1:]}',styles.BEARD[int(i[1:])],1800) if i[0]=='b' else (f'hair_{sex}_{i}',styles.HAIR[sex][int(i)],2600) for i in pick]
    for name,g,goal in todo:
        s=Locks(F); g(s,K); a,b=slim(s.P[0],s.T[0],goal); i=cKDTree(s.P[0]).query(a)[1]; s.P[0]=a; s.C[0]=s.C[0][i]; s.U[0]=s.U[0][i]; d=len(a); s.T[0]=b; k=d
        for j in range(1,len(s.P)): s.T[j]=s.T[j]-s.T[j].min()+k; k+=len(s.P[j])
        P,T,C,U=s.done(); W=np.zeros((len(P),len(names))); W[:,names.index('PT_Head')]=1; save(name,P,T,None,W,U,None,C)
        if name.startswith('beard'):     # every beard follows each face
            import faces
            for i_ in range(0,8): save(name.replace('_0_',f'_{i_}_'),faces.shape(P,sex,i_,K),T,None,W,U,None,C)
def fists(P,h,W):
    """the closed fist of each hand, as a shape (Fist_L, Fist_R)"""
    m=np.array([-1,1,1.]); L=P[:,0]>0; r={}
    for k,on,s in(('Fist_L',L,1),('Fist_R',~L,m)): D=np.zeros_like(P); D[on]=fistshape.fitted(*h,P[on]*s,W[on],names,sex,'Left' if k=='Fist_L' else 'Right')*s; r[k]=D
    return r
if 'body' in what:
    q=B[sex]; w,ank=q['wrist'],q['ankle']; ft=foot(sex,J); cv=np.zeros((2048,2048),bool); keep=(S.TW,S.TH); S.TW=S.TH=2048; nbt=lambda p:np.minimum(BF(p),np.where(p[...,2]>147,F(p),9.))
    P,T,_=surface(BF,(0,-18,ank-2.),(w+1.5,21,152),.42); say('body',len(T)); jobs=[]
    A,B_=at_neck(P,T,-1); A,B_=cut(A,B_,(w,0,0),(-1,0,0),lambda v:v.x>0); A,B_=cut(A,B_,(-w,0,0),(1,0,0),lambda v:v.x<0); jobs.append(('naked_body_01',*cut(A,B_,(0,0,100.),(0,0,1)),6200 if sex=='male' else 7400,BF)); A,B_=cut(P,T,(0,0,101.6),(0,0,-1)); jobs.append(('naked_legs_01',*cut(A,B_,(0,0,ank),(0,0,1)),3400,BF))
    fb=lambda p:np.where(p[...,2]>ank-1.,ft(p)*ss(ank+1,ank-1,p[...,2])+BF(p)*ss(ank-1,ank+1,p[...,2]),ft(p)); P,T,_=surface(fb,(0,-20,-1),(17,12,ank+1.5),.24); jobs.append(('naked_boots_01',*cut(P,T,(0,0,ank+1.),(0,0,-1)),2600,fb))
    import packhand; P,T,W_=packhand.fit(sex,BF); np.savez(f'/tmp/ref/handw_{sex}.npz',P=P,W=W_); import fistshape; h0=(P,T,fistshape.shape(P,W_,packhand.OWN,sex,T)[0]); ha=np.array([0]); P=np.concatenate([P,P*[-1,1,1]]); T=np.concatenate([T,T[:,::-1]+len(P)//2]); jobs.append(('naked_gauntlets_s_01',P,T,0,BF))
    edge_near=lambda name,P:np.maximum.reduce([ss(1.2,.2,np.abs(P[:,2]-(c0+cy*P[:,1]+cx*np.abs(P[:,0]))))*(np.abs(P[:,0])<13),ss(1.,.2,np.abs(P[:,2]-100))*(np.abs(P[:,0])<20),ss(.8,.1,np.abs(P[:,2]-ank)),ss(.8,.1,np.abs(np.abs(P[:,0])-w))])
    im=np.zeros((2048,2048,7),np.float32)
    for name,P,T,goal,f in jobs:
        if goal: P,T=halves(P,T,goal,lambda P:np.maximum(.95*np.exp(-(linen(P,sex)/.7)**2),.7*edge_near(name,P)),f)
        past={'naked_legs_01':P[:,2]-100,'naked_boots_01':P[:,2]-ank,'naked_gauntlets_s_01':w-np.abs(P[:,0])}.get(name); P=P if past is None or not goal else tuck(P,f,past)
        A=[np.array(J[k]) for k in('LeftArm','LeftForeArm','LeftHand','LeftHandMiddle1','LeftHandMiddle3')]; A=[a.copy() for a in A]; A[3][1]=A[4][1]=6.6; kn,hp=np.array(J['LeftLeg']),np.array(J['LeftUpLeg']); sx=np.array([1,1,1.])
        for s_ in(1,-1):
            m=np.array([s_,1,1.])
            if name in('naked_body_01','naked_gauntlets_s_01'):
                for a,b in zip(A[:-1],A[1:]): d=unit((b-a)[None])[0]; P,T=split(P,T,a*m,np.array([-d[1]*s_,d[0],0]),lambda c,a=a,b=b:(a[0]-(4 if a is A[0] else 0))<c[0]*s_<(b[0]+(9 if b is A[-1] else 0)) and c[2]<np.interp(c[0]*s_,[q_[0] for q_ in A],[q_[2] for q_ in A]) and c[2]>120)
            else:
                P,T=split(P,T,kn*m,np.array([1.,0,0]),lambda c:c[0]*s_>0 and c[1]>1 and c[2]<kn[2]); d=hp-kn; P,T=split(P,T,kn*m,unit(np.array([[d[2],0,-d[0]*s_]]))[0],lambda c:c[0]*s_>0 and c[1]>0 and kn[2]<c[2]<hp[2]+2)
        N=grad(f,P,.15) if goal else mesh_normals(P,T,BF,w); ch=S.chart(P[T].mean(1),JM); c_=P[T].mean(1); ch=np.where((np.abs(c_[:,0])>(13. if M else 10.6))&(c_[:,2]>133.5)&(ch==2),np.where(c_[:,0]>0,0,1),ch); u=S.body_tri_uv(P,T,ch,JM); a3=np.linalg.norm(np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]]),axis=1); sp=np.ptp(u,axis=1).max(1); e3=np.linalg.norm(P[T]-P[T[:,[1,2,0]]],axis=2).max(1); bad=np.argsort(-sp/(e3+.3))[:4]; print('widest on the sheet',[(ch[b],P[T[b]].mean(0).round(1).tolist(),sp[b].round(3),e3[b].round(2)) for b in bad]); save(f'pt_{sex}_armor_{name}',P,T,N,skinned(name,P,T),None,u+np.array([3,0]),None,fists(P,h0,skinned(name,P,T)) if 'gauntlets' in name else None); fistshape.finish(f'{out}/pt_{sex}_armor_{name}.glb',*h0,sex) if 'gauntlets' in name else None; o=shade(f,P,N,(.5,1.2,2.6)) if goal else np.full(len(P),.9); 
        for k_,(v0,v1,u0,u1) in enumerate(((0,.25,0,1),(.25,.5,0,1),(.5,.75,0,1),(.75,1,0,.5),(.75,1,.5,1))):   # each piece stays in its own corner of the sheet
            if (ch==k_).any(): a,c=S.raster(u[ch==k_],np.concatenate([P,N,o[:,None]],1)[T][ch==k_]); r_=np.zeros_like(c); r_[int(v0*2048):int(v1*2048),int(u0*2048):int(u1*2048)]=1; c&=r_; im[c]=a[c]; cv|=c
    S.TW,S.TH=keep; im=bleed(im,cv,8); p=im[...,:3]; n=im[...,3:6]; o=im[...,6]; X=np.abs(p[...,0]); Z=p[...,2]
    g=lambda c,r:np.exp(-(((np.stack([X,p[...,1],Z],-1)-np.array(c))/r)**2).sum(-1)); li=.66+.38*np.clip(o,0,1)**.9+.07*np.clip(n[...,2],-1,1)-.06*ss(-.2,-.9,n[...,2]); fl=.34*g(np.array(J['LeftForeArm'])+[0,4,0],4.)+.32*g((9.6,-4,J['LeftLeg'][2]),4.)+.35*ss(4,0,Z)+.22*g((13,3,142),(6,8,4))
    q3=np.stack([X,p[...,1],Z],-1); up=ss(.1,.6,n[...,2])
    for f_ in('Index','Middle','Ring','Pinky','Thumb'):
        a,b_,c=(np.array(J['LeftHand%s%d'%(f_,i)]) for i in(1,2,3)); tip=c+(c-b_)*.74
        for j,w_ in((a,.5),(b_,.45),(c,.3)): fl+=w_*g(j,1.1)*up
        continue
        dd=np.linalg.norm((q3-tip)/np.array([1.0,.55,1.4]),axis=-1); top=ss(.2,.5,n[...,2]); nail=ss(1.05,.88,dd)*top; li+=.10*nail-.22*G((dd-1.)/.13)*top; fl+=.2*nail
    from scipy.ndimage import zoom; ps,ns=p[::4,::4].reshape(-1,3).copy(),n[::4,::4].reshape(-1,3); ps[:,0]=np.abs(ps[:,0]); mu=np.where(ps[:,2]>100,bodybase.muscles(ps,ns),0).reshape(512,512); li+=(.13 if M else .035)*np.clip(zoom(mu,4,order=1),-1,.5)     # a little shade in the grooves
    k=ss(B[sex]['wrist']+1.,B[sex]['wrist']+5.,X); li=li*(1-k)+k*np.clip(li,.93,.99); fl=fl*(1-k)+k*.12      # the fingers share one strip of the sheet: plain skin there
    if M: dd=np.hypot(X-8.8,Z-126.6); nip=ss(1.15,.8,dd)*ss(-.2,-.5,n[...,1])*(X<20); li-=.16*nip; fl+=.6*nip
    e=seam_even(p); li=li*e+.975*(1-e); fl=fl*e; l=linen(p,sex); on=ss(-.10,.10,l); fl*=1-on; li=li*(1-on)+on*(.92+.7*(li-.97)-(.16*G((l-2.6)/.13) if M else 0))
    sheet(np.stack([np.clip(li,0,1.25)/1.25,np.clip(fl,0,1),np.clip(.5+l/2,0,1),np.ones_like(li)],-1),f'body_{sex}_paint.png'); say('body painted')
