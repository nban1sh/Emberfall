"""Models the Chitinhide set (crypt section 3, the Broken Deep, Ranger and Stalker) after Nick's Barrow Warden concept:
old bronze plate gone green in patches, a flat-topped great helm, mail, and a ragged cloth.
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_chitinhide.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/chitinhide"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
PLATE,DEEP,GOLD,RAG,RAGE,HIDE,DARK,BLACK='metal2','metal3','metal1','cloth2','cloth1','leather1','leather2','leather3'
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
    for s in(1,-1): ribbon(sh,[chest(s*t,1.300-.150*step(t/1.3))+unit(chest(s*t,1.2)-axis([0,0,1.2]))*.001 for t in np.linspace(0,1.36,14)],axis,.006,.003,GOLD,wC)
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
    # ---- a mail skirt, two bronze plates on each hip, and a ragged cloth in front
    LG=B.base['cloth_00_legs']['co']; KZ=J['LeftLeg'][2]
    for s in(1,-1):
        for z0,z1,g in((.770,.880,.010),(.862,.978,.013)):
            sh.plate(lambda u,v,z0=z0,z1=z1,g=g:(lambda p,z:p+np.array([0,0,min(z-.80,0)]))(B.torso(s*lerp(1.90,3.06,u),max(lerp(z0,z1,v),.80),g+.006*(1-v)),lerp(z0,z1,v)),wM,7,2,PLATE,GOLD,rim=.010,lift=.003,thick=.005,solid=True)
    rg_=lambda u:.030*abs(math.sin(u*9.3+.6))*abs(math.cos(u*21+.3))+.018*math.sin(u*5)
    def flap(u,v):
        x=lerp(-1,1,u); z=lerp(KZ+.095+rg_(u),.955,v); w=lerp(.082,.066,v); e=B.torso(x*w/.17,max(z,.90),.022); y0=B.torso(0,.93,.040)[1]; return np.array([x*w,lerp(y0,e[1],np.clip((z-.90)/.05,0,1))+.007*math.sin(x*7)*(1-v)+.010*x*x,z])
    sh.plate(flap,lambda p:legs(.5+.22*float(np.clip(p[0]/.078,-1,1)),.92)(p),18,7,RAG,RAGE,rim=.005,lift=.001,thick=.004,solid=True)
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
        # mail and a hip plate that ride on the thigh, so a wide stance can't swallow them
        ride=lambda g0,g1,z0,z1,t0,t1,dip:(lambda u,v:(lambda t,z:(lambda q,w:q if z<.80 else lerp(q+np.array([0,0,z-q[2]]),B.torso(math.atan2(w[0],-(w[1]-B.C(.84))),max(z,.80),g1),step((z-.80)/.10)))(lf(t,F(min(z,.84)),lerp(g0,g1,v)),lf(t,F(.84),g1)))(lerp(t0,t1,u),lerp(z0-dip*max(0,1-abs(u-.45)/.55),z1,v)))
        wr=lambda p:(lambda m:{'PT_Hips':1-m,f'PT_{Sd}UpLeg':m})(.94*step((.945-p[2])/.13)); sh.sign=axis
        ml=ride(.024,.008,kz+.120,.86,math.radians(-40),math.radians(150),0.); sh.grid([[ml(u,v) for u in np.linspace(0,1,19)] for v in np.linspace(0,1,7)],DEEP,wr,mail=(38,1/RING))
        tp=ride(.044,.034,kz+.190,.955,math.radians(4),math.radians(118),.020); sh.plate(tp,wr,12,5,PLATE,GOLD,rim=.012,lift=.004,thick=.005,solid=True)
        for u in(.14,.86): p=tp(u,.62); sh.stud(p,p-axis(p),.008,GOLD,wr(p))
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
    hr=(up.max(0)-up.min(0))/2+np.array([.028,.024,0]); zt=head[:,2].max()+.014; zb0=J['Head'][2]-.010; zlo=zb0
    H.sign=lambda p: np.array([c[0],c[1],p[2]]); M=B.A[::2]
    def pot(a,z,g):   # a barrel, narrower at the top, with a ridge down the face
        k=lerp(1.0,.90,np.clip((z-ze)/(zt-ze),0,1)); f=bump(wrap(a),.42)*np.clip((zt-.01-z)/.05,0,1); x,y=math.sin(a),-math.cos(a); e=(abs(x)**2.3+abs(y)**2.3)**(-1/2.3); return np.array([c[0]+x*e*(hr[0]*k+g),c[1]+y*e*(hr[1]*k+g)-.026*f,z])
    low_=lambda a: zb0-.034*bump(wrap(a),.40)-.004*bump(abs(wrap(a))-math.pi/2,.5)
    H.grid([[pot(a,low_(a)+.006,-.006) for a in M],[pot(a,low_(a),0) for a in M]]+[[pot(a,lerp(low_(a)+.004,zt-.006,v),0) for a in M] for v in np.linspace(.03,1,11)],PLATE,wh,True)
    top=[[pot(a,zt+h,g)*np.array([1,1,1]) if q==1 else np.array([c[0],c[1],0])*(1-q)+pot(a,zt+h,g)*np.array([q,q,1]) for a in M] for h,g,q in((-.006,0,1),(.000,-.003,1),(.006,0,.80),(.010,0,.40))]; H.grid(top,PLATE,wh,True); H.cap(top[-1],PLATE,wh)
    band=lambda z,w,o,col:H.sweep([pot(a,z(a),0) for a in B.A],[Z]*72,[unit(pot(a,z(a),.02)-pot(a,z(a),0)) for a in B.A],strap(w,o),col,wh,True)
    band(lambda a:zt-.013,.024,.0055,GOLD); band(lambda a:ze+.034,.020,.0060,GOLD); band(lambda a:low_(a)+.012,.022,.0055,GOLD)
    for a in B.A[1::5]:
        for z,o in((zt-.013,.005),(low_(a)+.012,.005)): p=pot(a,z,o); H.stud(p,p-H.sign(p),.0045,PLATE,wh,.7,7)
    for s in(1,-1):   # eye slits with their frames
        E=lambda u,v,g:pot(s*lerp(.13,1.02,u),lerp(ze-.013,ze+.013,v),g); H.grid([[E(u,v,.0022) for u in np.linspace(0,1,9)] for v in(0,1)],BLACK,wh)
        H.tube([E(u,v,.004) for u,v in [(x,0) for x in np.linspace(0,1,9)]+[(1,.5)]+[(x,1) for x in np.linspace(1,0,9)]+[(0,.5)]],.0050,GOLD,wh,5)
        for i,j in((0,0),(1,0),(2,0),(0,1),(1,1),(2,1),(0,2),(1,2)): p=pot(s*(.36+.17*i+.08*(j%2)),ze-.050-.024*j,.0008); H.stud(p,p-H.sign(p),.0062,BLACK,wh,.12,8)
    zz=np.linspace(low_(0)-.004,ze+.075,14); H.sweep([pot(0,z,0) for z in zz],[X]*14,[-Y]*14,[(-.015,-.006),(-.013,.005),(0,.013),(.013,.005),(.015,-.006)],GOLD,wh)
    # mail under the helm
    H.grid([[ell(a,g,g,z) for a in B.A[::3]] for z,g in((zc+.010,.017),(zc+.04,.017),(zlo+.012,.013),(zlo+.03,.004))],DARK,lambda p:{'PT_Neck':.7,'PT_Head':.3} if p[2]<zlo else wh,True,mail=(34,1/RING))
    # ---- what the body lends
    LJ=J['LeftLeg'][2]; LC=B.base['cloth_00_legs']['co']
    def cen_y(p): m=LC[(abs(LC[:,2]-p[2])<.03)&(LC[:,0]*p[0]>0)]; return(m[:,1].min()+m[:,1].max())/2
    bare=lambda p: p[2]>=LJ-.11 and not(LJ+.015<p[2]<.76 and p[1]<cen_y(p)-.018)
    B.lend(S['legs'],'cloth_00_legs',BLACK,lambda p:p+np.array([0,.020*np.clip((cen_y(p)-p[1])/.03,0,1),0]) if LJ-.13<p[2]<.80 else p,bare); B.lend(S['boots'],'cloth_00_boots',PLATE,None,lambda p:p[2]<.160); B.lend(S['gloves'],'cloth_00_gauntlets',BLACK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.012)
    B.lend(S['body'],'cloth_00_body',BLACK,None,lambda p:abs(p[0])>lerp(xsh,abs(J['LeftForeArm'][0]),.70))
    B.write(S,UV,f'{OUT}/chitinhide_{sex.lower()}_{{}}.glb',alone=('helmet',),patina=('metal1','metal2'))
for s in(sys.argv[4:] or['Male','Female']): run(s)
