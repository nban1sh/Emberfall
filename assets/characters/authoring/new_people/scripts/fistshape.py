"""The closed fist: where each finger bone points (the game's bare_fist.gd does the same), and a 'Fist' shape that gives the
closed hand its knuckles, straight fingers and slim thumb, which plain bone bending can't.
Hand frame: f toward the knuckles, g toward the index side, p out of the palm. Learnt from: knuckle, middle and end joints
bend about 85, 105 and 65 degrees; the middle knuckle stands highest in one arc; fingers lie side by side; the thumb slopes over index and middle."""
import json,numpy as np
from sdf import ss
from handfit import BONES
u_=lambda v:v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-9)
FING=('Index','Middle','Ring'); ANG=(82.,186.,256.); LEAN={'Index':-.12,'Middle':0.,'Ring':.08}; THUMB=((.86,-.17,.44),(-.03,-.82,.56),(-.38,-.90,-.20))
WIDE={'male':dict(finger=(1.32,1.20,1.08,.86),gap=2.42,thumb=(2.05,1.36,1.32,1.10),knuckle=1.42),'female':dict(finger=(1.20,1.08,.96,.78),gap=2.16,thumb=(1.85,1.20,1.16,.96),knuckle=1.28)}
def rot(a,b):
    a,b=u_(a),u_(b); v=np.cross(a,b); c=a@b; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
def frame(sex):
    J={k[8:]:np.array(v) for k,v in json.load(open(f'/tmp/ref/J_{sex}.json')).items() if k.startswith('LeftHand')}; w=J['']; f=J['Middle1']-w; L=np.linalg.norm(f); f=f/L; g=J['Index1']-J['Ring1']; g-=f*(g@f); g/=np.linalg.norm(g); t=J['Thumb2']-w; p=u_(t-f*(t@f)-g*(t@g)); R=np.stack([f,g,p]); return w,R,{k:R@(v-w) for k,v in J.items() if k},L
def pose(sex):
    """the bones closed: {bone: (turn, joint at rest, joint closed)} in the hand frame, and the closed joints of every digit"""
    w,R,J,L=frame(sex); q=WIDE[sex]; out={}; chain={}; k=L/10.6
    for n in FING:
        a=[J[n+str(i)] for i in(1,2,3)]; l=[np.linalg.norm(a[1]-a[0]),np.linalg.norm(a[2]-a[1])]; d0=[u_(a[1]-a[0]),u_(a[2]-a[1])]; d0.append(d0[1]); side={'Index':1,'Middle':0,'Ring':-1}[n]*q['gap']; pos=a[0]; T=np.eye(3); pts=[pos]
        lean=LEAN[n]          # the fingers close up side by side
        for i,an in enumerate(ANG):
            r=np.radians(an); to=np.array([np.cos(r),lean if i==0 else 0.,np.sin(r)]); T=rot(T@d0[i],to)@T; out[f'Hand{n}{i+1}']=(T,a[i],pos); pos=pos+u_(to)*(l[i] if i<2 else l[1]*.62); pts.append(pos)
        chain[n]=np.array(pts)
    mid=chain['Middle'].copy(); ls=np.mean([np.linalg.norm(chain[n][2]-chain[n][1]) for n in FING])
    for n,df,dp,sh in(('Index',-.38,-.05,.97),('Middle',0,0,1.),('Ring',-.42,-.08,.96)):
        c=chain[n]; c[0]=[mid[0][0]+df*1.5,c[0][1]*.5+c[1][1]*.5,mid[0][2]+.1]; top=[mid[1][0]-.35+df,c[1][1],mid[1][2]+dp-.1]; c[1]=top; c[2]=[top[0]-ls*sh,c[1][1]*.97,top[2]-.25]; c[3]=[c[2][0]-.30,c[2][1],c[2][2]-2.7]
    t=[J['Thumb%d'%i] for i in(1,2,3)]; l=[np.linalg.norm(t[1]-t[0]),np.linalg.norm(t[2]-t[1])]; ix,md=chain['Index'],chain['Middle']; front=max(ix[1][2],md[1][2])+q['finger'][1]*.95+q['thumb'][2]*.9
    m=np.array([0,q['gap']+q['finger'][1]*.75+q['thumb'][1]*.75,ix[1][2]*.93]); dy,dz=m[1]-t[0][1],m[2]-t[0][2]; r2=l[0]**2-dy**2-dz**2; m[0]=t[0][0]+np.sqrt(max(r2,.3*l[0]**2)); m=t[0]+u_(m-t[0])*l[0]
    m=np.array([ix[1][0]-2.45*k,min(m[1],q['gap']+q['finger'][1]*.8+q['thumb'][1]*.45),ix[1][2]*.98])
    ip=np.array([m[0]-.10,0,front-.12]); dz=ip[2]-m[2]; dy=np.sqrt(max(l[1]**2-(ip[0]-m[0])**2-dz**2,.2)); ip[1]=m[1]-dy; tip=ip+u_(np.array([-.42,-1.,-.22]))*l[1]*.74
    pts=[t[0],m,ip,tip]; d0=[u_(t[1]-t[0]),u_(t[2]-t[1])]; d0.append(d0[1]); T=np.eye(3); pos=t[0]
    for i in range(3): to=u_(np.array(THUMB[i])); T=rot(T@d0[i],to)@T; out[f'HandThumb{i+1}']=(T,t[i],pos); pos=pos+to*(l[i] if i<2 else 0)
    pts[0]=np.array([3.5*k,2.45*k,1.75*k]); chain['Thumb']=np.array(pts); p=[J['Pinky%d'%i] for i in(1,2,3)]; c=chain['Ring']; o=np.array([[-.95,-q['gap']*.95,0.],[-.75,-q['gap']*.92,-.25],[.2,-q['gap']*.90,-.15],[.25,-q['gap']*.90,0]])*[k,1,1]; chain['Pinky']=c+o; return out,chain,(w,R,J,L)
def cone(p,a,b,ra,rb):
    d=b-a; l=np.linalg.norm(d); t=np.clip(((p-a)@d)/(l*l),0,1); return np.linalg.norm(p-a-t[:,None]*d,axis=1)-(ra+(rb-ra)*t)
def smin(a,b,k): h=np.clip(.5+.5*(b-a)/k,0,1); return b+(a-b)*h-k*h*(1-h)
def digit(p,c,r):
    d=cone(p,c[0],c[1],r[0],r[1])
    for i in(1,2): d=smin(d,cone(p,c[i],c[i+1],r[i],r[i+1]),.25)
    return d
def palm(p,sex,ch,J,L):
    q=WIDE[sex]; k=L/10.6; d=np.full(len(p),9.); r=q['knuckle']
    for n,s in(('Index',1),('Middle',.35),('Ring',-.35),('Pinky',-1)):
        b=ch[n][0]; a=np.array([1.2*k,s*1.55*k,.35*k]); d=smin(d,cone(p,a,b+[-.2,0,.25],1.75*k,r),1.0); d=smin(d,cone(p,a+[0,0,1.0*k],b*[.8,1,1]+[0,0,1.8*k],1.6*k,1.3*k),.9)
    return smin(d,cone(p,np.array([5.6,2.5,2.0])*k,np.array([8.7,2.3,2.7])*k,1.5*k,1.4*k),.7)
def skin(P,W,sex,out,inv=False):
    """bone bending as the game does it: P in the hand frame, W columns as BONES"""
    M=np.zeros((len(P),3,3)); t=np.zeros((len(P),3))
    for j,b in enumerate(BONES):
        T,a,c=out.get(b,(np.eye(3),np.zeros(3),np.zeros(3))); M+=W[:,j,None,None]*T; t+=W[:,j,None]*(c-T@a)
    return M,t
def shape(P,W,own,sex,T=None,log=False):
    """P: points of the left hand (cm, skeleton space), W: weights on BONES, own: the digit each is on (0 index .. 3 pinky, 4 thumb, -1 palm). Returns the closed hand and the change to make at rest."""
    out,ch,(w,R,J,L)=pose(sex); Q=(P-w)@R.T; M,t=skin(Q,W,sex,out); C=np.einsum('nij,nj->ni',M,Q)+t; q=WIDE[sex]; names=['Index','Middle','Ring','Pinky','Thumb']; k=L/10.6
    ra={n:np.array(q['finger'])*({'Pinky':.86,'Ring':.97}.get(n,1.)) for n in names[:4]}; ra['Thumb']=np.array(q['thumb'])
    near=ss(1.0,4.2,Q[:,0]); h=.03; outer=sum(W[:,BONES.index(f'Hand{n}{i}')] for n in('Index','Middle','Ring','Thumb') for i in(2,3))>.5
    # start: every digit laid whole on its closed line (the little finger, which shares the ring finger's bones, on its own)
    X=C.copy()
    for i,n in enumerate(names):
        c=ch[n]; r=[J[n+str(j)] for j in(1,2,3)]; d0=[u_(r[1]-r[0]),u_(r[2]-r[1]),u_(r[2]-r[1])]; TT=np.eye(3); o2=dict(out)
        for j in range(3): TT=rot(TT@d0[j],c[j+1]-c[j])@TT; o2['Hand%s%d'%({'Pinky':'Ring'}.get(n,n),j+1)]=(TT,r[j],c[j])
        m=own==i; m2,t2=skin(Q[m],W[m],sex,o2); X[m]=np.einsum('nij,nj->ni',m2,Q[m])+t2
    def F(p):
        d=palm(p,sex,ch,J,L); D=np.stack([digit(p,ch[n],ra[n]) for n in names],1); al=d
        for i in range(5): al=smin(al,D[:,i],.35 if i<4 else .5)
        return al,D
    def f(p):
        al,D=F(p); o=D[np.arange(len(p)),np.maximum(own,0)]; return np.where(own>=0,np.where(outer,o,smin(o,palm(p,sex,ch,J,L),.4)),al)
    if T is not None:
        import scipy.sparse as sp; e=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]); A=sp.coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),(len(P),)*2).tocsr(); A=((A+A.T)>0).astype(float); A=sp.diags(1/np.maximum(np.asarray(A.sum(1)).ravel(),1))@A
    for it in range(20):
        if T is not None and it<17: X=X+(A@X-X)*((.35 if it<12 else .15)*near)[:,None]
        v=f(X); g=np.stack([f(X+h*e)-f(X-h*e) for e in np.eye(3)],1)/(2*h); X=X-(g/(np.linalg.norm(g,axis=1,keepdims=True)+1e-3))*np.clip(v,-.35,.35)[:,None]*(near*.9)[:,None]
    D=np.einsum('nij,nj->ni',np.linalg.inv(M+1e-6*np.eye(3)),X-C); D=np.where(np.linalg.norm(D,axis=1,keepdims=True)>4,0,D); return X,D@R,C,ch
def fitted(P0,T0,X0,P,W,names,sex,side='Left'):
    """the change at rest that brings the finished hand, with the weights it really has, to the closed shape X0"""
    out,_,(w,R,J,L)=pose(sex); X=carried(P0,T0,X0,P); w9=np.zeros((len(P),len(BONES)))
    for j,b in enumerate(BONES[1:],1):
        i=[k for k,n in enumerate(names) if n.endswith(side+b)]; w9[:,j]=W[:,i].sum(1)
    w9[:,0]=1-w9[:,1:].sum(1); Q=(P-w)@R.T; M,t=skin(Q,w9,sex,out); D=np.einsum('nij,nj->ni',np.linalg.pinv(M,rcond=.05),X-np.einsum('nij,nj->ni',M,Q)-t); return D@R
def finish(path,P0,T0,X0,sex):
    """writes the closed shapes into the finished file, worked out from the points, weights and normals it really holds, so the game shows exactly X0, lit as X0"""
    import struct
    b=bytearray(open(path,'rb').read()); n=struct.unpack('<I',b[12:16])[0]; js=json.loads(b[20:20+n]); o=20+n+8; ty={5126:np.float32,5123:np.uint16,5121:np.uint8,5125:np.uint32}; nc={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
    def arr(i):
        a=js['accessors'][i]; v=js['bufferViews'][a['bufferView']]; assert 'sparse' not in a and 'byteStride' not in v; t=ty[a['componentType']]; c=nc[a['type']]; x=np.frombuffer(b,t,a['count']*c,o+v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,c); return x
    me=js['meshes'][0]; tn=me['extras']['targetNames']; joints=[js['nodes'][j]['name'] for j in js['skins'][0]['joints']]; up=lambda v:np.stack([v[:,0],-v[:,2],v[:,1]],1); gl=lambda v:np.stack([v[:,0],v[:,2],-v[:,1]],1).astype(np.float32); out,_,(w,R,J,L)=pose(sex)
    for pr in me['primitives']:
        at=pr['attributes']; P=up(arr(at['POSITION']).astype(float))*100; N=up(arr(at['NORMAL']).astype(float)); F=arr(pr['indices']).reshape(-1,3).astype(int); Wt=arr(at['WEIGHTS_0']).astype(float); Jt=arr(at['JOINTS_0']).astype(int); Wt=Wt/Wt.sum(1,keepdims=True)
        for tname,sd,s in(('Fist_L','Left',1),('Fist_R','Right',-1)):
            tg=pr['targets'][tn.index(tname)]; on=P[:,0]*s>0; m=np.array([s,1,1.]); p=P[on]*m; X=carried(P0,T0,X0,p); w9=np.zeros((len(p),len(BONES)))
            for j,q in enumerate(BONES[1:],1): i=[k for k,x in enumerate(joints) if x.endswith(sd+q)]; w9[:,j]=(Wt[on]*np.isin(Jt[on],i)).sum(1)
            w9[:,0]=1-w9.sum(1); Q=(p-w)@R.T; M,t=skin(Q,w9,sex,out); I=np.linalg.pinv(M,rcond=.05); D=np.zeros_like(P); D[on]=(np.einsum('nij,nj->ni',I,X-np.einsum('nij,nj->ni',M,Q)-t)@R)*m
            new=np.full(len(P),-1); new[on]=np.arange(on.sum()); f=new[F[on[F].all(1)]]; f=f if s>0 else f[:,::-1]; _,i=np.unique(p.round(3),axis=0,return_inverse=True); i=i.ravel(); a=X[f]; fn=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]); nn=np.zeros((i.max()+1,3)); [np.add.at(nn,i[f[:,k]],fn) for k in range(3)]; nn=u_(nn)[i]
            z=u_(np.einsum('nij,nj->ni',I,nn))@R; k=ss(1.,4.,Q[:,0])[:,None]; nb=N[on]*m; z=u_(z*k+nb*(1-k)); E=np.zeros_like(P); E[on]=(z-nb)*m
            err=np.linalg.norm(np.einsum('nij,nj->ni',M,Q+(D[on]*m)@R.T)+t-X,axis=1); print('fist',tname,'farthest from its shape (cm)',err.max().round(3))
            for key,v in(('POSITION',gl(D/100)),('NORMAL',gl(E))):
                ac=js['accessors'][tg[key]]; bv=js['bufferViews'][ac['bufferView']]; assert 'sparse' not in ac; q=o+bv.get('byteOffset',0)+ac.get('byteOffset',0); b[q:q+v.nbytes]=v.tobytes()
                if 'min' in ac: ac['min'],ac['max']=v.min(0).tolist(),v.max(0).tolist()
    h=json.dumps(js,separators=(',',':')).encode(); h+=b' '*(-len(h)%4); body=bytes(b[20+n:]); open(path,'wb').write(b[:8]+struct.pack('<I',20+len(h)+len(body))+struct.pack('<I',len(h))+b'JSON'+h+body)
def carried(P0,T0,D,P):
    """the change for points added since on the edges of the first triangles"""
    from scipy.spatial import cKDTree
    d,i=cKDTree(P0).query(P); out=D[i].copy(); e=np.unique(np.sort(np.concatenate([T0[:,[0,1]],T0[:,[1,2]],T0[:,[2,0]]]),1),axis=0); a,b=P0[e[:,0]],P0[e[:,1]]; v=b-a
    for j in np.where(d>1e-3)[0]:
        t=np.clip(((P[j]-a)*v).sum(1)/((v*v).sum(1)+1e-9),0,1); k=np.linalg.norm(a+v*t[:,None]-P[j],axis=1).argmin(); out[j]=D[e[k,0]]*(1-t[k])+D[e[k,1]]*t[k]
    return out
if __name__=='__main__':
    import view,packhand,bodybase; m=view.begin()
    for r,s in enumerate(('male','female')):
        P,T,W=packhand.fit(s,bodybase.skin(s)); w0=P[np.abs(P[:,0]-pose(s)[2][0][0]-0.3)<.7]; print('wrist',s,np.ptp(w0,axis=0).round(2)); own=packhand.OWN; X,D,C,ch=shape(P,W,own,s,T)
        for n,c in ch.items(): print(s,n,c.round(1).tolist())
        for c,V in enumerate((C,X)):
            for i,a in enumerate((0,180,70,-60)):   # back, palm, thumb side, little finger side
                a_=np.radians(a); f,g,p=V[:,0],V[:,1],V[:,2]; view.add(m,np.stack([g*np.cos(a_)+p*np.sin(a_),p*np.cos(a_)-g*np.sin(a_),f],1),T,np.tile([.6,.42,.33],(len(V),1)),((i+c*4)*15,0,-r*18))
    view.shot('/tmp/ref/fs.jpg',2000,640,52,-3,120)
