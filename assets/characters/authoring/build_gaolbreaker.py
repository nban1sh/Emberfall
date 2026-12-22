"""Models the Gaolbreaker set (crypt section 2, the Gaol of Oaths, ranger and stalker) after Nick's Shadowweave
concept: black and purple leather with thorned lilac edges, a deep hood, a half mask and long hanging strips.
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_gaolbreaker.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/gaolbreaker"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
IRON,STUD,BRASS,HORN,BROWN,DARK,BLACK,HOOD,MASK='leather2','metal3','metal1','metal1','leather1','leather2','leather3','cloth2','cloth3'
def thorns(sh,P,line,inn,n,w,L,col,wt,g=.0045,seed=0):
    """A flat edging that lies on a surface P(x,y,lift) along line(t), with thorns of length L pointing along inn(t)."""
    cols=[]; k_=lambda k:.62+.38*abs(math.sin(k*2.4+seed))
    for k in range(n):
        for f,l in((0,w),(.24,w*1.05),(.40,w+.35*(L-w)*k_(k)),(.56,w+(L-w)*k_(k)),(.62,w+.30*(L-w)*k_(k)),(.76,w*1.05)): cols.append(((k+f)/n,l))
    cols.append((1.,w)); G=[]
    for q,h in((0,-.002),(.12,1.),(.62,1.),(1.,-.002/g)):
        r=[]
        for t,l in cols: x,y=line(t); dx,dy=inn(t); r.append(P(x+dx*l*q,y+dy*l*q,g*h))
        G.append(r)
    sh.grid(G,col,wt)
def run(sex):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']); J=B.J; S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    wT=B.near('cloth_00_body'); sh=S['body']; zsh=J['LeftArm'][2]; xsh=abs(J['LeftArm'][0])
    axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2; zc=max(zsh+.075,nk[:,2].min()+.03)
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18)
    hips=B.ring('cloth_00_body',1.0); wB=hips
    def wM(p):
        if p[2]>1.08: return wT(p)
        if p[2]>1.0: k=(p[2]-1.0)/.08; a=wT(p); m={b:a.get(b,0)*k+hips.get(b,0)*(1-k) for b in{**a,**hips}}; m=dict(sorted(m.items(),key=lambda t:-t[1])[:4]); q=sum(m.values()); return{b:x/q for b,x in m.items()}
        k=.80*np.clip((1.0-p[2])/.23,0,1); q=.5+.5*math.tanh(p[0]/.09); return{'PT_Hips':1-k,'PT_LeftUpLeg':k*q,'PT_RightUpLeg':k*(1-q)}
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.98-p[2])/.20,0,1)**.8))
    # ---- jerkin: dark front between purple sides, thorned lilac along the joins, and a seam down the middle
    sh.sign=axis; tor=lambda a,z,g:B.torso(a,z,.012+g,False); nA=len(B.A)
    G=[[tor(a,z,0) for a in B.A] for z in np.linspace(.80,zsh+.03,18)]
    hem=np.array(G[0]); sh.grid([hem*np.array([.95,1,1])+np.array([0,0,.012]),hem],BLACK,wM,True)
    sh.grid(G,lambda i,j:BLACK if i<5 else (BLACK if j<8 or j>=nA-8 else BROWN if j<26 or j>=nA-26 else DARK),wM,True)
    a0=8*2*math.pi/nA
    for s in(1,-1):
        thorns(sh,tor,lambda t:(s*(a0+.05),lerp(1.02,zsh-.075,t)),lambda t:(-s*7.,0),6,.010,.040,BRASS,wT,g=.008,seed=s)
        thorns(sh,tor,lambda t:(s*(math.pi-.95),lerp(1.02,zsh-.075,t)),lambda t:(s*7.,0),5,.009,.030,BRASS,wT,g=.008,seed=2+s)
    for a in(0,): ribbon(sh,[tor(a,z,.004) for z in np.linspace(1.02,zsh-.07,12)],axis,.011,.005,BRASS,wT)
    # ---- yoke: a pointed leather collar over chest, back and shoulders
    C0=np.array([0,B.C(zsh-.07),zsh-.07]); bv=B.base['cloth_00_body']['bvh']; E=np.radians(np.linspace(-62,82,44)); lim=xsh+.004
    R=np.full((len(E),nA),np.nan)
    for i,e in enumerate(E):
        for j,a in enumerate(B.A):
            d=np.array([math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)]); h=bv.ray_cast(Vector(C0),Vector(d),.6)[0]; r=np.linalg.norm(np.array(h)-C0) if h else np.nan
            nx=1/math.sqrt((math.sin(a)/(nr[0]+.020))**2+(math.cos(a)/(nr[1]+.020))**2)
            if not h or e>.9: r=np.nanmax([r if r<.3 else np.nan,nx/max(math.cos(e),.12)]) if e>.4 else .13
            R[i,j]=min(r,lim/max(abs(d[0]),1e-6))
    raw=R.copy()
    for _ in range(7): R=(np.roll(R,1,1)+np.roll(R,-1,1)+2*R)/4; P_=np.pad(R,((1,1),(0,0)),'edge'); R=(P_[:-2]+P_[2:]+2*P_[1:-1])/4
    R=np.maximum(R,raw-.004)
    for _ in range(3): R=(np.roll(R,1,1)+np.roll(R,-1,1)+2*R)/4; P_=np.pad(R,((1,1),(0,0)),'edge'); R=(P_[:-2]+P_[2:]+2*P_[1:-1])/4
    def rad(e,a):
        f=np.clip((e-E[0])/(E[-1]-E[0])*(len(E)-1),0,len(E)-1.001); i=int(f); f-=i; g=(a%(2*np.pi))/(2*np.pi)*nA; j=int(g)%nA; g-=int(g); k=(j+1)%nA
        return(R[i,j]*(1-g)+R[i,k]*g)*(1-f)+(R[i+1,j]*(1-g)+R[i+1,k]*g)*f
    def mp(a,e,off): d=np.array([math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)]); return C0+d*(rad(e,a)+off)
    es=np.linspace(E[0],E[-1],90); lo=[];hi=[]
    for a in B.A:
        zb=zsh-.070-.085*max(0,1-abs(wrap(a))/.75)+.10*step((abs(math.sin(a))-.72)/.25)+.050*bk(a)*(abs(math.sin(a))<.9)*step((.95-abs(math.sin(a)))/.25); pts=[mp(a,e,.018) for e in es]; lo.append(next((e for e,p in zip(es,pts) if p[2]>=zb),0.)); nx=1/math.sqrt((math.sin(a)/(nr[0]+.030))**2+(math.cos(a)/(nr[1]+.030))**2)
        hi.append(next((e for e,p in zip(es,pts) if e>.3 and (p[2]>zc-.004 or math.hypot(p[0],p[1]-C0[1])<nx)),es[-1]))
    lo,hi=smooth(lo,2),smooth(np.maximum(hi,smooth(hi,30)),12); at=lambda T,a:np.interp(a%(2*np.pi),B.A,T,period=2*np.pi)
    man=lambda a,v,g:mp(a,lerp(at(lo,a),at(hi,a),v),.021-.009*bk(a)+.004*(1-v)+g)
    def wS(p): k=.55*step((abs(p[0])-.07)/.09); q='Left' if p[0]>0 else 'Right'; return{'PT_Spine3':1-k,f'PT_{q}Shoulder':k}
    sh.sign=lambda p:C0; sh.plate(lambda u,v:man(u*2*math.pi,v,0),wS,48,6,BROWN,BRASS,rim=.012,lift=.005,closed=True)
    for a in(.42,-.42): p=man(a,.30,.001); sh.stud(p,p-C0,.010,STUD,wS,.6,8)
    ribbon(sh,[man(0,v,.001) for v in np.linspace(.10,.9,7)],lambda p:C0,.010,.004,BRASS,wS)
    ell=lambda a,g,z:np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+g),z]); sh.sign=lambda p: np.array([nc[0],nc[1],p[2]])
    sh.plate(lambda u,v:ell(u*2*math.pi,lerp(.024,.022,v),lerp(zc-.030,zc+.030,v)),lambda p:{'PT_Neck':.5,'PT_Spine3':.5},24,2,HOOD,HOOD,rim=.008,closed=True,only='top')
    # ---- crossed wraps, a belt with a lilac buckle, and loose ends
    sh.sign=axis; off=lambda a:.030-.025*bk(a)
    for s in(1,-1):
        P=[B.torso(s*a,z,(.020 if s>0 else .025)-.010*bk(a)) for a,z in zip(np.linspace(-.42,2.75,26),lerp(1.215,1.03,np.linspace(0,1,26)**.8))]; ribbon(sh,P,axis,.026,.005,BLACK,wT)
        P=[B.torso(s*a,z,.022-.010*bk(a)) for a,z in zip(np.linspace(-.30,2.4,22),np.linspace(1.17,1.02,22))]; ribbon(sh,P,axis,.018,.004,DARK,wT)
    bt=[B.torso(a,1.005,off(a)) for a in B.A[::2]]; ribbon(sh,bt,axis,.046,.009,DARK,wB,True); ribbon(sh,[B.torso(a,.965,off(a)-.003) for a in B.A[::2]],axis,.030,.007,BLACK,wB,True)
    p=bt[0]; sh.buckle(p-Y*.012,X,Z,-Y,.052,.052,.0055,BRASS,wB); sh.tube([p-Y*.013+X*x for x in(-.024,0,.018)],.003,BRASS,wB,5,False)
    # ---- long strips: the front ones ride on the thighs, the rest swing from the hips
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.98-p[2])/.20,0,1)**.8)) 
    LG=B.base['cloth_00_legs']['co']; KZ=J['LeftLeg'][2]
    def low_z(p): return np.array([0,0,min(p-.80,0)])
    for i,a in enumerate((1.62,1.98,2.34,2.70,3.06)):
        for s in(1,-1):
            L=KZ+.085+.016*math.sin(i*2.3+s); f=lambda u,v,a=a,s=s,L=L:(lambda x,z:B.torso(s*(a+x*.150),max(z,.80),lerp(.016,.034,step((2.2-a)/.5))+.020*(1-v)*step((2.7-a)/.6))+low_z(z))(lerp(-1,1,u),lerp(L-.010*(1-(2*u-1)**2),.955,v))
            sh.plate(f,legs(.5+.5*s*math.tanh(math.sin(a)*2.6),.82),2,7,BROWN if i%2 else DARK,BROWN if i%2 else DARK,rim=.006,lift=.002,thick=.004,solid=True)
    def mid(u,v): x=lerp(-1,1,u); z=lerp(KZ+.075-.012*(1-x*x),.965,v); e=B.torso(x*.045/.17,max(z,.90),.030); y0=B.torso(0,.93,.046)[1]; return np.array([x*.046,lerp(y0,e[1],np.clip((z-.90)/.05,0,1))+.008*x*x,z])
    sh.plate(mid,legs(.5,.90),3,7,BROWN,BROWN,rim=.007,lift=.002,thick=.004,solid=True)
    for s,Sd in((1,'Left'),(-1,'Right')):
        # ---- shoulders, then a pointed band down the arm
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.018,0,-.018]); sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.74)**2-(min(u,0)*.50)**2,.05)); q=.112*r+g+.006*bump(ph,.22); return cx+np.array([s*u*.140,math.sin(ph)*q*1.02,math.cos(ph)*q*1.05+.004])
        for u0,u1,g,sp,col in((.34,.92,.003,84,DARK),(-.34,.46,.015,94,DARK)):   # two lapped pads that end in points
            sh.plate(lambda u,v,u0=u0,u1=u1,g=g,sp=sp:cop(lerp(u0,u1+.30*max(0,1-abs(2*u-1)/.55)-.10,v),math.radians(lerp(-sp,sp,u)),g+.004*v+.010*v*max(0,1-abs(2*u-1)/.4)),wt,18,3,col,BRASS,rim=.012,lift=.004,solid=True)
        for u,ph,g,LL in((-.05,-38,.019,.050),(-.05,38,.019,.050),(.02,0,.020,.062)): p=cop(u,math.radians(ph),g); hook(sh,p,p-cx+np.array([s*.05,0,0]),[-s*.35,0,1.],.012,LL,HORN,wt,5)
        f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; La=f_-A_; ua=B.limb('cloth_00_body',A_,La,.05,1.0,12,28,Z,-Y); wa_={f'PT_{Sd}Arm':1.}; sh.sign=lambda p,A_=A_,La=La: A_+La*((p-A_)@La/(La@La))
        for v0,v1,g in((.42,.80,.009),):
            sh.plate(lambda u,v,v0=v0,v1=v1,g=g:(lambda t:ua(t,lerp(v0,v1+.10*max(0,1-abs(wrap(t))/.9),v),g+.005*v))(u*2*math.pi),wa_,20,2,DARK,BRASS,rim=.010,closed=True,only='top')
        # ---- bracer: dark leather with flared lilac ends and a rib
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,.05,.95,12,32,Z,-Y); b.sign=lambda p,f_=f_,L=L: f_+L*((p-f_)@L/(L@L))
        b.plate(lambda u,v:fn(u*2*math.pi,lerp(.17,.88,v),.012+.006*(1-v)),wb,22,3,DARK,DARK,rim=.006,closed=True)
        for v0,v1,g0,g1 in((.13,.25,.030,.019),(.80,.91,.016,.024)): b.plate(lambda u,v,v0=v0,v1=v1,g0=g0,g1=g1:fn(u*2*math.pi,lerp(v0,v1,v),lerp(g0,g1,v)),wb,22,1,BRASS,BRASS,rim=.006,closed=True)
        for t in(0,): ribbon(b,[fn(t,q,.0165-.003*q) for q in np.linspace(.24,.82,8)],b.sign,.011,.005,BRASS,wb)
        for q in(.42,.60):
            P=[fn(t,q,.015) for t in np.linspace(math.radians(52),math.radians(308),18)]; ribbon(b,P,b.sign,.020,.005,BROWN,wb); u=unit(P[5]-b.sign(P[5])); b.buckle(P[5]+u*.007,unit(P[6]-P[4]),unit(L),u,.024,.026,.0028,BRASS,wb)
        # ---- glove: short cuff and a lilac line over the hand
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:gn(u*2*math.pi,lerp(-.045,.014,v),.010+.010*(1-v)),wc,20,2,DARK,BRASS,rim=.008,closed=True)
        g_.plate(lambda u,v:gn(math.radians(lerp(-62,62,u)),lerp(.004,.080-.022*abs(2*u-1)**1.5,v),.0065),wh_,8,2,DARK,BRASS,rim=.006,lift=.0025,thick=.004)
        for t in(-.5,0,.5): p=gn(t,.058-.012*abs(t),.010); g_.stud(p,p-g_.sign(p),.005,STUD,wh_,.8,7)
        # ---- legs: pointed leather over the thigh, wrapped knees
        l=S['legs']; K=J[Sd+'Leg']; LG=B.base['cloth_00_legs']['co']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}
        T0,T1,Tm=math.radians(-66),math.radians(140),math.radians(18)
        zlow=lambda t: kz+.052+.115*(abs(t-Tm)/((T1-Tm) if t>Tm else (Tm-T0)))**1.15
        flare=lambda t,z:.009+.008*step((.80-z)/.22)*bump(t-Tm,1.2)
        th=lambda t,z,g:lf(t,F(z),flare(t,z)+g)
        l.plate(lambda u,v:(lambda t:th(t,lerp(zlow(t),.815,v),0))(lerp(T0,T1,u)),wu,16,5,DARK,BRASS,rim=.011,lift=.0035,thick=.005,solid=True)
        for t0,t1,k in((T0+.04,Tm,4),(Tm,T1-.04,5)): thorns(l,th,lambda t,t0=t0,t1=t1:(lerp(t0,t1,t),zlow(lerp(t0,t1,t))+.003),lambda t:(0,1.),k,.010,.034,BRASS,wu,seed=t0)
        ribbon(l,[lf(t,F(kz+.13),.005) for t in np.linspace(T1-.1,2*math.pi+T0+.1,14)],l.sign,.022,.006,DARK,wu)
        for i,(z,t_,w_) in enumerate(((kz+.036,.08,.040),(kz+.002,-.10,.040),(kz-.034,.08,.040))):
            m=.5+.5*math.tanh((z-kz)/.03); P=[lf(t,F(z+t_*.12*math.sin(t)),.0075) for t in np.linspace(0,2*np.pi,20,endpoint=False)]; ribbon(l,P,l.sign,w_,.0055,BROWN if i%2 else DARK,{f'PT_{Sd}UpLeg':m,f'PT_{Sd}Leg':1-m},True)
        for i,t0 in enumerate((-30,12,54,92)):   # front strips, from the belt down over the thigh
            t0=math.radians(t0); L=kz+.080+.018*math.sin(i*2.1)
            def fr(u,v,t0=t0,L=L):
                x=lerp(-1,1,u); z=lerp(L-.010*(1-x*x),.965,v); t=t0+x*.26; q=lf(t,F(min(z,.84)),.031+.010*(1-v)); w=lf(t,F(.84),.031); a=math.atan2(w[0],-(w[1]-B.C(.84))); return q if z<.80 else lerp(q+np.array([0,0,z-q[2]]),B.torso(a,max(z,.80),.030),step((z-.80)/.10))
            sh.sign=axis; sh.plate(fr,lambda p:(lambda m:{'PT_Hips':1-m,f'PT_{Sd}UpLeg':m})(.94*step((.945-p[2])/.13)),2,7,BROWN if i%2 else DARK,BROWN if i%2 else DARK,rim=.006,lift=.002,thick=.004,solid=True)
        # ---- greave: dark leather with a broad thorned lilac border over a leather boot
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots'); ft=J[Sd+'Foot']
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2])
        bo.plate(lambda u,v:shin(u*2*math.pi,lerp(.125,kz-.080,v),.010),wd,20,3,DARK,DARK,rim=.012,closed=True,only='top')
        half=1.12; zt_=lambda x:kz-.022-.030*(1-abs(x))**1.2+.012*bump(x,.25); zb_=lambda x:.128+.052*abs(x)**1.1; gs=lambda x,z,g:shin(x*half*lerp(.80,1.0,step((z-.15)/.25)),z,.017+.009*bump(x,.22)+g)
        bo.plate(lambda u,v:(lambda x:gs(x,lerp(zb_(x),zt_(x),v),0))(lerp(-1,1,u)),wd,12,5,IRON,BRASS,rim=.013,lift=.004,solid=True)
        thorns(bo,gs,lambda t:(lerp(-.88,.88,t),zt_(lerp(-.88,.88,t))-.004),lambda t:(0,-1.),6,.018,.052,BRASS,wd,seed=1); thorns(bo,gs,lambda t:(lerp(.80,-.80,t),zb_(lerp(.80,-.80,t))+.004),lambda t:(0,1.),5,.018,.046,BRASS,wd,seed=2)
        for z in(.20,.33):
            P=[shin(t,z,.013) for t in np.linspace(1.05,2*math.pi-1.05,16)]; ribbon(bo,P,bo.sign,.020,.006,BROWN,wd); u=unit(P[4]-bo.sign(P[4])); bo.buckle(P[4]+u*.008,unit(P[5]-P[3]),Z,u,.026,.026,.003,BRASS,wd)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); bo.sign=lambda p: np.array([ot[0],p[1],.02])
        def toe(t,y,g): q=fl(t,min(max(y,0),Lf),.007+g); return np.array([q[0],q[1],max(q[2],.012)])
        bo.plate(lambda u,v:(lambda t:toe(t,lerp(Lf*(.40+.22*abs(2*u-1)**1.3),Lf*.93,v),.003*bump(t,.25)))(math.radians(lerp(-84,84,u))),wo,10,2,IRON,BRASS,rim=.008,lift=.003,thick=.004,solid=True)
        ribbon(bo,[toe(t,Lf*.16,.002) for t in np.linspace(-1.4,1.4,14)],bo.sign,.018,.005,BROWN,wo)
    # ---- hood, cowl and half mask
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2; zt=head[:,2].max(); ze=J['Head'][2]+.098; zlo=J['Head'][2]-.022
    yf=head[(abs(head[:,2]-ze)<.05)&(abs(head[:,0]-c[0])<.03)][:,1].min(); yb=c[1]+hr[1]+.046; cz=ze+.004; H.sign=lambda p:np.array([c[0],c[1]+.02,cz])
    def hood(u,v):   # rings round the face opening, closing behind the head
        q=u*2*math.pi; x,z=math.sin(q),math.cos(q); e=(abs(x)**2.25+abs(z)**2.25)**(-1/2.25); w=v**.9
        k=(1-(max(w-.16,0)/.84)**2.0)**(1/2.0) if w<1 else 0.; k=max(k,.02); open_=1-(.10+.40*max(z,0)**2)*(1-step(w/.30))
        rx=(hr[0]+.030)*(1+.05*math.sin(math.pi*min(w*1.4,1))); rz=(zt+.030-cz) if z>0 else (cz-zlo+.030)
        fold=.0075*math.cos(q*7+1.2)*step(w/.3)*(1 if z<.2 else .25)
        up_=.030*bump(wrap(q),.34)*(1-.55*w)*step(k*2); dn=.026*bump(wrap(q-math.pi),.45)*(1-w)
        return np.array([c[0]+x*e*(rx*open_+fold)*k,yf-.014-.030*max(z,0)*(1-w)+(yb-yf+.014)*w+.018*w*max(z,0),cz+z*e*(rz*open_+fold)*k+up_-dn+.012*w])
    H.plate(hood,wh,40,11,HOOD,HOOD,rim=.012,lift=.004,thick=.006,closed=True,only='bottom',solid=True)
    ribbon(H,[hood(0,v)+Z*.001 for v in np.linspace(.03,.93,14)],lambda p:np.array([c[0],c[1]+.02,cz]),.007,.003,HOOD,wh)
    H.sign=lambda p: np.array([nc[0],nc[1],p[2]-.05]); wn=lambda p:(lambda k:{'PT_Head':.35*k,'PT_Neck':.45,'PT_Spine3':.55-.35*k})(step((p[2]-zc)/.06))
    for z0,z1,g0,g1,ph in((zc-.012,zc+.052,.062,.026,0.),(zc+.012,zc+.074,.046,.018,1.3)):   # two soft folds round the neck
        H.plate(lambda u,v,z0=z0,z1=z1,g0=g0,g1=g1,ph=ph:(lambda a:ell(a,lerp(g0,g1,v**.8)+.004*math.cos(5*a+ph),lerp(z0-.030*max(0,1-abs(wrap(a))/.9)+.004*math.sin(3*a+ph),z1,v)))(u*2*math.pi),wn,28,3,HOOD,HOOD,rim=.009,lift=.003,thick=.005,closed=True,only='bottom')
    fo=np.array([c[0],c[1],zlo-.062]); fa=np.array([0,0,ze-.014-zlo+.062]); fm=B.limb('head_01',fo,fa,0.,1.,22,40,-Y,X,1,.2); fo2=lambda a,v:max(np.linalg.norm((fm(a,min(max(v+d,0),1),0)-fo)[:2]) for d in(-.14,-.09,-.045,0,.045,.09,.14,.19)); H.sign=lambda p: np.array([c[0],c[1],p[2]])
    H.plate(lambda u,v:(lambda a,f:fo+fa*f+(X*math.sin(a)-Y*math.cos(a))*(fo2(a,f)+.007+.011*bump(a,.17)*step((f-.55)/.25)-.030*(1-step(f/.22))))(lerp(-1.35,1.35,u),lerp(0,1-.10*abs(lerp(-1,1,u)),v)),wh,18,9,MASK,MASK,rim=.006,lift=.0015,thick=.004,solid=True)
    # ---- what the body lends
    LJ=J['LeftLeg'][2]; LC=B.base['cloth_00_legs']['co']
    def cen_y(p): m=LC[(abs(LC[:,2]-p[2])<.03)&(LC[:,0]*p[0]>0)]; return(m[:,1].min()+m[:,1].max())/2
    B.lend(S['legs'],'cloth_00_legs',BLACK,lambda p:p+np.array([0,.018*np.clip((cen_y(p)-p[1])/.03,0,1),0]) if LJ-.12<p[2]<.80 else p,lambda p:p[2]>LJ-.13)
    B.lend(S['boots'],'cloth_00_boots',DARK,None,lambda p:p[2]<.150); B.lend(S['gloves'],'cloth_00_gauntlets',DARK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.030)
    B.lend(S['body'],'cloth_00_body',DARK,None,lambda p:abs(p[0])>xsh-.03)
    B.write(S,UV,f'{OUT}/gaolbreaker_{sex.lower()}_{{}}.glb')
for s in(sys.argv[4:] or['Male','Female']): run(s)
