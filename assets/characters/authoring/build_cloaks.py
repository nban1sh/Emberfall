"""Models the cloaks the player can wear: one of its own for every armor set, three found ones and three from the smith,
for both bodies. They follow the cape bones (scripts/cape_sim.gd). Every cloak starts at two clasps at the collarbones, runs
round the neck, lies over the shoulders and falls down the back. It is laid over what the armor sets have there, so
that any cloak goes with any chest piece. First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_cloaks.py /tmp/smooth assets/characters/capes [name ...]
  python3 assets/characters/authoring/stiff_plates.py assets/characters/capes/*.glb
Colors: cloth2 the cloth, cloth1 its border and embroidery, cloth3 the lining, leather1 and leather2 fur, metal1 clasps.
Each cloak in data/items.json has its own (look.cape_colors)."""
import sys,json,math,os,glob,re
import numpy as np
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE)
from armor_kit import *
import stiff_plates as spr
PT,OUT=sys.argv[1:3]; ONLY=sys.argv[3:]; UV=json.load(open(f'{HERE}/militia_uv.json')); os.makedirs(OUT,exist_ok=True)
SETS=os.path.dirname(HERE); FOLDERS=['thanesworn','gravewind','gravelink','oathchain','gaolbreaker','ironlash','oathbound','deepstone','chitinhide','riftscale','skullshaman','emberforged','ashstalker','pyreborn','templar','throneguard','nighthound','blackscale','lampkeeper','arcanist_cairnlight','arcanist_penitent','arcanist_deepglow','arcanist_candlewake']
CLOTH,TRIM,LINE,FUR,FUR2,MET='cloth2','cloth1','cloth3','leather1','leather2','metal1'
# hem: its shape; z: how high above the ground it ends; w: half its width there; over: what lies on the shoulders; sign: the embroidery
CLOAKS={
 'thanesworn':dict(hem='round',z=.50,w=.27,over='fur',sign='knot',border=.045),
 'gravewind':dict(hem='torn',z=.34,w=.26,over='feathers'),
 'gravelink':dict(two=False,hem='round',z=.56,w=.26,over='mantle',edge='notch',sign='bow'),
 'cairnlight':dict(two=False,hem='point',z=.22,w=.30,over='mantle',edge='point',sign='stars',border=.022),
 'oathchain':dict(hem='swallow',z=.46,w=.25,over='chains',sign='link'),
 'gaolbreaker':dict(two=False,hem='torn',z=.30,w=.25,over='mantle',edge='torn',sign='key'),
 'ironlash':dict(hem='straight',z=.62,w=.23,over='roll',sign='bars',border=.030),
 'penitent':dict(hem='torn',z=.20,w=.28,over='chains',sign='eye'),
 'oathbound':dict(hem='swallow',z=.42,w=.29,over='mantle',edge='round',sign='moon',border=.036),
 'deepstone':dict(hem='scallop',z=.44,w=.27,over='scales'),
 'chitinhide':dict(hem='straight',z=.50,w=.25,over='fur',sign='horns'),
 'riftscale':dict(hem='fins',z=.40,w=.29,over='scales',border=.020),
 'deepglow':dict(hem='scallop',z=.24,w=.32,over='mantle',edge='scallop',sign='drops'),
 'skullshaman':dict(hem='hide',z=.38,w=.27,over='fur',sign='ribs',border=0),
 'emberforged':dict(hem='flame',z=.44,w=.27,over='roll',sign='flame'),
 'ashstalker':dict(hem='swallow',z=.36,w=.27,over='mantle',edge='flame',sign='bars'),
 'pyreborn':dict(hem='flame',z=.38,w=.28,over='feathers',sign='sun'),
 'cinderweave':dict(hem='flame',z=.20,w=.33,over='roll',sign='flame',border=.020),
 'templar':dict(hem='round',z=.36,w=.31,over='mantle',edge='round',sign='crown',border=.045),
 'throneguard':dict(hem='straight',z=.36,w=.30,over='fur',sign='crown',border=.040),
 'nighthound':dict(hem='hide',z=.42,w=.26,over='fur',border=0),
 'blackscale':dict(hem='point',z=.38,w=.27,over='scales',sign='horns'),
 'candlewake':dict(hem='round',z=.20,w=.32,over='mantle',edge='scallop',sign='sun',border=.030),
 'lampkeeper':dict(hem='straight',z=.40,w=.28,over='mantle',edge='round',sign='flame',border=.036),
 'travellers':dict(hem='round',z=.44,w=.25,over='roll',border=.012),
 'pallbearers':dict(two=False,hem='torn',z=.22,w=.27,over='mantle',edge='torn',border=.012),
 'standard_bearers':dict(hem='swallow',z=.48,w=.28,over='chains',sign='star',border=.034),
 'smith_heavy':dict(hem='straight',z=.48,w=.26,over='fur',border=.030),
 'smith_medium':dict(hem='point',z=.44,w=.25,over='mantle',edge='point',border=.018),
 'smith_light':dict(hem='fringe',z=.80,w=.25,over='roll',sign='bars',border=.020)}
tri=lambda x:abs((x%1)*2-1)
def hem(kind,x,rag):
    """how far below its line the edge hangs at x, -1..1"""
    a=abs(x)
    if kind=='point': return .10*(1-a)-.02
    if kind=='swallow': return .13*step(a/.8)-.07
    if kind=='scallop': return .045*math.sqrt(max(0,1-(2*tri(x*3+.5)-1 if 0 else tri(x*3))**2))
    if kind=='notch': return .035*(1 if tri(x*3.5)<.5 else 0)
    if kind=='fins': return .075*tri(x*2.5+.5)**1.6
    if kind=='flame': return .10*tri(x*3+.5+.12*math.sin(5*x))**1.8+.02*(1-a)
    if kind in('torn','hide'): return .075*rag(x)+(.05*(1-a) if kind=='hide' else 0)
    if kind=='round': return .035*(1-x*x)
    return 0
def lines(kind):
    """the embroidery, as strokes on a square from -1 to 1"""
    arc=lambda x,y,r,a,b,n=14:[(x+r*math.sin(t),y+r*math.cos(t)) for t in np.linspace(math.radians(a),math.radians(b),n)]
    if kind=='crown': return[[(-.74,-.45),(.74,-.45)],[(-.74,-.66),(.74,-.66)],[(-.74,-.45),(-.95,.38),(-.36,-.02),(0,.9),(.36,-.02),(.95,.38),(.74,-.45)]]
    if kind=='sun': return[arc(0,0,.42,0,360,20)]+[[(math.sin(a)*.56,math.cos(a)*.56),(math.sin(a)*(1.02 if i%2 else .84),math.cos(a)*(1.02 if i%2 else .84))] for i,a in enumerate(np.linspace(0,2*np.pi,16,endpoint=False))]
    if kind=='moon': return[arc(0,0,.9,40,320,22)+arc(.30,0,.66,300,60,16)[::1][::-1][::-1]+arc(0,0,.9,40,41,2)]
    if kind=='star': return[[(math.sin(a)*(1 if i%2==0 else .40),math.cos(a)*(1 if i%2==0 else .40)) for i,a in enumerate(np.linspace(0,2*np.pi,11))]]
    if kind=='stars': return[[(x+r*math.sin(a)*(1 if i%2==0 else .3),y+r*math.cos(a)*(1 if i%2==0 else .3)) for i,a in enumerate(np.linspace(0,2*np.pi,9))] for x,y,r in((0,.55,.42),(-.62,-.05,.26),(.62,-.05,.26),(0,-.62,.30))]
    if kind=='flame': return[[(0,-.95),(-.52,-.62),(-.62,-.10),(-.34,.32),(-.30,-.02),(-.02,.36),(.02,1.0),(.36,.52),(.60,.02),(.54,-.58),(0,-.95)],[(0,-.72),(-.22,-.42),(0,.05),(.22,-.42),(0,-.72)]]
    if kind=='knot': return[arc(-.36,0,.52,0,360,18),arc(.36,0,.52,0,360,18),[(0,.98),(.42,0),(0,-.98),(-.42,0),(0,.98)]]
    if kind=='bow': return[arc(-.45,0,.95,20,160,14),[(-.12,.89),(-.30,0),(-.12,-.89)],[(-.75,0),(.95,0)],[(.70,.20),(.95,0),(.70,-.20)]]
    if kind=='link': return[arc(0,.45,.42,0,360,16),arc(0,-.45,.42,0,360,16),[(0,.42),(0,-.42)]]
    if kind=='key': return[arc(0,.58,.36,0,360,16),[(0,.22),(0,-.95)],[(0,-.90),(.36,-.90),(.36,-.62)],[(0,-.55),(.26,-.55)]]
    if kind=='eye': return[[(-.95,0),(-.45,.42),(0,.55),(.45,.42),(.95,0),(.45,-.42),(0,-.55),(-.45,-.42),(-.95,0)],arc(0,0,.27,0,360,14),[(0,-.62),(0,-1.05)],[(-.4,-.55),(-.5,-.92)],[(.4,-.55),(.5,-.92)]]
    if kind=='horns': return[[(-.18,-.50),(-.62,-.22),(-.86,.28),(-.62,.85),(-.60,.34),(-.30,.02),(0,-.05),(.30,.02),(.60,.34),(.62,.85),(.86,.28),(.62,-.22),(.18,-.50),(0,-.90),(-.18,-.50)]]
    if kind=='drops': return[[(x,y+.34),(x-.13,y-.02),(x,y-.16),(x+.13,y-.02),(x,y+.34)] for x,y in((0,.55),(-.5,.2),(.5,.2),(-.25,-.35),(.25,-.35),(0,-.85))]
    if kind=='ribs': return[[(0,.95),(0,-.80)]]+[[(-w,y-.22),(-w*.6,y+.06),(0,y),(w*.6,y+.06),(w,y-.22)] for y,w in((.72,.85),(.36,.80),(0,.68),(-.36,.50))]
    if kind=='bars': return[[(-.9,y+.25),(0,y-.25),(.9,y+.25)] for y in(.6,.1,-.4)]
    return[]
def torsos(sex):
    """the chest pieces of all sets without their shoulders and sleeves"""
    from mathutils.bvhtree import BVHTree
    r=[]
    for f in FOLDERS:
        j,acc=spr.read(glob.glob(f'{SETS}/{f}/*_{sex.lower()}_body.glb')[0]); pr=j['meshes'][0]['primitives'][0]; at=pr['attributes']; P=acc[at['POSITION']]; P=np.stack([P[:,0],-P[:,2],P[:,1]],1); I=acc[pr['indices']].reshape(-1,3).astype(int)
        side=np.array([bool(re.search('Arm|Plate|Shoulder|Hand',j['nodes'][i]['name'])) for i in j['skins'][0]['joints']]); s=(acc[at['WEIGHTS_0']]*side[acc[at['JOINTS_0']]]).sum(1); I=I[(s[I]<.5).all(1)&(P[I][:,:,2]>.95).all(1)]; r.append(BVHTree.FromPolygons(P.tolist(),I.tolist()))
    return r
def run(sex):
    B=Body(PT,sex,['cloth_00_body']); J=B.J; zb=[J[f'LeftCape{i}'][2] for i in(2,3,4,5)]; T=torsos(sex); man=sex=='Male'; nz=J['Neck'][2]; cy=J['Neck'][1]; k=1. if man else .92; cache={}
    def wt(p):
        x,_,z=p; q=.5+.14*np.clip(x/.2,-1,1); m=[0,0,0,0]; i=0   # both chains carry the whole width, or it folds up between them
        while i<3 and z<zb[i+1]: i+=1
        m[i]=1.
        for j in(1,2,3):
            d=(z-zb[j])/.07
            if abs(d)<1: a=step((d+1)/2); m=[0]*4; m[j-1]=a; m[j]=1-a
        t=step(float(np.clip((z-(nz-.29))/.13,0,1))); r={}   # the yoke rides on the chest, below it the cloth swings
        for j in range(4):
            for s,o in(('Left',q),('Right',1-q)):
                if m[j]*o*(1-t)>.004: r[f'PT_{s}Cape{j+2}']=m[j]*o*(1-t)
        if t>.004: r['PT_Spine3']=t
        r=dict(sorted(r.items(),key=lambda a:-a[1])[:4]); s=sum(r.values()); return{b:x/s for b,x in r.items()}
    def clear(p):
        """moves a point out of the chest pieces, but for the two or three that reach furthest"""
        if p[2]<.92: return p
        c=np.array([.55*p[0],cy+.02,min(p[2],nz-.16)]); d=p-c; n=np.linalg.norm(d); d=d/n; hs=[]
        for t in T:
            h=t.ray_cast(Vector(c+d*.7),Vector(-d),.7)[0]; hs.append(np.linalg.norm(np.array(h)-c) if h else 0)
        return c+d*max(n,sorted(hs)[-2]+.014)
    FALL=.30   # the share of the cloth's length that lies on the shoulders
    def sheet(C,nu,nv):
        key=(C['z'],C['w'],nu,nv)
        if key in cache: return cache[key]
        us=np.linspace(-1,1,nu+1); vs=np.linspace(0,1,nv+1); G=np.zeros((nv+1,nu+1,3)); zs=nz-.17
        for i,v in enumerate(vs):
            for j,u in enumerate(us):
                a=u*math.radians(142); N=np.array([math.sin(a)*.098*k,cy+.012+math.cos(a)*.088,nz+.020-.050*(1-math.cos(a))/2]); b=u*math.radians(84); M=np.array([math.sin(b)*.165*k,cy+.02+math.cos(b)*.125,nz-.030-.045*u*u]); S=np.array([u*.200*k,cy+.150-.050*u*u,zs])
                if v<FALL: t=v/FALL; p=N*(1-t)**2+2*t*(1-t)*(2*M-(N+S)/2)+S*t*t
                else: t=(v-FALL)/(1-FALL); w=lerp(.200*k,C['w']+.045,t**.85); z=lerp(zs,C['z'],t); p=np.array([u*w,lerp(S[1],.306-.045*u*u,step(t*1.5)) if t<.667 else .306+(.024 if C['z']>.3 else .085)*(t-.667)*3-.045*u*u,z])
                p[1]=max(p[1],lerp(0,(.296 if man else .282)-.045*u*u,step((1.46-p[2])/.18)))   # clear of the back below the shoulder blades, where the cloth starts to swing
                G[i,j]=clear(p)
        for _ in range(5):   # settle the cloth, and keep it out of the armor
            Q=G.copy(); Q[1:-1]=(G[:-2]+2*G[1:-1]+G[2:])/4; R=Q.copy(); R[:,1:-1]=(Q[:,:-2]+2*Q[:,1:-1]+Q[:,2:])/4; R[0]=G[0]; G=R
        G=np.array([[clear(p) for p in r] for r in G]); cache[key]=G; return G
    for name,C in CLOAKS.items():
        if ONLY and name not in ONLY: continue
        rs=np.random.RandomState(sum(map(ord,name))); nu,nv=(42,25) if C['hem'] in('torn','hide','flame','fins','scallop') else (28,23); G=sheet(C,nu,nv).copy(); rx=np.linspace(-1,1,17); ry=rs.uniform(0,1,17)*np.where(np.arange(17)%2,1,.35); rag=lambda x:np.interp(x,rx,ry); ph=rs.uniform(-.4,.4); nf=rs.choice([2.5,3.,3.5])
        for i in range(nv+1):
            t=max(0,(i/nv-FALL)/(1-FALL))
            for j in range(nu+1):
                u=2*j/nu-1; f=math.cos(u*math.pi*nf+ph); G[i,j]+=np.array([.007*t*math.sin(u*math.pi*nf+ph),(.006+.021*t)*step(t*5)*f,-hem(C['hem'],u,rag)*t**7])
        top,down=G[0],G[-1]
        def at(x,z,off=.0):
            """the cloth's outer face at x across (metres) and z up, and its normal"""
            i=int(np.argmin(np.abs(G[:,nu//2,2]-z))); i=min(max(i,1),nv-1); i-=G[i,nu//2,2]<z; f=(z-G[i,nu//2,2])/(G[i+1,nu//2,2]-G[i,nu//2,2]); r=G[i]*(1-f)+G[i+1]*f; j=min(max(int(np.searchsorted(r[:,0],x))-1,0),nu-1); g=(x-r[j,0])/(r[j+1,0]-r[j,0]); p=r[j]*(1-g)+r[j+1]*g; return p+Y*off
        def on(u,v,off=0.):
            x=np.clip((u+1)/2*nu,0,nu-1e-6); y=np.clip(v*nv,0,nv-1e-6); i,j=int(y),int(x); f,g=y-i,x-j; q=lambda a,b:G[a,b]; p=(q(i,j)*(1-g)+q(i,j+1)*g)*(1-f)+(q(i+1,j)*(1-g)+q(i+1,j+1)*g)*f; n=np.cross(q(i,j+1)-q(i,j),q(i+1,j)-q(i,j)); n=unit(n) if np.linalg.norm(n)>1e-9 else Y; c=np.array([.5*p[0],cy+.02,min(p[2],nz-.16)]); return p+n*off*(1 if n@(p-c)>0 else -1)
        sh=Shape(); sh.sign=lambda p:np.array([.5*p[0],cy+.02,min(p[2],nz-.16)])
        def layer(P,rim,col,trim,line,wt,thick=.005):
            """cloth with a face, a lining and a border of its own color round the free edges"""
            n,m=P.shape[:2]; N=np.zeros_like(P); du=np.gradient(P,axis=1); dv=np.gradient(P,axis=0); N=np.cross(du,dv); N/=np.maximum(np.linalg.norm(N,axis=2,keepdims=True),1e-9); ref=np.stack([.5*P[...,0],np.full((n,m),cy+.02),np.minimum(P[...,2],nz-.16)],2); N*=np.sign((N*(P-ref)).sum(2,keepdims=True))
            F=[];K=[]; q=n*m
            for i in range(n-1):
                for j in range(m-1):
                    F.append((i*m+j,i*m+j+1,(i+1)*m+j+1,(i+1)*m+j)); K.append(trim if rim and (i==n-2 or j in(0,m-2)) else col)
                    F.append((q+(i+1)*m+j,q+(i+1)*m+j+1,q+i*m+j+1,q+i*m+j)); K.append(line)
            for j in range(m-1): F+=[(q+j,q+j+1,j+1,j),((n-1)*m+j,(n-1)*m+j+1,q+(n-1)*m+j+1,q+(n-1)*m+j)]; K+=[col,trim if rim else col]
            for i in range(n-1): F+=[(i*m,(i+1)*m,q+(i+1)*m,q+i*m),(q+i*m+m-1,q+(i+1)*m+m-1,(i+1)*m+m-1,i*m+m-1)]; K+=[trim if rim else col]*2
            sh.add(np.concatenate([P.reshape(-1,3),(P-N*thick).reshape(-1,3)]),F,K,wt)
        rim=C.get('border',.024)
        def even(P):
            """moves the outermost rows and columns, so that the border is as wide everywhere"""
            def row(L,both):
                d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(L,axis=0),axis=1))]; n=len(L); a=np.linspace(0,d[-1],n); e=min(rim,d[-1]*.2)
                a=np.r_[0,np.linspace(e,d[-1]-e,n-2),d[-1]] if both else np.r_[np.linspace(0,d[-1]-e,n-1),d[-1]]; return np.stack([np.interp(a,d,L[:,k]) for k in range(3)],1)
            P=np.array([row(q,True) for q in P]); return np.stack([row(P[:,j],False) for j in range(P.shape[1])],1)
        W=even(G) if rim else G
        layer(W,rim,CLOTH,TRIM,LINE,wt)
        o=C['over']; stiff={'PT_Spine3':1.}
        if o=='mantle':   # a second, short cloth over the shoulders
            e=C['edge']; m=38; n=8; P=np.array([[on(2*j/m-1,lerp(.0,.30,i/n),.013+.006*i/n)-Z*(.9*hem(e,2*j/m-1,rag)*(i/n)**3) for j in range(m+1)] for i in range(n+1)]); layer(P,.013,LINE if C.get('two',True) else CLOTH,TRIM,CLOTH,{'PT_Spine3':1.})
        if o in('mantle','roll','chains','scales'):   # the rolled collar
            r=.021 if o=='roll' else .013; P=[on(u,.012,r*.35) for u in np.linspace(-.97,.97,30)]; sh.tube(P,r,CLOTH if o!='mantle' else TRIM,wt,8,False)
            if o=='roll': P=[on(u,.085,.010) for u in np.linspace(-.95,.95,30)]; sh.tube(P,.017,CLOTH,wt,8,False)
        if o=='fur': pelt(sh,lambda u,v:on(lerp(-.96,.96,u),lerp(.0,.24,v),.010),30,4,.060,.0145,[FUR,FUR2],wt,sh.sign,rs,.42)
        if o=='feathers':
            for r in range(5):
                for i in range(19): u=lerp(-.94,.94,(i+.5*(r%2))/18.5); p=on(u,.03+.075*r,.010); q=on(u,.03+.075*r+.05,.012); d=unit(q-p); n=unit(p-sh.sign(p)); lock(sh,p-n*.002,d+n*.13+unit(np.cross(d,n))*rs.uniform(-.12,.12),.092*rs.uniform(.9,1.15),.019,[FUR,FUR2,FUR][rs.randint(3)],wt)
        if o=='scales':
            for r in range(6):
                m=17
                for i in range(m-(r%2)):
                    u=lerp(-.93,.93,(i+.5+.5*(r%2))/m); v=.05+.052*r; p=on(u,v,.007+.001*(r%2)); d=unit(on(u,v+.05,.010)-p); n=unit(p-sh.sign(p)); s=unit(np.cross(d,n)); w=.019*(1.15 if abs(u)<.6 else 1); L=.050
                    Q=[(-w,0),(0,0),(w,0),(-w,.55*L),(0,.55*L),(w,.55*L),(-w*.55,.86*L),(0,L),(w*.55,.86*L)]; up=lambda x,y:.006-.006*(x/w)**2+.10*y; sh.add([p+s*x+d*y+n*up(x,y) for x,y in Q],[(0,1,4,3),(1,2,5,4),(3,4,7,6),(4,5,8,7)],'metal2' if (r+i)%4 else 'metal3',wt(p)); sh.add([p+s*x+d*y+n*(up(x,y)-.004) for x,y in Q],[(3,4,1,0),(4,5,2,1),(6,7,4,3),(7,8,5,4)],'metal3',wt(p))
        if o=='chains':
            for v0,sag in((.10,.10),(.15,.17)): P=[on(lerp(-.80,.80,x),v0+sag*(1-(2*x-1)**2),.012) for x in np.linspace(0,1,24)]; sh.chain(P,[p-sh.sign(p) for p in P],.026,.034,.021,.0036,MET,stiff)
            for s in(-1,1):
                for v in(.10,.15): p=on(s*.80,v,.008); sh.stud(p,p-sh.sign(p),.011,MET,stiff,.6,10)
        # the embroidery between the shoulder blades and the knees
        if C.get('sign'):
            zc=.985 if C['z']<.6 else 1.04; R=.105 if man else .095
            for L in lines(C['sign']):
                P=[np.array(p,float) for p in L]; Q=[P[0]]
                for a,b in zip(P,P[1:]): m=max(1,round(np.linalg.norm(b-a)/.34)); Q+=[a+(b-a)*(i+1)/m for i in range(m)]
                Q=[at(x*R,zc+y*R,.0015) for x,y in Q]; sh.tube(Q,.0052,TRIM,wt,5,False)
        if C['hem']=='fringe':
            for i in range(26): u=lerp(-.97,.97,i/25); p=on(u,.995); lock(sh,p+Z*.004,-Z+X*rs.uniform(-.1,.1),.075,.007,TRIM,wt)
        if C['hem']=='hide':
            for i in range(30): u=lerp(-.98,.98,i/29); p=on(u,.985,.002); lock(sh,p,-Z+X*rs.uniform(-.25,.25)+Y*.15,.062,.012,[FUR,FUR2][i%2],wt)
        for s in(-1,1):   # the clasps
            p=on(s*.965,.035,.012); n=unit(p-sh.sign(p)+np.array([0,-.10,.03])); disc(sh,p,n,((.025,-.004,MET),(.025,.004,MET),(.020,.007,MET),(.016,.004,'metal3'),(.009,.009,MET)),stiff,16)
        B.write({'cape':sh},UV,f'{OUT}/{name}_{sex.lower()}_{{}}.glb',wear=0)
for s in('Male','Female'):
    if os.environ.get('SEX',s)==s: run(s)
