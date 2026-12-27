"""The hands: the real hands of the same bodies, each finger laid along the finger bones of the game's skeleton, a little shorter and thicker.
Returns the moved points and, for every point, which bone it follows."""
import json,numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from sdf import ss
BONES=['Hand']+['Hand%s%d'%(f,i) for f in('Thumb','Index','Middle','Ring') for i in(1,2,3)]
# thickness of each finger at knuckle, middle joint, last joint and tip (cm), and how far it runs past the last joint
SHAPE={'male':dict(r=[1.55,1.46,1.27,1.08],thumb=[1.9,1.55,1.25,1.05],end=dict(Thumb=2.6,Index=2.0,Middle=2.1,Ring=2.0,Pinky=1.7),palm=.97),
 'female':dict(r=[1.32,1.24,1.07,.90],thumb=[1.6,1.28,1.02,.84],end=dict(Thumb=2.4,Index=1.9,Middle=2.0,Ring=1.9,Pinky=1.6),palm=.90)}
u_=lambda v:v/(np.linalg.norm(v,axis=-1,keepdims=True)+1e-9)
def frame(t,up=np.array([0,0,1.])): l=u_(np.cross(up,t)); return np.stack([t,l,np.cross(t,l)],-1)      # along, across, up
def fit(T,E,A,sex):
    S=SHAPE[sex]; J={k[4:]:np.array(v) for k,v in json.load(open(f'/tmp/ref/J_{sex}.json')).items() if k.startswith('LeftHand')}; w=J['Hand'][0]; on=np.where(T[:,0]>w-5)[0]; b=np.full(len(T),-1); b[on]=np.arange(len(on)); P=T[on]; e=b[E]; e=e[(e>=0).all(1)]; d=np.linalg.norm(P[e[:,0]]-P[e[:,1]],axis=1); G=coo_matrix((np.r_[d,d],(np.r_[e[:,0],e[:,1]],np.r_[e[:,1],e[:,0]])),shape=(len(P),)*2).tocsr()
    g=dijkstra(G,indices=np.where(P[:,0]<w-3)[0],min_only=True); g[~np.isfinite(g)]=0; far=np.where(g>10)[0]; D=dijkstra(G,indices=far,limit=2.2); tips=[i for j,i in enumerate(far) if g[i]>=np.where(np.isfinite(D[j]),g,0).max()-1e-9]; tips=sorted(tips,key=lambda i:P[i,1]); assert len(tips)==5,[(P[i],g[i]) for i in tips]
    Dt=dijkstra(G,indices=tips); own=Dt.argmin(0); names=('Thumb','Index','Middle','Ring','Pinky')
    # the little finger bends with the bones of the ring finger beside it: its own bones swing outward in the game's moves
    off=J['HandPinky1']-J['HandRing1']; Jt={f:[J['Hand%s%d'%(f,i)] for i in(1,2,3)] for f in names}; R=Jt['Ring']; Jt['Pinky']=[R[0]+[-.35,2.45,-.6],R[1]+[-.55,2.45,-.6],R[2]+[-1.1,2.35,-.5]]
    W=np.zeros((len(P),len(BONES))); out=np.zeros_like(P); tot=np.zeros(len(P)); metas=[]; wr=np.median(P[np.abs(P[:,0]-w)<.8],0); wr=(P[np.abs(P[:,0]-w)<.8].max(0)+P[np.abs(P[:,0]-w)<.8].min(0))/2
    for k,f in enumerate(names):
        dt=Dt[k]; near=own==k; cs=[]; web=None
        for t in np.arange(1.,11.,.4):
            q=P[(np.abs(dt-t)<.35)]; spread=np.ptp(q,0).max()
            if t>3 and spread>(4.2 if k==0 else 3.3): web=t; break
            cs.append((t,*((q.max(0)+q.min(0))/2)))
        cs=np.array(cs); web=web or 10.; tip=P[tips[k]]; L=web/(.80 if k else .78); mid=cs[len(cs)//3:]; ax=u_(np.polyfit(mid[:,0],mid[:,1:],1)[0]); c1=mid[:,1:].mean(0); t1=mid[:,0].mean(); base=c1+ax*(L-t1); base[2]-=0.
        # source and target middle lines, from the knuckle to the tip
        if k: fr=np.array([0,.45,.72,1.])
        else: fr=np.array([0,.34,.64,1.])
        src=np.stack([np.interp((1-fr[1:])*L,cs[:,0],cs[:,1+i]) for i in range(3)],1); m_=(cs[:,0]>1.4)&(cs[:,0]<4.); ax2=u_(np.polyfit(cs[m_,0],cs[m_,1:],1)[0]); src[-1]=np.array([np.interp(2.,cs[:,0],cs[:,1+i]) for i in range(3)])-ax2*2.; src=np.vstack([base,src]); j=Jt[f]; seg=u_(j[2]-j[1])*.75+u_(j[1]-j[0])*.25; dst=np.vstack([j,j[2]+u_(seg)*S['end'][f]])
        rs=[]; 
        for t in cs[:,0]: q=P[np.abs(dt-t)<.3]; c=np.array([np.interp(t,cs[:,0],cs[:,1+i]) for i in range(3)]); v=q-c; v=v-np.outer(v@ax,ax); rs.append(np.median(np.linalg.norm(v,axis=1)))
        rs=np.polyval(np.polyfit(cs[cs[:,0]>1.4,0],np.array(rs)[cs[:,0]>1.4],1),cs[:,0])
        q=P-src[0]; al=np.array([ (P-src[i])@u_(src[i+1]-src[i]) for i in range(3)]).T; ln=np.linalg.norm(np.diff(src,axis=0),axis=1)
        t=np.zeros(len(P)); t=np.where(al[:,1]<0,al[:,0]/ln[0],np.where(al[:,2]<0,1+al[:,1]/ln[1],2+al[:,2]/ln[2])); t=np.where((al[:,1]<0)&(al[:,0]>ln[0]),1,t)
        def line(pts,t,smooth=.22):
            # a point and direction on a bent line, the bends rounded
            i=np.clip(t.astype(int),0,2); u=t-i; p=pts[i]+(pts[i+1]-pts[i])*u[:,None]; D_=u_(np.diff(pts,axis=0)); d=D_[i].copy()
            for m in(1,2): h=ss(-smooth*2,smooth*2,t-m)[:,None]; z=np.abs(t-m)<smooth*2; d[z]=(D_[m-1]*(1-h)+D_[m]*h)[z]
            return p,u_(d)
        ps,ds=line(src,t); pd,dd=line(dst,t); Fs,Fd=frame(ds),frame(dd); loc=np.einsum('nij,ni->nj',Fs,P-ps); have=np.interp(np.clip((1-np.interp(t,[0,1,2,3],fr))*L,cs[0,0],cs[-1,0]),cs[:,0],rs); goal=np.interp(t,[0,1,2,3],S['r'] if k else S['thumb'])*(.86 if f=='Pinky' else .97 if f=='Ring' else 1.); sc=np.clip(goal/np.maximum(have,.45),.7,2.); near_tip=ss(2.35,2.9,t); sc=sc*(1-near_tip)+near_tip*np.interp(2.5,[0,1,2,3],S['r'] if k else S['thumb'])/np.interp(1.8,cs[:,0],rs)
        loc[:,1:]*=sc[:,None]; Q=pd+np.einsum('nij,nj->ni',Fd,loc)
        inf=near*ss(web*1.06,web*.90,dt) if k else near*ss(web*1.15,web*.80,dt); c_=np.asarray((G>0).sum(1)).ravel(); A_=(G>0).astype(float)
        for _ in range(5): inf=.5*inf+.5*(A_@inf)/np.maximum(c_,1)
        out+=Q*inf[:,None]; tot+=inf
        # which bone: the joints bend over about a centimetre
        n='Ring' if f=='Pinky' else f; lt=np.linalg.norm(np.diff(dst,axis=0),axis=1); s=np.where(t<1,t*lt[0],np.where(t<2,lt[0]+(t-1)*lt[1],lt[0]+lt[1]+(t-2)*lt[2])); a=ss(-1.4,1.3,s) if k else ss(-1.2,1.0,s); b1=ss(lt[0]-.75,lt[0]+.75,s); b2=ss(lt[0]+lt[1]-.7,lt[0]+lt[1]+.7,s); mine=np.maximum(inf,ss(3.2,1.2,np.abs(loc[:,1]))*near*(t<.6)*ss(-.5,.2,t)*.999); mine=near*np.where(inf>.98,1,mine)
        W[:,BONES.index(f'Hand{n}1')]+=mine*a*(1-b1); W[:,BONES.index(f'Hand{n}2')]+=mine*a*b1*(1-b2); W[:,BONES.index(f'Hand{n}3')]+=mine*a*b2
        metas.append((base,dst[0]))
    # the palm: carried by the lines from the wrist to each knuckle
    wt=J['Hand'].copy(); wt[1]=wr[1]*.5+wt[1]*.5; pal=np.zeros_like(P); pw=np.zeros(len(P))
    for k,(m,j) in enumerate(metas):
        lat=np.array([0,(k-2.5)*.55,0]) if k else np.array([.5,-1.2,0]); a0,a1=wr+lat,wt+lat; ds,dd=u_(m-a0),u_(j-a1); Fs,Fd=frame(ds[None])[0],frame(dd[None])[0]; loc=(P-a0)@Fs; s=loc[:,0]/np.linalg.norm(m-a0); loc[:,0]*=np.linalg.norm(j-a1)/np.linalg.norm(m-a0); loc[:,1:]*=S['palm']; X=a1+loc@Fd.T; q=(P-a0)-np.outer(np.clip((P-a0)@ds,0,np.linalg.norm(m-a0)),ds); dd_=np.linalg.norm(q*[1,1,.5],axis=1); v=1/(dd_**2+.5)**1.5*(1. if k else .9); pal+=X*v[:,None]; pw+=v
    pal/=pw[:,None]; tot=np.minimum(tot,1); full=out+pal*(1-tot)[:,None]; k=ss(w-2.,w+3.,P[:,0])[:,None]; T=T.copy(); T[on]=P*(1-k)+full*k
    for i in range(12):                                                                            # even out the joins between palm and fingers
        c_=np.asarray((G>0).sum(1)).ravel(); X=T[on]; z=(np.exp(-((tot-.5)/.33)**2)*k[:,0])[:,None]; X=X+z*.5*(((G>0).astype(float)@X)/np.maximum(c_,1)[:,None]-X); T[on]=X
    # the game's sword sits deep in the palm: the hand is as thick there as the one it was fitted to
    X=T[on]; j=J['HandMiddle1']; env=ss(w+.5,w+4.5,X[:,0])*ss(j[0]+6.,j[0]+2.2,X[:,0])*ss(-3.4,-1.2,X[:,1]-J['HandIndex1'][1]); top=.4 if sex=='male' else .3; mid=np.interp(X[:,0],[w,j[0]],[wt[2],j[2]-.9]); up=X[:,2]-mid; X[:,2]+=env*(top*ss(-.5,1.,up)-.45*top*ss(.5,-1.,up)); T[on]=X
    W[:,0]=np.maximum(0,1-W[:,1:].sum(1)); A_=(G>0).astype(float); c_=np.maximum(np.asarray((G>0).sum(1)).ravel(),1)[:,None]
    for _ in range(3): W=.5*W+.5*(A_@W)/c_
    np.savez(f'/tmp/ref/handw_{sex}.npz',P=T[on],W=W/W.sum(1,keepdims=True)); return T
