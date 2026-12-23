"""Models the Throneguard set (crypt section 4, the Buried Court, Warrior): the black plate of the queen's own guard, with a
mantle of ermine, the kings' crown on the chest and a crown of silver blades on the helm. It is built on the frame of the Emberforged set.
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_throneguard.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/throneguard"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
STEEL,IRON,TRIM,WINE,FUR,HIDE,DARK,BLACK='metal2','metal3','metal1','cloth2','cloth1','leather1','leather2','leather3'
PELT=(FUR,FUR,FUR,FUR,BLACK)
RING=.0125
def run(sex):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']); J=B.J; rs=np.random.RandomState(11); S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    wT=B.near('cloth_00_body'); sh=S['body']; zsh=J['LeftArm'][2]; xsh=abs(J['LeftArm'][0]); axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2; zc=max(zsh+.075,nk[:,2].min()+.03)
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18); hips=B.ring('cloth_00_body',1.0); wC,wL,wB=(B.ring('cloth_00_body',z) for z in(1.27,1.09,1.0)); wP=lambda p:wC if p[2]>1.15 else wL
    def wM(p):   # the mail skirt hangs between both legs
        if p[2]>1.08: return wT(p)
        if p[2]>1.0: k=(p[2]-1.0)/.08; a=wT(p); m={b:a.get(b,0)*k+hips.get(b,0)*(1-k) for b in{**a,**hips}}; m=dict(sorted(m.items(),key=lambda t:-t[1])[:4]); q=sum(m.values()); return{b:x/q for b,x in m.items()}
        k=.80*np.clip((1.0-p[2])/.23,0,1); q=.5+.5*math.tanh(p[0]/.09); return{'PT_Hips':1-k,'PT_LeftUpLeg':k*q,'PT_RightUpLeg':k*(1-q)}
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.99-p[2])/.20,0,1)**.8))
    # ---- mail: skirt and sleeves; the plates hide the rest
    G=np.array([[B.torso(a,z,.005+.010*max(0,(.93-z)/.17),False) for a in B.A[::2]] for z in np.linspace(.785,zsh+.02,17)])
    last=G[-1]; ct=np.array([[nc[0]+math.sin(a)*(nr[0]+.012),nc[1]-math.cos(a)*(nr[1]+.012),zc+.012] for a in B.A[::2]]); G=list(G)
    for f in(.25,.5,.75,1.): q=last*(1-f)+ct*f; q[:,2]=last[:,2]+(ct[:,2]-last[:,2])*f**1.4; G.append(q)
    sh.grid([G[0]*np.array([.96,1,1])+np.array([0,0,.012]),G[0]],BLACK,wM,True); sh.grid(G,STEEL,wM,True,mail=(80,1/RING))
    # ---- cuirass: keeled breastplate and backplate, and a peaked bright-edged plate over the belly
    sh.sign=axis; keel=lambda a,z:.015*max(0,1-abs(wrap(a))/.42)*step((z-1.0)/.1)
    def top(a):
        x=abs(wrap(a)); back=x>math.pi/2; x=math.pi-x if back else x
        return zsh+(.015 if back else 0)-.115/(1+math.exp(-(x-1.02)/.10))
    chest=lambda a,z:B.torso(a,z,lerp(.012,.022,step((z-1.10)/.08))-.011*bk(a)+keel(a,z)+.008*bump(abs(wrap(a))-.45,.35)*bump(z-1.28,.07))
    for a0,a1 in((-1.50,1.50),(math.pi-1.50,math.pi+1.50)): sh.plate(lambda u,v,a0=a0,a1=a1:(lambda a:chest(a,lerp(1.10,top(a),v)))(lerp(a0,a1,u)),wC,22,8,STEEL,TRIM,rim=.011,lift=.004,only='top')
    low=lambda a:1.128+.075*max(0,1-abs(wrap(a))/1.15)**1.15+.02*bump(wrap(a-math.pi),.6)
    sh.plate(lambda u,v:(lambda a:B.torso(a,lerp(1.005,low(a),v),.032+.006*v-(.018+.006*v)*bk(a)+keel(a,1.1)*.9))(u*2*math.pi),wL,48,4,STEEL,TRIM,rim=.013,lift=.005,closed=True,only='top')
    for s in(1,-1):
        for z in(1.16,1.215):
            P=[B.torso(s*(math.pi/2+t),z,.026) for t in np.linspace(-.34,.34,7)]; ribbon(sh,P,axis,.020,.006,HIDE,wC); U=unit(P[2]-axis(P[2])); sh.buckle(P[2]+U*.009,unit(P[3]-P[1]),Z,U,.026,.028,.003,TRIM,wC)
        for a in(.35,.80): p=B.torso(s*a,1.045,.034); sh.stud(p,p-axis(p),.006,TRIM,wL)
    p=chest(0,1.265)-Y*.004; n=unit(np.array([0,-1,.12])); slab(sh,p,n,Z,.058,.058,.007,IRON,wC,2.,28); sh.tube([p+n*.007+(X*math.cos(q)+np.cross(n,X)*math.sin(q))*.057 for q in np.linspace(0,2*np.pi,30,endpoint=False)],.0055,TRIM,wC,7); crown(sh,p+n*.0085,n,Z,.049,.0034,TRIM,wC)
    # gorget: a pointed collar plate and a neck ring, under a deep fur collar
    ell=lambda a,g,h,z: np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+h),z]); sh.sign=lambda p: np.array([nc[0],nc[1],p[2]]); vee=lambda a:max(0,1-abs(wrap(a))/.85)
    sh.plate(lambda u,v:(lambda a:ell(a,lerp(.064,.027,v**.7),lerp(.060+.016*vee(a),.029+.006*vee(a),v**.7),lerp(zc-.030-.045*vee(a),zc+.018,v)))(u*2*math.pi),lambda p:{'PT_Spine3':1.},36,4,STEEL,TRIM,rim=.010,lift=.004,closed=True)
    sh.plate(lambda u,v:(lambda a:ell(a,.026,.028+.006*vee(a),lerp(zc+.008,zc+.052-.012*vee(a),v)))(u*2*math.pi),lambda p:{'PT_Neck':.55,'PT_Spine3':.45},28,2,STEEL,TRIM,rim=.009,closed=True,only='top')
    pelt(sh,lambda u,v:(lambda a:ell(a,lerp(.036,.088-.034*bk(a),v),lerp(.038,.086-.046*bk(a),v),lerp(zc+.012,zc-.052-.020*vee(a),v)))(u*2*math.pi),26,3,.050,.0125,PELT,lambda p:{'PT_Spine3':1.},lambda p:np.array([nc[0],nc[1],zc-.09]),rs,.45,True,lambda u:bk(u*2*math.pi))
    # ---- belt, square buckle, and a peaked plate under it
    sh.sign=axis; off=lambda a:.034-.022*bk(a); P=[B.torso(a,1.0,off(a)) for a in B.A]; ribbon(sh,P,axis,.044,.009,HIDE,wB,True)
    for i in range(6,68,6): p=P[i]; sh.stud(p+unit(p-axis(p))*.008,p-axis(p),.005,TRIM,wB,.6,7)
    c=P[0]-Y*.010; slab(sh,c,-Y,Z,.043,.043,.009,TRIM,wB,2.,6); slab(sh,c-Y*.007,-Y,Z,.033,.033,.005,IRON,wB,2.,6); crown(sh,c-Y*.0135,-Y,Z,.026,.0026,TRIM,wB)
    sh.plate(lambda u,v:(lambda a:B.torso(a,lerp(.945-.040*max(0,1-abs(wrap(a))/.55),.988,v),.030-.031*bk(a)+.006*(1-v)*(1-bk(a))+.006*max(0,1-abs(wrap(a))/.4)))(u*2*math.pi),wB,48,2,STEEL,IRON,rim=.008,closed=True,only='bottom')
    # ---- tabard with a red border, hung in front
    def wG(p): return legs(.5+.22*float(np.clip(p[0]/.078,-1,1)),.92)(p)
    def flap(u,v):
        x=lerp(-1,1,u); z=lerp(.610+.062*abs(x),.970,v); w=lerp(.080,.068,v); e=B.torso(x*w/.17,max(z,.90),.028); y0=B.torso(0,.93,.048)[1]
        return np.array([x*w,lerp(y0,e[1],np.clip((z-.90)/.05,0,1))-.008*(1-v)-.006*bump(x,.25)+.010*x*x,z])
    sh.sign=lambda p: np.array([p[0],B.C(.95),p[2]]); sh.plate(flap,wG,8,9,WINE,TRIM,rim=.014,lift=.002,thick=.005,solid=True); sh.sign=axis
    for i in range(9): p=flap((i+.5)/9,.02); lock(sh,p+Z*.006,-Z+X*rs.uniform(-.2,.2)-Y*.25,.050,.0115,PELT[i%5],wG)
    p=flap(.5,.42); crown(sh,p-Y*.004,-Y,Z,.040,.0028,TRIM,wG)
    # ---- tassets: two lapped plates on each hip, two flatter ones behind
    for s in(1,-1):
        q=.5+.5*s
        for z0,z1,g0,g1,fr in((.858,.982,.046,.032,.44),):
            def tas(u,v,z0=z0,z1=z1,g0=g0,g1=g1,fr=fr):
                a=lerp(fr+.16*(1-v)*0+.10*v,2.02,u); z=lerp(z0-.020*max(0,1-abs(u-.45)/.55),z1,v); p=B.torso(s*a,max(z,.80),lerp(g0,g1,v)+.007*bump(u-.45,.22)-.010*step((u-.7)/.3)); return p+np.array([0,0,min(z-.80,0)])
            sh.plate(tas,legs(q,.62),11,4,STEEL,TRIM,rim=.013,lift=.004,thick=.005,solid=True)
        p=np.array(tas(.10,.84)); sh.stud(p,p-axis(p),.006,TRIM,legs(q,.62)(p))
        for z0,z1,g in((.752,.872,.009),(.856,.978,.005)):
            sh.plate(lambda u,v,z0=z0,z1=z1,g=g:(lambda p,z:p+np.array([0,0,min(z-.80,0)]))(B.torso(s*lerp(2.08,3.06,u),max(lerp(z0,z1,v),.80),g+.005*(1-v)),lerp(z0,z1,v)),wM,7,3,STEEL,TRIM,rim=.010,lift=.003,thick=.005,solid=True)
    for s,Sd in((1,'Left'),(-1,'Right')):
        # ---- shoulders: a big keeled cop, two plates under it, and a fur mantle with three silver blades
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.022,0,-.018]); sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.72)**2-(min(u,0)*.58)**2,.05)); q=.126*r+g+.010*max(0,1-abs(ph)/.5); return cx+np.array([s*u*.144,math.sin(ph)*q*1.02,math.cos(ph)*q*1.06+.006])
        for u0,u1,g,sp,nv in((.66,1.18,.000,80,2),(.40,.96,.008,86,3),(-.58,.62,.020,100,6)):
            pk=.10 if u0>0 else .13; sh.plate(lambda u,v,u0=u0,u1=u1,g=g,sp=sp,pk=pk:cop(lerp(u0,u1+pk*(max(0,1-abs(2*u-1)/.8)-.5),v),math.radians(lerp(-sp,sp,u)),g+.005*v),wt,18,nv,STEEL,TRIM,rim=.014,lift=.005,solid=True)
        pelt(sh,lambda u,v:cop(lerp(-.66,.10,v),math.radians(lerp(-88,88,u)),.026),11,3,.058,.0135,PELT,wt,lambda p,cx=cx:cx,rs,.30,back=lambda u:step((u-.62)/.3))
        for ph,L,r in((-34,.085,.0135),(0,.120,.0165),(34,.080,.0130)): p=cop(.40,math.radians(ph),.020); crystal(sh,p,unit(p-cx)+np.array([s*.55,0,.45]),r,L,wt,TRIM)
        for ph in(-62,-22,22,62): p=cop(.80,math.radians(ph),.012); sh.stud(p,p-cx,.006,TRIM,wt)
        # upper arm: a mail sleeve and one plain plate
        f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; La=f_-A_; ua=B.limb('cloth_00_body',A_,La,.05,1.12,13,28,Z,-Y); wa_={f'PT_{Sd}Arm':1.}; sh.sign=lambda p,A_=A_,La=La: A_+La*((p-A_)@La/(La@La))
        sh.grid([[ua(t,q,.006) for t in np.linspace(0,2*np.pi,24,endpoint=False)] for q in np.linspace(.05,.98,9)],STEEL,wT,True,mail=(34,1/RING))
        sh.plate(lambda u,v:ua(u*2*math.pi,lerp(.44,.82,v),.012+.003*v),wa_,24,2,STEEL,IRON,rim=.008,closed=True,only='top')
        # ---- bracer: peaked bright ends, a bright ridge, a crown, fur at the elbow and an elbow cop
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,-.02,.95,13,32,Z,-Y); b.sign=lambda p,f_=f_,L=L: f_+L*((p-f_)@L/(L@L)); pk=lambda t:max(0,1-abs(wrap(t))/.9)
        b.plate(lambda u,v:(lambda t:fn(t,lerp(.24-.10*pk(t),.86+.03*pk(t),v),.013+.020*(1-v)**1.6+.007*max(0,1-abs(wrap(t))/.35)))(u*2*math.pi),wb,36,6,STEEL,TRIM,rim=.013,lift=.005,closed=True)
        ribbon(b,[fn(0,q,.0215+.018*(1-(q-.14)/.75)**1.6) for q in np.linspace(.20,.84,8)],b.sign,.008,.004,TRIM,wb)
        p=fn(0,.36,.040); crown(b,p,p-b.sign(p),unit(L),.026,.0026,TRIM,wb)
        pelt(b,lambda u,v:fn(u*2*math.pi,lerp(.27,.10,v),.020+.016*v),13,1,.040,.0115,PELT,wb,b.sign,rs,.35,True)
        for q in(.42,.68):
            P=[fn(t,q,.018+.006*(1-q)) for t in np.linspace(math.radians(70),math.radians(290),14)]; ribbon(b,P,b.sign,.018,.005,HIDE,wb); u=unit(P[4]-b.sign(P[4])); b.buckle(P[4]+u*.007,unit(P[5]-P[3]),unit(L),u,.022,.024,.0028,TRIM,wb)
        we={f'PT_{Sd}Arm':.5,f'PT_{Sd}ForeArm':.5}; eb=f_+Y*.004; b.sign=lambda p,eb=eb: eb-Y*.05
        r_=np.linalg.norm(fn(-math.pi/2,0,0)-f_)
        b.plate(lambda u,v:(lambda t,k:eb+X*math.cos(t)*.060*k+Z*math.sin(t)*.056*k+Y*(r_-.022+.040*(1-(1-v)**2.2)))(u*2*math.pi,1-.98*v),we,20,4,STEEL,IRON,rim=.009,closed=True,only='bottom'); p=eb+Y*(r_+.018); b.stud(p,Y,.009,TRIM,we)
        # ---- gauntlet: bright-edged cuff and a pointed plate over the hand
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:(lambda t:h+X*s*lerp(-.075-.012*pk(t),.012,v)+(gn(t,-.02,0)-(h-X*s*.02))+unit(gn(t,-.02,0)-(h-X*s*.02))*(.013+.018*(1-v)**1.6))(u*2*math.pi),wc,26,3,STEEL,TRIM,rim=.009,closed=True)
        for x0,x1,o_,pt in((.046,.090,.0070,.0),(.000,.062,.0100,.016)): g_.plate(lambda u,v,x0=x0,x1=x1,o_=o_,pt=pt:gn(math.radians(lerp(-74,74,u)),lerp(x0,x1-pt*abs(2*u-1),v),o_+.003*v+.003*max(0,1-abs(2*u-1)/.4)),wh_,10,2,STEEL,TRIM if pt else IRON,rim=.007,lift=.0025,thick=.004)
        # ---- legs: keeled thigh plate, and a peaked knee with a broad bright border
        l=S['legs']; K=J[Sd+'Leg']; ft=J[Sd+'Foot']; LG=B.base['cloth_00_legs']['co']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}; rg=lambda t:.009*max(0,1-abs(t)/.4)
        l.plate(lambda u,v:(lambda t:lf(t,F(lerp(kz+.030,.805+.03*math.sin(t),v)),.012+rg(t)))(math.radians(lerp(-88,112,u))),wu,16,5,STEEL,IRON,rim=.009)
        # the lower hip plate rides on the thigh, so a wide stance can't swallow it
        t0,t1=math.radians(-30),math.radians(128); l.plate(lambda u,v:(lambda t:lf(t,F(lerp(.690-.022*max(0,1-abs(u-.45)/.55),.865,v)),.030+.010*(1-v)+.007*bump(u-.45,.22)))(lerp(t0+.12*v,t1,u)),{f'PT_{Sd}UpLeg':.92,'PT_Hips':.08},14,5,STEEL,TRIM,rim=.013,lift=.004,solid=True)
        for z in(kz+.110,.745):
            P=[lf(t,F(z),.003) for t in np.linspace(math.radians(100),math.radians(278),14)]; ribbon(l,P,l.sign,.022,.006,HIDE,wu); U=unit(P[3]-l.sign(P[3])); l.buckle(P[3]+U*.009,unit(P[4]-P[2]),Z,U,.028,.028,.003,TRIM,wu)
        for z0,z1,w_ in((kz+.045,kz+.100,{f'PT_{Sd}UpLeg':.8,f'PT_{Sd}Leg':.2}),(kz-.105,kz-.050,{f'PT_{Sd}UpLeg':.2,f'PT_{Sd}Leg':.8})): l.plate(lambda u,v,z0=z0,z1=z1:(lambda t:lf(t,F(lerp(z0,z1,v)),.021+rg(t)))(math.radians(lerp(-72,72,u))),w_,12,1,STEEL,IRON,rim=.008,lift=.003)
        def knee(u,v):
            x=2*u-1; t=x*1.20; h_=.088-.034*abs(x); y=2*v-1; return lf(t,F(kz+y*h_),.026+.024*(1-y*y)*(1-.5*x*x)+1.1*rg(t))
        l.plate(knee,wk,14,8,STEEL,TRIM,rim=.014,lift=.0045,thick=.006,solid=True)
        def fan(u,v): t=math.radians(lerp(-80,80,u)); r=lerp(.012,.046*(1+.12*math.cos(t*4)),v); q=lf(math.pi*.5*1.0,F(kz),.030); return q+np.array([s*.012*(1-v),math.cos(t)*r*.9,math.sin(t)*r])
        l.sign=lambda p: p-X*s; l.plate(fan,wk,8,2,STEEL,TRIM,rim=.009,solid=True)
        # ---- greave with a peaked bright foot edge, and a plated shoe
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots')
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2]); ph_=lambda t:max(0,1-abs(wrap(t))/.9)
        bo.plate(lambda u,v:shin(lerp(math.pi-1.45,math.pi+1.45,u),lerp(.130,kz-.090,v),.010),wd,12,6,STEEL,IRON,rim=.009)
        bo.plate(lambda u,v:(lambda t:shin(t,lerp(.128+.034*ph_(t),kz-.070+.018*math.cos(t),v),.015+1.1*rg(t)+.006*(1-v)**4))(lerp(-1.72,1.72,u)),wd,18,7,STEEL,TRIM,rim=.013,lift=.005,edges='v',only='bottom')
        for z in(.215,.33):
            P=[shin(t,z,.017) for t in np.linspace(1.62,2*math.pi-1.62,14)]; ribbon(bo,P,bo.sign,.020,.006,HIDE,wd); U=unit(P[3]-bo.sign(P[3])); bo.buckle(P[3]+U*.009,unit(P[4]-P[2]),Z,U,.026,.026,.003,TRIM,wd)
        pelt(bo,lambda u,v:shin(u*2*math.pi,lerp(kz-.085,kz-.130,v),.022+.010*v),15,1,.046,.0125,PELT,wd,bo.sign,rs,.30,True)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); n=5; bo.sign=lambda p: np.array([ot[0],p[1],.02])
        for k in range(n)[::-1]:
            y0,y1=.90*Lf*k/n-.004,.90*Lf*(k+1)/n+.010; bo.plate(lambda u,v,y0=y0,y1=y1:(lambda t,q:np.array([q[0],q[1],max(q[2],.012)]))(0,fl(math.radians(lerp(-84,84,u)),min(max(lerp(y0,y1-.008*abs(2*u-1),v),0),Lf),.012+.004*v+.006*max(0,1-abs(2*u-1)/.3))),wo,12,1,STEEL,TRIM if k==n-1 else IRON,rim=.008,lift=.003,thick=.004,only='top',edges='v')
    # ---- helm: a dome, cheek plates that leave a T-shaped slit, a bright brow and comb, and a crown of blades
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.023,.024,0]); zt=head[:,2].max()+.026; ze=J['Head'][2]+.098; zb=ze+.036; hz=zt-zb; zlo=J['Head'][2]-.020
    C1=np.array([c[0],c[1],zb]); H.sign=lambda p: np.array([c[0],c[1],min(p[2],zb)])
    def skin(a,z,g):
        t=min(max((z-zb)/hz,0),1); r=(1-t**2.05)**(1/2.05); dn=max(zb-z,0)/(zb-zlo); x,y=math.sin(a),-math.cos(a); back=step((abs(wrap(a))-1.5)/1.1)
        k=1-.055*dn; fl_=.034*back*max(dn-.45,0)**1.6/.38; nose=.018*max(0,1-abs(wrap(a))/.55)*(1-t)**.5
        return np.array([c[0]+x*((hr[0])*k*r+g*max(r,.15)+fl_),c[1]+y*(hr[1]*k*r+g*max(r,.15)+fl_)-nose,z+g*t])
    H.grid([[skin(a,zb-.012+(hz+.012)*math.sin(q),0) for a in B.A[::2]] for q in np.linspace(0,1.555,12)],STEEL,wh,True)
    H.grid([[skin(a,z,-.0085) for a in np.linspace(-1.2,1.2,17)] for z in np.linspace(zlo-.035,zb,6)],BLACK,wh)
    bot=lambda a:zlo-.036*max(0,1-abs(wrap(a))/.8)+.012*bump(abs(wrap(a))-1.5,.5)
    for s in(1,-1):
        H.plate(lambda u,v,s=s:(lambda a:skin(s*a,lerp(bot(a),ze-.012-.008*max(0,1-a/.8),v),0))(lerp(.105,math.pi,u)),wh,26,8,STEEL,TRIM,rim=.0115,lift=.005,thick=.007,solid=True)
        H.plate(lambda u,v,s=s:skin(s*lerp(.90,math.pi,u**1.2),lerp(ze-.024,zb+.004,v),.0045),wh,18,2,STEEL,STEEL,rim=.007,lift=.001,thick=.006,solid=True)
        p=skin(s*1.42,ze+.010,.008); boss_n=unit(p-H.sign(p)); H.stud(p,boss_n,.014,TRIM,wh,.6,12); H.stud(p+boss_n*.007,boss_n,.007,STEEL,wh,.7,8)
    brow=lambda a:zb+.014+.078*max(0,1-abs(a)/.46)**1.3+.010*max(0,abs(a)-.9)
    H.plate(lambda u,v:(lambda a:skin(a,lerp(ze+.012-.007*max(0,1-abs(a)/.8),brow(a),v),.009))(lerp(-1.36,1.36,u)),wh,34,5,TRIM,TRIM,rim=.006,lift=.0025,thick=.007,solid=True)
    arc=[skin(0,zb+hz*math.sin(q),.005) for q in np.linspace(.60,1.50,7)]+[skin(math.pi,zb+hz*math.sin(q),.005) for q in np.linspace(1.50,.05,12)]; ribbon(H,arc,lambda p:C1,.026,.010,TRIM,wh); H.sign=lambda p:C1
    # the crest: silver blades along the comb, tallest over the brow, and a swept wing of three at each temple
    for i,(q,L,r) in enumerate(((.62,.085,.0120),(.86,.125,.0150),(1.12,.165,.0175),(1.40,.150,.0170),(1.72,.120,.0155),(2.02,.092,.0135),(2.32,.066,.0115))):
        p=skin(0 if q<math.pi/2 else math.pi,zb+hz*math.sin(q),.012); n=unit(p-C1); crystal(H,p,n+Y*(.30+.12*i),r,L,wh,TRIM,5)
    for s in(1,-1):
        for k,(dz,L,r) in enumerate(((.030,.125,.0125),(.006,.100,.0110),(-.016,.075,.0095))): p=skin(s*(1.52+.07*k),ze+.012+dz,.010); crystal(H,p,np.array([s*.34,.86,.62-.26*k]),r,L,wh,TRIM,5)
    # mail under the helm
    H.grid([[ell(a,g,g,z) for a in B.A[::3]] for z,g in((zc+.010,.017),(zc+.04,.017),(zlo+.012,.013),(zlo+.03,.004))],STEEL,lambda p:{'PT_Neck':.7,'PT_Head':.3} if p[2]<zlo else wh,True,mail=(34,1/RING))
    # ---- what the body lends
    LJ=J['LeftLeg'][2]; LC=B.base['cloth_00_legs']['co']
    def cen_y(p): m=LC[(abs(LC[:,2]-p[2])<.03)&(LC[:,0]*p[0]>0)]; return(m[:,1].min()+m[:,1].max())/2
    bare=lambda p: p[2]>=LJ-.11 and not(LJ+.015<p[2]<.76 and p[1]<cen_y(p)-.018)
    B.lend(S['legs'],'cloth_00_legs',BLACK,lambda p:p+np.array([0,.020*np.clip((cen_y(p)-p[1])/.03,0,1),0]) if LJ-.13<p[2]<.80 else p,bare); B.lend(S['boots'],'cloth_00_boots',DARK,None,lambda p:p[2]<.160); B.lend(S['gloves'],'cloth_00_gauntlets',BLACK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.012)
    B.lend(S['body'],'cloth_00_body',BLACK,None,lambda p:abs(p[0])>lerp(xsh,abs(J['LeftForeArm'][0]),.70))
    B.write(S,UV,f'{OUT}/throneguard_{sex.lower()}_{{}}.glb')
os.makedirs(OUT,exist_ok=True)
for s in(sys.argv[4:] or['Male','Female']): run(s)
