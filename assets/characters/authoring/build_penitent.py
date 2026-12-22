"""Models the Penitent set (crypt section 2, the Gaol of Oaths, Arcanist and Cleric) after Nick's Oathbound concept:
polished steel, a kettle helm with a gold brow, and a blue tabard with a golden moon.
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_penitent.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/penitent"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
PLATE,DEEP,GOLD,BLUE,EDGE,HIDE,DARK,BLACK='metal2','metal3','metal1','cloth2','cloth1','leather1','leather2','leather3'
RING=.0125
def jewel(sh,c,n,up,w,h,depth,col,wt,seg=20,p=2.):
    """a domed stone; p=1 makes it a diamond, 2 round"""
    n=unit(n); a=unit(np.cross(up,n)); b=np.cross(n,a); sg=lambda x,e:math.copysign(abs(x)**e,x); G=[[c+(a*sg(math.cos(t),2/p)*w+b*sg(math.sin(t),2/p)*h)*math.cos(e)+n*depth*math.sin(e) for t in np.linspace(0,2*np.pi,seg,endpoint=False)] for e in(0,.35,.75,1.15,1.45)]
    sh.grid(G,col,wt,True); sh.cap(G[-1],col,wt)
def run(sex):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']); J=B.J; S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    wT=B.near('cloth_00_body'); sh=S['body']; zsh=J['LeftArm'][2]; xsh=abs(J['LeftArm'][0]); axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2; zc=max(zsh+.075,nk[:,2].min()+.03)
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18); hips=B.ring('cloth_00_body',1.0); wC,wL,wB=(B.ring('cloth_00_body',z) for z in(1.27,1.09,1.0)); wP=lambda p:wC if p[2]>1.15 else wL
    def wM(p):   # the mail skirt hangs between both legs
        if p[2]>1.08: return wT(p)
        if p[2]>1.0: k=(p[2]-1.0)/.08; a=wT(p); m={b:a.get(b,0)*k+hips.get(b,0)*(1-k) for b in{**a,**hips}}; m=dict(sorted(m.items(),key=lambda t:-t[1])[:4]); q=sum(m.values()); return{b:x/q for b,x in m.items()}
        k=.80*np.clip((1.0-p[2])/.23,0,1); q=.5+.5*math.tanh(p[0]/.09); return{'PT_Hips':1-k,'PT_LeftUpLeg':k*q,'PT_RightUpLeg':k*(1-q)}
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.99-p[2])/.20,0,1)**.8))
    # ---- mail: skirt and sleeves; the plates hide the rest
    G=np.array([[B.torso(a,z,.004-.007*bk(a)*step((1.42-z)/.05),False) for a in B.A[::2]] for z in np.linspace(.90,zsh+.02,17)])
    last=G[-1]; ct=np.array([[nc[0]+math.sin(a)*(nr[0]+.012),nc[1]-math.cos(a)*(nr[1]+.012),zc+.012] for a in B.A[::2]]); G=list(G)
    for f in(.25,.5,.75,1.): q=last*(1-f)+ct*f; q[:,2]=last[:,2]+(ct[:,2]-last[:,2])*f**1.4; G.append(q)
    sh.grid([G[0]*np.array([.96,1,1])+np.array([0,0,.012]),G[0]],BLACK,wM,True); sh.grid(G,DARK,wM,True,mail=(80,1/RING))
    # ---- cuirass: keeled breastplate and backplate, and a peaked gold-edged plate over the belly
    sh.sign=axis; keel=lambda a,z:.015*max(0,1-abs(wrap(a))/.42)*step((z-1.0)/.1)
    def top(a):
        x=abs(wrap(a)); back=x>math.pi/2; x=math.pi-x if back else x
        return zsh+(.015 if back else 0)-.115/(1+math.exp(-(x-1.02)/.10))
    chest=lambda a,z:B.torso(a,z,lerp(.012,.022,step((z-1.10)/.08))-.012*bk(a)+keel(a,z)+.008*bump(abs(wrap(a))-.45,.35)*bump(z-1.28,.07))
    for a0,a1 in((-1.50,1.50),(math.pi-1.50,math.pi+1.50)): sh.plate(lambda u,v,a0=a0,a1=a1:(lambda a:chest(a,lerp(1.10,top(a),v)))(lerp(a0,a1,u)),wC,20,7,PLATE,GOLD,rim=.011,lift=.004,only='top')
    low=lambda a:1.128+.075*max(0,1-abs(wrap(a))/1.15)**1.15+.02*bump(wrap(a-math.pi),.6)
    sh.plate(lambda u,v:(lambda a:B.torso(a,lerp(1.005,low(a),v),.032+.006*v-(.018+.006*v)*bk(a)+keel(a,1.1)*.9))(u*2*math.pi),wL,40,3,PLATE,GOLD,rim=.013,lift=.005,closed=True,only='top')
    # tabard over the breastplate, with a sun above a crescent moon
    def cl(a,z,g): k=step((z-1.185)/.06); p=lerp(B.torso(a,z,.0405+keel(a,1.1)*.9),chest(a,z),k); return p+unit(p-axis(p))*(.0075+g)
    tb=lambda u,v:(lambda z:cl(lerp(-1,1,u)*lerp(.50,.66,step((z-1.05)/.25)),z,0))(lerp(1.034,zsh-.028-.012*bump(2*u-1,.5),v))
    sh.plate(tb,wP,14,11,BLUE,EDGE,rim=.013,lift=.002,thick=.005)
    def on(x,z,g): a=math.asin(np.clip(x/.150,-1,1)); return cl(a,z,.001+g)
    zo=1.258; T=np.linspace(0,2*np.pi,24,endpoint=False); sh.grid([[on(math.sin(q)*.023*k,zo+.012+math.cos(q)*.023*k,g) for q in T] for k,g in((1.,-.003),(1.,.003),(.8,.0045),(.02,.005))],EDGE,wC,True)
    Q=np.linspace(-2.45,2.45,28); mo=lambda q,k:(lambda r0,r1:(lambda r,cz:(math.sin(q)*r,zo-math.cos(q)*r+cz))(lerp(r0,r1,k),lerp(0,.011,k)))(.052,.0385)
    sh.grid([[on(*mo(q,k),g) for q in Q] for k,g in((0,-.003),(0.02,.003),(.5,.0045),(.98,.003),(1,-.003))],EDGE,wC)
    for s in(1,-1):
        for z in(1.16,1.215):
            P=[B.torso(s*(math.pi/2+t),z,.026) for t in np.linspace(-.34,.34,7)]; ribbon(sh,P,axis,.020,.006,HIDE,wC); U=unit(P[2]-axis(P[2])); sh.buckle(P[2]+U*.009,unit(P[3]-P[1]),Z,U,.026,.028,.003,GOLD,wC)
    # gorget: a pointed collar plate and a neck ring
    ell=lambda a,g,h,z: np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+h),z]); sh.sign=lambda p: np.array([nc[0],nc[1],p[2]]); vee=lambda a:max(0,1-abs(wrap(a))/.85)
    sh.plate(lambda u,v:(lambda a:ell(a,lerp(.064,.027,v**.7),lerp(.060+.016*vee(a),.029+.006*vee(a),v**.7),lerp(zc-.030-.045*vee(a),zc+.018,v)))(u*2*math.pi),lambda p:{'PT_Spine3':1.},36,4,PLATE,GOLD,rim=.010,lift=.004,closed=True)
    sh.plate(lambda u,v:(lambda a:ell(a,.026,.028+.006*vee(a),lerp(zc+.008,zc+.052-.012*vee(a),v)))(u*2*math.pi),lambda p:{'PT_Neck':.55,'PT_Spine3':.45},28,2,PLATE,GOLD,rim=.009,closed=True,only='top')
    # ---- belt, square buckle, and a peaked plate under it
    sh.sign=axis; off=lambda a:.034-.022*bk(a); P=[B.torso(a,1.0,off(a)) for a in B.A]; ribbon(sh,P,axis,.044,.009,HIDE,wB,True)
    for i in range(6,68,6): p=P[i]; sh.stud(p+unit(p-axis(p))*.008,p-axis(p),.005,GOLD,wB,.6,7)
    c=P[0]-Y*.010
    for w,h,t,col in((.080,.066,.009,GOLD),(.050,.038,.0105,HIDE)):
        R=[[c+X*x*w/2*k+Z*y*h/2*k-Y*d for x,y in((-1,-1),(0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0))] for d,k in((-.002,1.),(t-.003,1.),(t,.90))]; sh.grid(R,col,wB,True); sh.cap(R[-1],col,wB)
    sh.tube([c-Y*.012+X*x for x in(-.026,-.008,.010)],.0035,GOLD,wB,5,False)
    sh.plate(lambda u,v:(lambda a:B.torso(a,lerp(.940-.052*max(0,1-abs(wrap(a))/.75),.988,v),.030-.031*bk(a)+.006*(1-v)*(1-bk(a))+.006*max(0,1-abs(wrap(a))/.4)))(u*2*math.pi),wB,48,3,PLATE,GOLD,rim=.011,lift=.004,closed=True,only='bottom')
    # ---- tabard below the belt: a long point in front, wide panels behind
    LG=B.base['cloth_00_legs']['co']; KZ=J['LeftLeg'][2]
    def flap(u,v):
        x=lerp(-1,1,u); z=lerp(KZ+.050+.062*abs(x),.965,v); w=lerp(.088,.074,v); e=B.torso(x*w/.17,max(z,.90),.030); y0=B.torso(0,.93,.050)[1]
        return np.array([x*w,lerp(y0,e[1],np.clip((z-.90)/.05,0,1))-.008*(1-v)-.005*bump(x,.25)+.010*x*x,z])
    sh.plate(flap,lambda p:legs(.5+.22*float(np.clip(p[0]/.078,-1,1)),.92)(p),8,8,BLUE,EDGE,rim=.014,lift=.002,thick=.005,solid=True)
    for s in(1,-1): sh.plate(lambda u,v:(lambda a,z:B.torso(s*a,max(z,.80),lerp(.018,.036,step((2.2-a)/.5))+.018*(1-v)*step((2.7-a)/.6)+.003*math.sin(a*14)*(1-v))+np.array([0,0,min(z-.80,0)]))(lerp(1.62,3.12,u),lerp(KZ+.170,.955,v)),legs(.5+.5*s,.70),12,5,BLUE,EDGE,rim=.012,lift=.002,thick=.004,solid=True)
    for s,Sd in((1,'Left'),(-1,'Right')):
        # ---- shoulders: a big keeled cop, two plates under it, a tall gold-edged neck guard, a spike and a small shield in front
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.022,0,-.018]); sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.72)**2-(min(u,0)*.58)**2,.05)); q=.126*r+g+.010*max(0,1-abs(ph)/.5); return cx+np.array([s*u*.144,math.sin(ph)*q*1.02,math.cos(ph)*q*1.06+.006])
        for u0,u1,g,sp,nv in((.66,1.18,.000,80,2),(.40,.96,.008,86,3),(-.58,.62,.020,100,6)):
            pk=.10 if u0>0 else .13; sh.plate(lambda u,v,u0=u0,u1=u1,g=g,sp=sp,pk=pk:cop(lerp(u0,u1+pk*(max(0,1-abs(2*u-1)/.8)-.5),v),math.radians(lerp(-sp,sp,u)),g+.005*v),wt,18,nv,PLATE,GOLD,rim=.014,lift=.005,solid=True)
        sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*.2,0,0]); sh.plate(lambda u,v:(lambda ph:cop(-.46-.12*v,ph,.022)+np.array([-s*.010*v,0,.085*v*max(math.cos(ph),0)**.7]))(math.radians(lerp(-84,78,u))),wt,16,3,PLATE,GOLD,rim=.015,lift=.005,solid=True)
        # upper arm: a mail sleeve and one plain plate
        f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; La=f_-A_; ua=B.limb('cloth_00_body',A_,La,.05,1.12,13,28,Z,-Y); wa_={f'PT_{Sd}Arm':1.}; sh.sign=lambda p,A_=A_,La=La: A_+La*((p-A_)@La/(La@La))
        sh.grid([[ua(t,q,.006) for t in np.linspace(0,2*np.pi,24,endpoint=False)] for q in np.linspace(.05,.98,9)],DARK,wT,True,mail=(34,1/RING))
        sh.plate(lambda u,v:ua(u*2*math.pi,lerp(.44,.82,v),.012+.003*v),wa_,24,2,PLATE,DEEP,rim=.008,closed=True,only='top')
        # ---- bracer: peaked gold ends, a gold ridge, an outer spike and an elbow cop
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,-.02,.95,13,32,Z,-Y); b.sign=lambda p,f_=f_,L=L: f_+L*((p-f_)@L/(L@L)); pk=lambda t:max(0,1-abs(wrap(t))/.9)
        b.plate(lambda u,v:(lambda t:fn(t,lerp(.24-.10*pk(t),.86+.03*pk(t),v),.013+.020*(1-v)**1.6+.007*max(0,1-abs(wrap(t))/.35)))(u*2*math.pi),wb,36,6,PLATE,GOLD,rim=.013,lift=.005,closed=True)
        ribbon(b,[fn(0,q,.0215+.018*(1-(q-.14)/.75)**1.6) for q in np.linspace(.20,.84,8)],b.sign,.008,.004,GOLD,wb)
        we={f'PT_{Sd}Arm':.5,f'PT_{Sd}ForeArm':.5}; eb=f_+Y*.004; b.sign=lambda p,eb=eb: eb-Y*.05
        r_=np.linalg.norm(fn(-math.pi/2,0,0)-f_)
        b.plate(lambda u,v:(lambda t,k:eb+X*math.cos(t)*.060*k+Z*math.sin(t)*.056*k+Y*(r_-.022+.040*(1-(1-v)**2.2)))(u*2*math.pi,1-.98*v),we,20,4,PLATE,DEEP,rim=.009,closed=True,only='bottom'); p=eb+Y*(r_+.018); b.stud(p,Y,.009,GOLD,we)
        # ---- gauntlet: gold-edged cuff and a pointed plate over the hand
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:(lambda t:h+X*s*lerp(-.075-.012*pk(t),.012,v)+(gn(t,-.02,0)-(h-X*s*.02))+unit(gn(t,-.02,0)-(h-X*s*.02))*(.013+.018*(1-v)**1.6))(u*2*math.pi),wc,26,3,PLATE,GOLD,rim=.009,closed=True)
        for x0,x1,o_,pt in((.046,.090,.0070,.0),(.000,.062,.0100,.016)): g_.plate(lambda u,v,x0=x0,x1=x1,o_=o_,pt=pt:gn(math.radians(lerp(-74,74,u)),lerp(x0,x1-pt*abs(2*u-1),v),o_+.003*v+.003*max(0,1-abs(2*u-1)/.4)),wh_,10,2,PLATE,GOLD if pt else DEEP,rim=.007,lift=.0025,thick=.004)
        # ---- legs: keeled thigh plate, and a peaked knee with a broad gold border
        l=S['legs']; K=J[Sd+'Leg']; ft=J[Sd+'Foot']; LG=B.base['cloth_00_legs']['co']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}; rg=lambda t:.009*max(0,1-abs(t)/.4)
        l.plate(lambda u,v:(lambda t:lf(t,F(lerp(kz+.030,.805+.03*math.sin(t),v)),.012+rg(t)))(math.radians(lerp(-88,112,u))),wu,16,5,PLATE,DEEP,rim=.009)
        def pan(u,v):   # the tabard's side panel rides on the thigh
            t=math.radians(lerp(2,112,u)); z=lerp(kz+.150,.955,v); q=lf(t,F(min(z,.84)),.030+.012*(1-v)+.002*math.sin(u*15)*(1-v)); w=lf(t,F(.84),.031); a=math.atan2(w[0],-(w[1]-B.C(.84))); return q if z<.80 else lerp(q+np.array([0,0,z-q[2]]),B.torso(a,max(z,.80),.029),step((z-.80)/.10))
        sh.sign=axis; sh.plate(pan,lambda p:(lambda m:{'PT_Hips':1-m,f'PT_{Sd}UpLeg':m})(.94*step((.945-p[2])/.13)),12,6,BLUE,EDGE,rim=.012,lift=.002,thick=.004,solid=True)
        for z0,z1,w_ in((kz+.045,kz+.100,{f'PT_{Sd}UpLeg':.8,f'PT_{Sd}Leg':.2}),(kz-.105,kz-.050,{f'PT_{Sd}UpLeg':.2,f'PT_{Sd}Leg':.8})): l.plate(lambda u,v,z0=z0,z1=z1:(lambda t:lf(t,F(lerp(z0,z1,v)),.021+rg(t)))(math.radians(lerp(-72,72,u))),w_,12,1,PLATE,DEEP,rim=.008,lift=.003)
        def knee(u,v):
            x=2*u-1; t=x*1.20; h_=.088-.034*abs(x); y=2*v-1; return lf(t,F(kz+y*h_),.026+.024*(1-y*y)*(1-.5*x*x)+1.1*rg(t))
        l.plate(knee,wk,14,8,PLATE,GOLD,rim=.014,lift=.0045,thick=.006,solid=True)
        def fan(u,v): t=math.radians(lerp(-80,80,u)); r=lerp(.012,.046*(1+.12*math.cos(t*4)),v); q=lf(math.pi*.5*1.0,F(kz),.030); return q+np.array([s*.012*(1-v),math.cos(t)*r*.9,math.sin(t)*r])
        l.sign=lambda p: p-X*s; l.plate(fan,wk,8,2,PLATE,GOLD,rim=.009,solid=True)
        # ---- greave with a peaked gold foot edge, and a plated shoe
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots')
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2]); ph_=lambda t:max(0,1-abs(wrap(t))/.9)
        bo.plate(lambda u,v:shin(lerp(math.pi-1.45,math.pi+1.45,u),lerp(.130,kz-.090,v),.010),wd,12,6,PLATE,DEEP,rim=.009)
        bo.plate(lambda u,v:(lambda t:shin(t,lerp(.128+.034*ph_(t),kz-.070+.018*math.cos(t),v),.015+1.1*rg(t)+.006*(1-v)**4))(lerp(-1.72,1.72,u)),wd,18,7,PLATE,GOLD,rim=.013,lift=.005,edges='v',only='bottom')
        for z in(.215,.33):
            P=[shin(t,z,.017) for t in np.linspace(1.62,2*math.pi-1.62,14)]; ribbon(bo,P,bo.sign,.020,.006,HIDE,wd); U=unit(P[3]-bo.sign(P[3])); bo.buckle(P[3]+U*.009,unit(P[4]-P[2]),Z,U,.026,.026,.003,GOLD,wd)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); n=5; bo.sign=lambda p: np.array([ot[0],p[1],.02])
        for k in range(n)[::-1]:
            y0,y1=.90*Lf*k/n-.004,.90*Lf*(k+1)/n+.010; bo.plate(lambda u,v,y0=y0,y1=y1:(lambda t,q:np.array([q[0],q[1],max(q[2],.012)]))(0,fl(math.radians(lerp(-84,84,u)),min(max(lerp(y0,y1-.008*abs(2*u-1),v),0),Lf),.012+.004*v+.006*max(0,1-abs(2*u-1)/.3))),wo,12,1,PLATE,GOLD if k==n-1 else DEEP,rim=.008,lift=.003,thick=.004,only='top',edges='v')
    # ---- helm: a dome, cheek plates that leave a T-shaped slit, a gold brow and comb, and a plume
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.023,.024,0]); zt=head[:,2].max()+.026; ze=J['Head'][2]+.098; zb=ze+.036; hz=zt-zb; zlo=J['Head'][2]-.020
    C1=np.array([c[0],c[1],zb]); H.sign=lambda p: np.array([c[0],c[1],min(p[2],zb)])
    def skin(a,z,g):
        t=min(max((z-zb)/hz,0),1); r=(1-t**2.05)**(1/2.05); dn=max(zb-z,0)/(zb-zlo); x,y=math.sin(a),-math.cos(a); back=step((abs(wrap(a))-1.5)/1.1)
        k=1-.055*dn; fl_=.034*back*max(dn-.45,0)**1.6/.38; nose=.018*max(0,1-abs(wrap(a))/.55)*(1-t)**.5
        return np.array([c[0]+x*((hr[0])*k*r+g*max(r,.15)+fl_),c[1]+y*(hr[1]*k*r+g*max(r,.15)+fl_)-nose,z+g*t])
    # kettle helm: a dome with a comb, a wide drooping brim, a gold brow, and plates over cheeks and neck
    zr=ze+.080; H.sign=lambda p:C1
    H.grid([[skin(a,zr-.004+(zt-zr+.004)*math.sin(q),.006) for a in B.A[::2]] for q in np.linspace(0,1.555,12)],PLATE,wh,True)
    r2=lambda a,g:np.array([math.sin(a)*(hr[0]+.006+g),-math.cos(a)*(hr[1]+.006+g),0])
    H.sign=lambda p:np.array([c[0],c[1],zr-.6]); H.plate(lambda u,v:(lambda a:np.array([c[0],c[1],zr+.006])+r2(a,-.004+.066*v)-Z*(.030*v**1.4*(1-.75*max(math.cos(a),0))+.006*v*abs(math.sin(a)))-Y*.012*v*max(math.cos(a),0))(u*2*math.pi),wh,44,4,PLATE,PLATE,rim=.008,lift=.004,thick=.006,closed=True,only='top',solid=True)
    H.sign=lambda p:np.array([c[0],c[1],p[2]]); H.plate(lambda u,v:(lambda a:skin(a,lerp(zr+.004,zr+.024+.042*max(0,1-abs(wrap(a))/.42)**1.2,v),.0085))(u*2*math.pi),wh,48,2,GOLD,GOLD,rim=.006,lift=.002,thick=.006,closed=True)
    H.sign=lambda p:C1; arc=[skin(0,lerp(zr+.030,zt,math.sin(q)),.007) for q in np.linspace(.35,1.50,8)]+[skin(math.pi,lerp(zr+.02,zt,math.sin(q)),.007) for q in np.linspace(1.50,.05,10)]
    ribbon(H,arc,lambda p:C1,.022,.013,PLATE,wh); hook(H,skin(0,zt-.012,.012),Z-Y*.6,-Y,.012,.040,PLATE,wh,8)
    bot=lambda a:zlo-.006*bump(a-.8,.3)-.012*step((a-1.6)/1.2); H.sign=lambda p:np.array([c[0],c[1],p[2]])
    for s in(1,-1):
        H.plate(lambda u,v:(lambda a:skin(s*a,lerp(bot(a),zr+.004,v),-.001))(lerp(.80,math.pi,u)),wh,20,7,PLATE,DEEP,rim=.010,lift=.004,thick=.007,solid=True)
        p=skin(s*1.25,ze+.012,.003); H.stud(p,p-H.sign(p),.009,GOLD,wh,.6,10)
    # mail under the helm
    H.grid([[ell(a,g,g,z) for a in B.A[::3]] for z,g in((zc+.010,.017),(zc+.04,.017),(zlo+.012,.013),(zlo+.03,.004))],DARK,lambda p:{'PT_Neck':.7,'PT_Head':.3} if p[2]<zlo else wh,True,mail=(34,1/RING))
    # ---- what the body lends
    LJ=J['LeftLeg'][2]; LC=B.base['cloth_00_legs']['co']
    def cen_y(p): m=LC[(abs(LC[:,2]-p[2])<.03)&(LC[:,0]*p[0]>0)]; return(m[:,1].min()+m[:,1].max())/2
    bare=lambda p: p[2]>=LJ-.11 and not(LJ+.015<p[2]<.76 and p[1]<cen_y(p)-.018)
    B.lend(S['legs'],'cloth_00_legs',BLACK,lambda p:p+np.array([0,.020*np.clip((cen_y(p)-p[1])/.03,0,1),0]) if LJ-.13<p[2]<.80 else p,bare); B.lend(S['boots'],'cloth_00_boots',DEEP,None,lambda p:p[2]<.160); B.lend(S['gloves'],'cloth_00_gauntlets',BLACK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.012)
    B.lend(S['body'],'cloth_00_body',BLACK,None,lambda p:abs(p[0])>lerp(xsh,abs(J['LeftForeArm'][0]),.70))
    B.write(S,UV,f'{OUT}/penitent_{sex.lower()}_{{}}.glb',alone=('helmet',))
for s in(sys.argv[4:] or['Male','Female']): run(s)
