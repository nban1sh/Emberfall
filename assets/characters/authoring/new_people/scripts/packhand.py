"""The hands: the modelled low-poly hand of Blender's Human Base Meshes (CC0), kept point for point.
Each part of each finger is turned and stretched onto the finger bones of the game's skeleton; the wrist is drawn onto the arm."""
import json,sys,numpy as np
from scipy.interpolate import RBFInterpolator
from sdf import ss
from handfit import BONES
u_=lambda v:v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-9)
SETS=dict(Index=(278,283,282),Middle=(277,279,272),Ring=(280,274,275),Pinky=(281,286,276),Thumb=(288,285,284))
# overall size, extra thickness of the fingers, and how far each finger runs past its last joint
SIZE={'male':dict(s=.93,fat=1.10,side=1.14,ball=2.0,end=dict(Thumb=2.9,Index=2.35,Middle=2.45,Ring=2.35,Pinky=2.0)),'female':dict(s=.83,fat=1.08,side=1.28,ball=2.2,end=dict(Thumb=2.6,Index=2.2,Middle=2.3,Ring=2.2,Pinky=1.85))}
def rot(a,b):
    a,b=u_(a),u_(b); v=np.cross(a,b); c=a@b; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
def source():
    z=np.load('/tmp/ref/hsty.npz'); P=np.stack([-z['P'][:,2],-z['P'][:,0],-z['P'][:,1]],1); return P,z['F'][:,::-1],z['S']
def pack():
    P,F,S=source(); of=lambda k:np.unique(F[S==k]); ring=lambda a,b:np.intersect1d(of(a),of(b)); own=np.full(len(P),-1); J={}
    for k,(f,(a,b,c)) in enumerate(SETS.items()):
        j2,j3=P[ring(a,b)].mean(0),P[ring(b,c)].mean(0); tip=P[of(c)]; J[f]=(j2,j3,tip[((tip-j3)@u_(j3-j2)).argmax()],P[ring(a,273)].mean(0))
        for q in(a,b,c): own[of(q)]=k
    x0=np.median(P[of(262)][:,0]); wc=P[np.abs(P[:,0]-x0)<.9]; F=F[S!=287]; return P,np.concatenate([F[:,[0,1,2]],F[F[:,2]!=F[:,3]][:,[0,2,3]]]),own,J,(wc.max(0)+wc.min(0))/2

def fit(sex,arm=None,log=False):
    P,F,own,Q_,wc=pack()
    P=P-wc; Q_={f:[a-wc for a in v] for f,v in Q_.items()}; wc=wc*0.; q=SIZE[sex]; s=q['s']; J={k[8:]:np.array(v) for k,v in json.load(open(f'/tmp/ref/J_{sex}.json')).items() if k.startswith('LeftHand')}; w=J[''][0]
    src={}; dst={}
    R=[J['Ring%d'%i] for i in(1,2,3)]; J['Pinky1'],J['Pinky2'],J['Pinky3']=R[0]+[-.6,1.9,-.35],R[1]+[-.8,1.9,-.35],R[2]+[-1.3,1.85,-.3]     # bends with the ring finger's bones
    for f,(a,b,c) in SETS.items():
        j2,j3,tip,web=Q_[f]; d=[J[f+'%d'%i] for i in(1,2,3)]
        j1=j2+u_(web-j2)*np.linalg.norm(d[1]-d[0])/s*(1. if f!='Thumb' else .9); src[f]=np.array([j1,j2,j3,tip]); dst[f]=np.array(d+[d[2]+u_(u_(d[2]-d[1])+.35*u_(d[1]-d[0]))*q['end'][f]])
        if log: print(sex,f,'source',(np.linalg.norm(np.diff(src[f],axis=0),axis=1)*s).round(1),'game',np.linalg.norm(np.diff(dst[f],axis=0),axis=1).round(1))
    wt=J[''].copy()
    # the palm: bent softly so the wrist and the knuckles land where the game has them
    A,B=[wc,wc-[3,0,0]],[wt,wt-[3*s,0,0]]
    for f in SETS:
        d=rot(src[f][1]-src[f][0],dst[f][1]-dst[f][0])
        for o in([0,0,0],[0,0,1.2],[0,0,-1.6]): A.append(src[f][0]+o); B.append(dst[f][0]+d@(np.array(o)*s))
    for o in([0,2.4,0],[0,-2.4,0],[0,0,1.7],[0,0,-1.7]): A.append(wc+o); B.append(wt+np.array(o)*s)
    A,B=np.array(A),np.array(B); palm=RBFInterpolator(A,B-A,kernel='linear',degree=1,smoothing=.02)(P)+P
    out=palm.copy(); W=np.zeros((len(P),len(BONES))); W[:,0]=1.; near=[]
    for k,f in enumerate(SETS):
        a,b=src[f],dst[f]; la,lb=np.linalg.norm(np.diff(a,axis=0),axis=1),np.linalg.norm(np.diff(b,axis=0),axis=1); X=[]
        for i in range(3):
            da,db=u_(a[i+1]-a[i]),u_(b[i+1]-b[i]); r=rot(da,db); v=P-a[i]; al=v@da; X.append((b[i]+np.outer(al*lb[i]/la[i],db)+((v-np.outer(al,da))@r.T)*s*q['fat']*([1,q['side'],1] if f!='Thumb' else 1.),al))
        t2=ss(-.75,.75,X[1][1]); t3=ss(-.65,.65,X[2][1]); G=X[0][0]*(1-t2)[:,None]+(X[1][0]*(1-t3)[:,None]+X[2][0]*t3[:,None])*t2[:,None]
        side=np.linalg.norm(np.cross(P-a[0],u_(a[1]-a[0])),axis=1); lim=1.0 if k else 1.4; g=ss(-.9,1.6,X[0][1])*np.where(own==k,1.,ss(lim+.9,lim,side)*(own==-1)); webt=ss(-1.4 if k else -2.6,1.0,X[0][1])*np.where(own==k,1.,ss(lim+.9,lim,side)*(own==-1))
        out=out*(1-g)[:,None]+G*g[:,None]; n='Ring' if f=='Pinky' else f; c=[BONES.index(f'Hand{n}{i}') for i in(1,2,3)]; W*=(1-webt)[:,None]; W[:,c[0]]+=webt*(1-t2); W[:,c[1]]+=webt*t2*(1-t3); W[:,c[2]]+=webt*t2*t3
    # even out the bends of the palm: its shape is the pack's, only softly moved
    e=np.concatenate([F[:,[i,(i+1)%3]] for i in range(3)]); from scipy.sparse import coo_matrix; A_=(coo_matrix((np.ones(len(e)*2),(np.r_[e[:,0],e[:,1]],np.r_[e[:,1],e[:,0]])),shape=(len(P),)*2)>0).astype(float).tolil(); A_.setdiag(0); A_=A_.tocsr(); n_=np.maximum(np.ravel(A_.sum(1)),1)[:,None]; base=P*s; D=out-base; soft=np.where(own>=0,ss(1.2,.0,np.array([np.linalg.norm(P[i]-Q_[list(SETS)[own[i]]][3])-1.2 if own[i]>=0 else 0 for i in range(len(P))])),1.)[:,None]*.6
    for _ in range(10): D=D+soft*((A_@D)/n_-D); W=W+soft*.5*((A_@W)/n_-W)*(_<9)
    out=base+D
    # the ball of the thumb: drawn in, so the wrist runs into the index knuckle without a corner
    t1=J['Thumb1']; k=np.exp(-((out[:,0]-t1[0]+.2)/3.6)**2)*ss(w-.5,w+1.6,out[:,0])*ss(t1[1]+1.,t1[1]-2.6,out[:,1])*np.where(own==4,ss(3.,.5,out[:,0]-t1[0]),1.); out[:,1]+=q['ball']*k
    # the wrist: drawn onto the arm it grows from
    keep=out[:,0]>w-6.; F=F[keep[F].all(1)]
    if arm is not None:
        k=ss(w+4.4,w+.9,out[:,0]); c=np.stack([out[:,0],np.full(len(out),wt[1]),np.full(len(out),wt[2])],1); d=out-c; r=np.linalg.norm(d,axis=1); d/=r[:,None]; t=np.arange(.5,6,.04); hit=np.array([arm((c[i]+t[:,None]*d[i]).astype(np.float32)) for i in np.where(k>0)[0]]); i=np.where(k>0)[0]; rr=t[(hit>0).argmax(1)]-.05*ss(w+.1,w-.5,out[i,0]); out[i]=c[i]+d[i]*(r[i]*(1-k[i])+rr*k[i])[:,None]
    T=F; T=T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2])]; u,i=np.unique(T,return_inverse=True); global OWN; OWN=own[u]; return out[u],i.reshape(-1,3),W[u]/W[u].sum(1,keepdims=True)
if __name__=='__main__':
    import view,bodybase,json; m=view.begin()
    P,T,_,_,_=pack()
    def three(P,T,r,c):
        for i,R in enumerate((np.stack([P[:,1],-P[:,2],P[:,0]],1),np.stack([-P[:,1],P[:,2],P[:,0]],1),np.stack([P[:,2],P[:,1],P[:,0]],1))): view.add(m,R*[1,1,1],T,np.tile([.6,.42,.33],(len(P),1)),(i*17+c,0,-r*26))
    three(P,T,0,0)
    for r,s in enumerate(('male','female')):
        q,t,W=fit(s,bodybase.skin(s),True); w=json.load(open(f'/tmp/ref/J_{s}.json'))['LeftHand']; three(q-[w[0]+10,w[1],w[2]],t,0,(r+1)*54); print(s,len(t),q.min(0),q.max(0))
    view.shot('/tmp/ref/ph.jpg',2000,520,70,0,170)
