"""Models the Nighthound set (crypt section 4, the Buried Court, for everyone but a Gladiator): a hunter who wears the black
hounds of the court. A wolf's head over the hood with its teeth on the brow, its pelt across the shoulders, a string of fangs, and claws
on the left forearm. It is built on the frame of the Gravewind set. First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_nighthound.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/nighthound"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
BRIGHT,IRON,BONE,FUR,COAT,PALE,VEST,STRAP,DARK='metal1','metal2','metal3','cloth1','cloth2','cloth3','leather1','leather2','leather3'
WOLF=(FUR,FUR,PALE,FUR,COAT)
def fang(sh,p,d,up,L,r,wt):
    """a tooth that curves towards up"""
    d=unit(d); up=unit(up); horn(sh,[p+d*L*x+up*L*.28*x*x for x in np.linspace(-.12,1,7)],[r,r*1.02,r*.95,r*.80,r*.58,r*.32,.0006],BONE,wt,7)
def run(sex):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']); J=B.J; S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    wT=B.near('cloth_00_body'); sh=S['body']; zsh=J['LeftArm'][2]; xsh=abs(J['LeftArm'][0]); axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2; zc=max(zsh+.075,nk[:,2].min()+.03)
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18); wB=B.ring('cloth_00_body',1.0); wP=wT; KZ=J['LeftLeg'][2]; rs=np.random.RandomState(23)
    ell=lambda a,g,z:np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+g),z])
    # ---- the coat: a cloth body with four split tails that follow the legs
    def coat(a,z,g=0,stiff=False):
        if z>=.80: return B.torso(a,z,.007+g-.005*bk(a)*step((z-1.0)/.1)+.016*step((.98-z)/.18)*(1-.7*bk(a)),stiff)
        q=B.torso(a,.80,0,stiff); d=q-np.array([0,B.C(.80),.80]); r=np.linalg.norm(d); h=.80-z; r2=r+.007+g+.016*(1-.7*bk(a))+.17*h*(1-.60*bk(a))+.022*h*math.cos(9*a+.7*math.sin(3*a)); d=d/r
        return np.array([d[0]*r2,B.C(.80)+d[1]*r2,z])
    def wG(p):
        if p[2]>1.06: return wT(p)
        m=.96*np.clip((1.0-p[2])/.18,0,1)**.85; q=.5+.5*math.tanh(p[0]/.05); w={'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q),'PT_Hips':1-m}
        if p[2]>1.0: k=(p[2]-1.0)/.06; a=wT(p); w={b:a.get(b,0)*k+w.get(b,0)*(1-k) for b in{**a,**w}}
        w=dict(sorted(w.items(),key=lambda t:-t[1])[:4]); q=sum(w.values()); return{b:x/q for b,x in w.items()}
    AA=np.linspace(0,2*np.pi,64,endpoint=False); G=[[coat(a,z) for a in AA] for z in np.linspace(.93,zsh+.02,20)]; last=np.array(G[-1]); ct=np.array([ell(a,.012,zc+.012) for a in AA])
    for f in(.25,.5,.75,1.): q=last*(1-f)+ct*f; q[:,2]=last[:,2]+(ct[:,2]-last[:,2])*f**1.4; G.append(q)
    sh.grid(G,COAT,wG,True); sh.grid([[ell(a,g,z) for a in B.A[::3]] for z,g in((zc-.055,.004),(zc-.01,.006),(zc+.022,.008),(zc+.034,.005))],DARK,lambda p:{'PT_Neck':.6,'PT_Spine3':.4},True); sh.sign=axis
    rag=lambda u,k:.030*abs(math.sin(u*9+k))**1.4+.014*math.sin(u*5+2*k)
    for a0,a1,z0,g,k in((.16,1.42,KZ+.030,.010,0.),(-1.42,-.16,KZ+.045,.010,1.3),(1.30,3.06,KZ-.020,.002,2.1),(-3.06,-1.30,KZ-.005,.002,3.4)):
        for i in range(13): a=lerp(a0,a1,(i+.5)/13); u=(i+.5)/13; p=coat(a,z0+rag(u,k)+.10*bump(u-(0 if a0>0 and a0<1 else 1 if a0<0 and a0>-2 else 2),.25)+.008,g+.003); o=unit((p-np.array([0,B.C(.80),p[2]]))*np.array([1,1,0])); lock(sh,p,-Z+o*(.30-.25*bk(a))+X*rs.uniform(-.2,.2),.050,.0125,WOLF[i%5],wG)
        sh.plate(lambda u,v:(lambda a:coat(a,lerp(z0+rag(u,k)+.10*bump(u-(0 if a0>0 and a0<1 else 1 if a0<0 and a0>-2 else 2),.25),.985,v),g))(lerp(a0,a1,u)),wG,20,9,COAT,STRAP,rim=.009,lift=.0015,thick=.004,solid=True)
    # ---- leather vest, laced in front
    def top(a):
        x=abs(wrap(a)); back=x>math.pi/2; y=math.pi-x if back else x; return zsh+(.012 if back else 0)-.120/(1+math.exp(-(y-1.02)/.10))-(0 if back else .110*step((.62-y)/.55))
    chest=lambda a,z:B.torso(a,z,.013-.006*bk(a)+.004*step((1.10-z)/.08)*(1-bk(a)))
    for s in(1,-1): sh.plate(lambda u,v:(lambda a:chest(a,lerp(1.020-.028*bump(abs(a)-.13,.25),top(a),v)))(s*lerp(.13,1.52,u)),wP,16,9,VEST,STRAP,rim=.013,lift=.003)
    sh.plate(lambda u,v:(lambda a:chest(a,lerp(1.020,top(a),v)))(lerp(math.pi-1.52,math.pi+1.52,u)),wP,20,7,VEST,STRAP,rim=.013,lift=.003)
    zl=np.linspace(1.065,zsh-.150,6)
    for i,z in enumerate(zl):
        for s in(1,-1):
            p=chest(s*.205,z); sh.stud(p+unit(p-axis(p))*.001,p-axis(p),.0055,BRIGHT,wP(p),.5,8)
            if i<5: q=chest(-s*.205,zl[i+1]); m=(p+q)/2; o=unit(p-axis(p)); sh.tube([p+o*.004,p*.75+q*.25+(-Y)*.011,m-Y*(.013+.003*s),p*.25+q*.75-Y*.011,q+unit(q-axis(q))*.004],.0030,DARK,wP(m),5,False)
    for s in(1,-1):   # a seam over each side of the chest
        ribbon(sh,[chest(s*lerp(.62,.80,t),lerp(1.045,zsh-.050,t))+0 for t in np.linspace(0,1,12)],axis,.007,.0022,STRAP,wP)
    # ---- belts: one round the waist with pouches, one slung low, and the knives across the chest
    off=lambda a:.022-.012*bk(a); P=[B.torso(a,1.005,off(a)) for a in B.A]; ribbon(sh,P,axis,.046,.007,STRAP,wB,True)
    P2=[coat(a,.950+.030*math.sin(a-.5),.016-.013*bk(a)) for a in B.A[::2]]; ribbon(sh,P2,axis,.028,.006,VEST,wG,True)
    c=P[0]-Y*.008; sh.buckle(c,X,Z,-Y,.056,.056,.0050,BRIGHT,wB); sh.stud(P[3]-Y*.007,-Y,.005,BRIGHT,wB)
    for a,z,w_,h_,d_ in((.95,.965,.036,.040,.030),(1.42,.958,.030,.034,.026),(-1.30,.962,.040,.046,.030)):
        p=B.torso(a,z,.026); n=unit(p-axis(p)); wt=wG(p-Z*.03); slab(sh,p-Z*.012,n,Z,w_,h_,d_,VEST,wt,4.,24); slab(sh,p+Z*(h_*.38-.012)+n*.004,n,Z,w_*1.08,h_*.62,d_+.001,STRAP,wt,4.,24); sh.stud(p-Z*(.012+h_*.05)+n*(d_+.003),n,.0065,BRIGHT,wt)
    for k,(a,L) in enumerate(((-.62,.070),(-.74,.095),(-.86,.075))):   # bone charms on cords
        p=coat(a,.945,.024); n=unit((p-axis(p))*np.array([1,1,0])); wt=wG(p-Z*.05); sh.tube([p+Z*.03,p,p-Z*L*.6],.0022,DARK,wt,5,False); q=p-Z*L*.6
        if k==1: slab(sh,q-Z*.016+n*.0,n,Z,.014,.018,.008,BONE,wt,2.,14); [sh.stud(q-Z*.014+unit(np.cross(Z,n))*x*.0055+n*.008,n,.0035,DARK,wt,.3,7) for x in(1,-1)]
        else: horn(sh,[q-Z*x*.042+n*.006*math.sin(x*3) for x in np.linspace(0,1,6)],[.0065,.0068,.0058,.0045,.0028,.0008],BONE,wt,8)
    zg=lambda t:lerp(zsh+.005,1.030,t); ag=lambda t:lerp(.98,-1.05,t); Q=[B.torso(ag(t),zg(t),.0215-.004*bump(t,.15)) for t in np.linspace(0,1,24)]; ribbon(sh,Q,axis,.042,.006,STRAP,wP)
    Q=[B.torso(lerp(math.pi-1.05+.0,math.pi+1.10,t)*1.,lerp(1.030,zsh+.005,t),.010) for t in np.linspace(0,1,18)]; Q=[B.torso(-(lerp(math.pi-1.05,math.pi+1.02,t)),zg(1-t),.0095) for t in np.linspace(0,1,18)]; ribbon(sh,Q,axis,.036,.005,STRAP,wP)
    for t in(.27,.41,.55,.69,.83):   # throwing knives
        p=B.torso(ag(t),zg(t),.0275); n=unit(p-axis(p)); up=unit(Z+unit(np.cross(Z,n))*-.45); up=unit(up-n*(up@n)); sd=np.cross(n,up); wt=wP(p)
        slab(sh,p-up*.020,n,up,.0125,.036,.0085,VEST,wt,3.,14); slab(sh,p-up*.050,n,up,.0085,.010,.0095,BRIGHT,wt,2.,10); ribbon(sh,[p-up*.004+sd*x+n*(.0085-8*x*x) for x in(-.016,-.006,.006,.016)],lambda q:q-n,.010,.003,STRAP,wt)
        sh.tube([p+up*.018+sd*x+n*.004 for x in(-.013,0,.013)],.0038,IRON,wt,6,False); sh.tube([p+up*y+n*.004 for y in(.018,.034,.052)],.0052,DARK,wt,7,False); sh.stud(p+up*.052+n*.004,up,.0068,IRON,wt,.8,8)
    LG=B.base['cloth_00_legs']['co']
    for s,Sd in((1,'Left'),(-1,'Right')):
        A_=J[Sd+'Arm']; f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.022,0,-.018]); big=s>0
        # ---- a rolled sleeve, and the shoulder: feathers on the left, a small leather cap on the right
        La=f_-A_; ua=B.limb('cloth_00_body',A_,La,-.05,1.12,14,28,Z,-Y); T28=np.linspace(0,2*np.pi,28,endpoint=False); sh.sign=lambda p:A_+La*((p-A_)@La/(La@La))
        sh.grid([[ua(t,q,.007+.003*math.sin(q*22+t)) for t in T28] for q in np.linspace(-.02,.93,12)],COAT,wT,True)
        for q in(.86,.93): sh.tube([ua(t,q+.012*math.sin(t+q*30),.010) for t in T28],.0105,FUR if q<.9 else COAT,wT,7)
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.72)**2-(min(u,0)*.58)**2,.05)); q=(.118 if big else .112)*r+g; return cx+np.array([s*u*.144,math.sin(ph)*q*1.02,math.cos(ph)*q*1.04+.006])
        sh.sign=lambda p: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        for u0,u1,g,sp in(((-.56,.58,.006,96),) if big else ((.22,.74,.002,86),(-.50,.40,.009,92))): sh.plate(lambda u,v:cop(lerp(u0,u1+.06*(max(0,1-abs(2*u-1)/.8)-.5),v),math.radians(lerp(-sp,sp,u)),g+.004*v),wt,16,4,VEST,STRAP,rim=.011,lift=.003,solid=True)
        if big:
            pelt(sh,lambda u,v:cop(lerp(-.62,.72,v),math.radians(lerp(-98,98,u)),.014+.010*math.sin(v*2.6)),12,5,.066,.0150,WOLF,wt,lambda p:cx,rs,.26,back=lambda u:step((u-.66)/.3))
            for ph,L in((-52,.052),(-18,.064),(18,.064),(52,.052)): p=cop(.52,math.radians(ph),.034); fang(sh,p,unit(p-cx)*.7+np.array([s*.6,0,-.45]),Z,L,.0095,wt)
        else:
            pelt(sh,lambda u,v:cop(lerp(-.60,.02,v),math.radians(lerp(-92,92,u)),.018),11,2,.056,.0135,WOLF,wt,lambda p:cx,rs,.26,back=lambda u:step((u-.66)/.3))
            for ph in(-60,-20,20,60): p=cop(.46,math.radians(ph),.0125); sh.stud(p,p-cx,.0065,BRIGHT,wt)
        # ---- forearms: wound with cloth, a laced leather guard on top
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,-.02,.95,13,32,Z,-Y); b.sign=lambda p: f_+L*((p-f_)@L/(L@L)); TT=np.linspace(0,2*np.pi,26,endpoint=False)
        b.grid([[fn(t,q,.004) for t in TT] for q in(.12,.35,.65,.93)],DARK,wb,True)
        for i in range(8): q=.17+.098*i; ribbon(b,[fn(t,min(q+.026*math.sin(t+i*1.9),.95),.0075+.0015*(i%2)) for t in TT],b.sign,.032,.0040,COAT if i%4!=2 else STRAP,wb,True)
        b.plate(lambda u,v:(lambda t:fn(t,lerp(.24-.05*bump(t,.6),.84,v),.0165+.004*(1-v)))(lerp(-1.25,1.25,u)),wb,14,5,VEST,STRAP,rim=.011,lift=.003,thick=.005,solid=True)
        for q in(.34,.54,.74): ribbon(b,[fn(t,q,.0165) for t in np.linspace(1.2,2*math.pi-1.2,12)],b.sign,.014,.004,STRAP,wb); [b.stud(fn(t,q,.0225),fn(t,q,.03)-fn(t,q,0),.0055,BRIGHT,wb) for t in(-1.02,1.02)]
        pelt(b,lambda u,v:fn(u*2*math.pi,lerp(.30,.14,v),.016+.012*v),12,1,.040,.0115,WOLF,wb,b.sign,rs,.30,True)
        if big:
            for t in(-.55,0,.55): p=fn(t,.60,.024); fang(b,p,unit(L)*1.0+unit(p-b.sign(p))*.30,unit(p-b.sign(p)),.092,.0098,wb)
        for t in((-.35,.35) if big else (0,)): b.plate(lambda u,v:fn(t+(u-.5)*.36,lerp(.32,.76,v),.0225+.003*(1-v)),wb,3,4,IRON,IRON,rim=.004,lift=.001,thick=.004)
        # ---- gloves
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:(lambda t:h+X*s*lerp(-.052,.010,v)+(gn(t,-.02,0)-(h-X*s*.02))+unit(gn(t,-.02,0)-(h-X*s*.02))*(.007+.008*(1-v)**1.6))(u*2*math.pi),wc,26,3,VEST,STRAP,rim=.009,closed=True)
        g_.plate(lambda u,v:gn(math.radians(lerp(-70,70,u)),lerp(.012,.058-.012*abs(2*u-1),v),.005),wh_,10,2,VEST,STRAP,rim=.006,lift=.002,thick=.004); ribbon(g_,[gn(t,-.008,.009) for t in TT],g_.sign,.013,.004,STRAP,wc,True)
        # ---- legs: a knee pad, thigh straps, and a sheathed knife on the right
        l=S['legs']; K=J[Sd+'Leg']; ft=J[Sd+'Foot']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}
        l.plate(lambda u,v:(lambda x,y:lf(x*1.10,F(kz+y*(.066-.014*x*x)),.019+.015*(1-y*y)*(1-.4*x*x)))(2*u-1,2*v-1),wk,14,7,VEST,STRAP,rim=.011,lift=.003,thick=.005,solid=True)
        for dz in(-.030,.030): ribbon(l,[lf(t,F(kz+dz),.007) for t in np.linspace(1.08,2*math.pi-1.08,14)],l.sign,.016,.004,STRAP,wk)
        for z in((kz+.115,kz+.165) if not big else (kz+.105,)): ribbon(l,[lf(t,F(z+.006*math.sin(t)),.011) for t in T28],l.sign,.022,.005,STRAP,wu,True)
        if not big:
            zk=kz+.140; p=lf(1.35,F(zk),.017); n=unit(p-l.sign(p)); slab(l,p-Z*.018,n,Z,.017,.056,.012,VEST,wu,3.,16); slab(l,p-Z*.066,n,Z,.011,.012,.013,BRIGHT,wu,2.,10); q=p+Z*.040+n*.006; e=np.cross(n,Z); l.tube([q+e*x for x in(-.018,0,.018)],.0045,IRON,wu,6,False); l.tube([q+Z*y for y in(0,.022,.046)],.0065,DARK,wu,7,False); l.stud(q+Z*.046,Z,.0085,IRON,wu,.8,8)
        else: p=lf(.9,F(kz+.105),.018); l.buckle(p,unit(lf(1.,F(kz+.105),0)-lf(.8,F(kz+.105),0)),Z,unit(p-l.sign(p)),.026,.028,.003,BRIGHT,wu)
        # ---- tall soft boots with a folded cuff
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots')
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2]); zt_=kz-.080
        bo.plate(lambda u,v:(lambda t,z:shin(t,z,.006+.0035*math.sin(z*95+1.5*math.cos(t))*step((.30-z)/.06)))(u*2*math.pi,lerp(.120,zt_,v)),wd,28,12,VEST,VEST,rim=.008,closed=True)
        bo.plate(lambda u,v:(lambda t:shin(t,lerp(zt_-.062-.016*math.cos(t),zt_+.004,v),.013+.014*(1-v)**1.3))(u*2*math.pi),wd,28,3,STRAP,VEST,rim=.009,lift=.002,closed=True)
        pelt(bo,lambda u,v:shin(u*2*math.pi,lerp(zt_+.004,zt_-.050,v),.018+.010*v),13,1,.050,.0135,WOLF,wd,bo.sign,rs,.28,True)
        for i,z in enumerate((.165,.215,.265)): ribbon(bo,[shin(t,z+.010*math.sin(t+i*2),.010) for t in T28],bo.sign,.017,.004,STRAP,wd,True); p=shin(1.25,z+.010*math.sin(1.25+i*2),.016); bo.buckle(p,unit(shin(1.35,z,.02)-shin(1.15,z,.02)),Z,unit(p-bo.sign(p)),.022,.022,.0028,BRIGHT,wd)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); bo.sign=lambda p: np.array([ot[0],p[1],.02]); low_=lambda q:np.array([q[0],q[1],max(q[2],.012)])
        bo.plate(lambda u,v:low_(fl(math.radians(lerp(-80,80,u)),lerp(Lf*(.55+.18*abs(2*u-1)),Lf*.95,v),.004)),wo,10,2,STRAP,VEST,rim=.007,lift=.002,thick=.004,solid=True); ribbon(bo,[low_(fl(math.radians(t),Lf*(.24+.05*math.cos(math.radians(t))),.004)) for t in np.linspace(-84,84,13)],bo.sign,.020,.005,STRAP,wo)
    # ---- hood under a wolf's head, a deep fur collar and a string of fangs
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2; zt=head[:,2].max(); ze=J['Head'][2]+.098; zlo=J['Head'][2]-.022
    yf=head[(abs(head[:,2]-ze)<.05)&(abs(head[:,0]-c[0])<.03)][:,1].min(); yb=c[1]+hr[1]+.046; cz=ze+.004; hc=np.array([c[0],c[1]+.02,cz]); H.sign=lambda p:hc
    def hood(u,v):   # rings round the face opening, closing behind the head
        q=u*2*math.pi; x,z=math.sin(q),math.cos(q); e=(abs(x)**2.25+abs(z)**2.25)**(-1/2.25); w=v**.9; k=(1-(max(w-.16,0)/.84)**2.0)**(1/2.0) if w<1 else 0.; k=max(k,.02); open_=1-(.07+.36*max(z,0)**2)*(1-step(w/.30))
        rx=(hr[0]+.030)*(1+.05*math.sin(math.pi*min(w*1.4,1))); rz=(zt+.030-cz) if z>0 else (cz-zlo+.030); fold=.0075*math.cos(q*7+1.2)*step(w/.3)*(1 if z<.2 else .25); up_=.018*bump(wrap(q),.50)*(1-.55*w)*step(k*2); dn=.026*bump(wrap(q-math.pi),.45)*(1-w)
        return np.array([c[0]+x*e*(rx*open_+fold)*k,yf+.004-.024*max(z,0)*(1-w)+(yb-yf-.004)*w+.040*w*w*max(-z,0)*0+.018*w*max(z,0),cz+z*e*(rz*open_+fold)*k+up_-dn+.012*w])
    H.plate(hood,wh,40,11,FUR,STRAP,rim=.014,lift=.004,thick=.006,closed=True,only='bottom',solid=True)
    top_=lambda u,v:hood(lerp(-.30,.30,u),lerp(.13,.93,v)); pelt(H,lambda u,v:top_(u,v)+unit(top_(u,v)-hc)*.006,15,7,.050,.0135,WOLF,wh,lambda p:hc,rs,.16)
    # the wolf: a skull that runs out into a muzzle over the brow, ears, eyes and the upper teeth
    H.grid([[hood(u,v)*.93+hc*.07 for u in np.linspace(0,1,30,endpoint=False)] for v in np.linspace(0,.9,8)],DARK,wh,True)
    o=hood(0,.16)+Z*.010; n0=len(H.v); sec=[(.050,.006,.066,.030),(.020,.018,.068,.036),(-.012,.020,.060,.036),(-.040,.008,.044,.030),(-.066,-.004,.034,.025),(-.090,-.012,.029,.021),(-.106,-.018,.021,.015),(-.111,-.020,.008,.006)]
    ring_=lambda y,z,w,h:[o+np.array([math.sin(t)*w*(1-.10*max(math.cos(t),0)),y,z+(math.cos(t) if math.cos(t)>0 else .55*math.cos(t))*h]) for t in np.linspace(0,2*np.pi,20,endpoint=False)]
    G=[ring_(*q) for q in sec]; H.grid(G,lambda i,j:PALE if 5<=j<=14 else FUR,wh,True); H.cap(G[-1],DARK,wh); H.sign=lambda p:o
    p=o+np.array([0,-.106,-.008]); slab(H,p,unit(np.array([0,-1,.35])),Z,.0150,.0110,.0090,DARK,wh,2.2)
    for s in(1,-1):
        for y,L,r in((-.098,.024,.0052),(-.084,.046,.0078),(-.064,.022,.0056),(-.046,.024,.0060),(-.028,.022,.0060),(-.010,.018,.0056)): i=min(range(len(sec)),key=lambda k:abs(sec[k][0]-y)); fang(H,o+np.array([s*sec[i][2]*.84,y,sec[i][1]-sec[i][3]*.34]),-Z+X*s*.12,Y*.5,L,r,wh)
        e=o+np.array([s*.046,-.030,.036]); n=unit(np.array([s*.62,-.55,.50])); slab(H,e,n,unit(np.array([-s*.5,-.4,.5])),.0135,.0066,.0036,DARK,wh,1.7); slab(H,e+n*.004,n,unit(np.array([-s*.5,-.4,.5])),.0080,.0036,.0024,BRIGHT,wh,1.7)
        for k in range(5): q=o+np.array([s*lerp(.030,.066,k/4),-.026+.012*k,.050-.010*k]); lock(H,q,Y*1.0+X*s*.35+Z*.35,.046,.0110,WOLF[k%3],wh)
        for k in range(4): q=o+np.array([s*(.062+.004*k),-.010+.018*k,.004-.010*k]); lock(H,q,Y*.8+X*s*.55-Z*.45,.050,.0125,PALE if k%2 else FUR,wh)
        b0=o+np.array([s*.052,.040,.040]); d=unit(np.array([s*.34,.22,1.])); T=np.linspace(0,1,8); w_=[.033*math.sin(min(t*1.5+.75,math.pi/2))*(1-t)**.8+.0012 for t in T]; q_=unit(np.array([s*.35,-1,.2]))
        horn(H,[b0+d*.088*t-Z*.010 for t in T],w_,FUR,wh,9,.45); horn(H,[b0+d*.074*t+q_*.0085-Z*.002 for t in T],[x*.66 for x in w_],DARK,wh,7,.35)
    H.v[n0:]=[tuple(o+(np.array(p)-o)*np.array([1.30,1.34,1.30])+Z*.004) for p in H.v[n0:]]   # larger than life, so it reads from behind the player
    H.sign=lambda p: np.array([nc[0],nc[1],p[2]-.05]); wn=lambda p:(lambda k:{'PT_Head':.35*k,'PT_Neck':.45,'PT_Spine3':.55-.35*k})(step((p[2]-zc)/.06))
    H.plate(lambda u,v:(lambda a:ell(a,lerp(.052,.020,v**.8),lerp(zc-.006,zc+.074,v)))(u*2*math.pi),wn,28,3,COAT,COAT,rim=.010,lift=.003,thick=.005,closed=True,only='bottom')
    pelt(H,lambda u,v:(lambda a:ell(a,lerp(.034,.104-.044*bk(a),v),lerp(zc+.026,zc-.050-.026*max(0,1-abs(wrap(a))/.9),v)))(u*2*math.pi),25,3,.060,.0140,WOLF,wn,lambda p:np.array([nc[0],nc[1],zc-.09]),rs,.42,True,lambda u:bk(u*2*math.pi))
    H.sign=axis; cord=lambda t:B.torso(lerp(-.86,.86,t),zsh-.030-.105*math.sin(math.pi*t)**.8,.026); H.tube([cord(t) for t in np.linspace(0,1,22)],.0032,STRAP,wT,5,False)
    for i in range(9): p=cord((i+.5)/9); n=unit(p-axis(p)); fang(H,p+n*.003,-Z+n*.10,n,(.034,.044,.052)[min(i,8-i) if min(i,8-i)<3 else 2],.0072,wT)
    # ---- what the body lends
    LJ=J['LeftLeg'][2]; mid_=lambda p:(lambda m:(m.min()+m.max())/2)(LG[(abs(LG[:,2]-p[2])<.03)&(LG[:,0]*p[0]>0)][:,1])   # the knee pad hides the front of the knee
    B.lend(S['legs'],'cloth_00_legs',DARK,None,lambda p:p[2]>=LJ-.14 and not(abs(p[2]-LJ)<.040 and p[1]<mid_(p)-.036)); B.lend(S['boots'],'cloth_00_boots',VEST,None,lambda p:p[2]<.165); B.lend(S['gloves'],'cloth_00_gauntlets',DARK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.012); B.lend(S['body'],'cloth_00_body',DARK,None,lambda p:abs(p[0])>lerp(xsh,abs(J['LeftForeArm'][0]),.72))
    B.write(S,UV,f'{OUT}/nighthound_{sex.lower()}_{{}}.glb',alone=('helmet',))
os.makedirs(OUT,exist_ok=True)
for s in(sys.argv[4:] or['Male','Female']): run(s)
