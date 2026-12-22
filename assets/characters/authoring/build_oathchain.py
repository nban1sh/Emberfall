"""Models the Oathchain set (crypt section 2, the Gaol of Oaths, warrior) after Nick's Gaoler concept: black iron
with red edges, a flat-topped great helm, spikes, and a chain, padlock and keys on the belt. First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_oathchain.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/oathchain"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
STEEL,IRON,BRASS,RED,CLOTH,HIDE,DARK,PAD='metal2','metal3','metal1','cloth2','cloth1','leather1','leather2','leather3'
RING=.0125   # size of a mail ring
bump=lambda x,w: math.exp(-(x/w)**2)
lerp=lambda a,b,t:a+(b-a)*t
def spike(sh,c,d,r,L,w,col=RED,n=6):
    """a cone with flat sides"""
    d=unit(d); a=unit(np.cross(d,[.31,.52,.79])); b=np.cross(d,a); sh.grid([[c-d*.006+d*(L*k+.006)+(a*math.cos(t)+b*math.sin(t))*r*q for t in np.linspace(0,2*np.pi,n,endpoint=False)] for k,q in((0,1.),(.10,.92),(1.,.03))],col,w,True)
def wrap(a): return(a+math.pi)%(2*math.pi)-math.pi
def run(sex):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01','01_A_body']); J=B.J; S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    wT=B.near('cloth_00_body'); wS=B.near('01_A_body'); sh=S['body']; zsh=J['LeftArm'][2]
    axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    # ---- mail shirt: body, skirt and sleeves
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2
    N=72; rows=[[B.torso(a,z,.006+.012*max(0,(.93-z)/.17),False) for a in B.A] for z in np.linspace(.765,zsh+.045,26)]
    last=np.array(rows[-1]); zc=max(last[:,2].max()+.03,nk[:,2].min()+.03); c0=np.array([[nc[0]+math.sin(a)*(nr[0]+.012),nc[1]-math.cos(a)*(nr[1]+.012),zc] for a in B.A])
    for f in(.2,.4,.6,.8,1.): q=last*(1-f)+c0*f; q[:,2]=last[:,2]+(zc-last[:,2])*f**1.3; rows.append(q)
    A=np.array(rows)
    for _ in range(8): A[18:-1]=(A[17:-2]+2*A[18:-1]+A[19:])/4
    hem=A[0]; inner=np.stack([hem[:,0]*.96,(hem[:,1]-B.C(.77))*.96+B.C(.77),hem[:,2]+.012],1)
    hips=B.ring('cloth_00_body',1.0)
    def wM(p):   # the skirt hangs between both legs instead of clinging to one
        if p[2]>1.08: return wT(p)
        if p[2]>1.0: k=(p[2]-1.0)/.08; a=wT(p); m={b:a.get(b,0)*k+hips.get(b,0)*(1-k) for b in{**a,**hips}}; m=dict(sorted(m.items(),key=lambda t:-t[1])[:4]); q=sum(m.values()); return{b:x/q for b,x in m.items()}
        k=.80*np.clip((1.0-p[2])/.23,0,1); q=.5+.5*math.tanh(p[0]/.09); return{'PT_Hips':1-k,'PT_LeftUpLeg':k*q,'PT_RightUpLeg':k*(1-q)}
    sh.grid([inner,hem],PAD,wM,True); sh.grid(A,STEEL,wM,True,mail=(80,1/RING)); mail_top=A
    for s,Sd in((1,'Left'),(-1,'Right')):
        a,f=J[Sd+'Arm'],J[Sd+'ForeArm']; L=f-a; fn=B.limb('cloth_00_body',a,L,-.05,1.24,12,24,-Y,Z)
        G=[[fn(t,q,.008) for t in np.linspace(0,2*np.pi,24,endpoint=False)] for q in np.linspace(-.05,.70,9)]
        sh.grid(G,STEEL,wT,True,mail=(34,1/RING)); sh.grid([G[-1],[fn(t,.69,-.004) for t in np.linspace(0,2*np.pi,24,endpoint=False)]],DARK,wT,True)
    # ---- cuirass: breastplate with a keel, backplate, and a pointed lower plate over it
    sh.sign=axis; wC,wL,wB,wF=(B.ring('cloth_00_body',z) for z in(1.27,1.09,1.0,.95)); wP=lambda p:wC if p[2]>1.15 else wL
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18)   # 1 at the back, where a cloak has to lie flat
    def top(a):
        x=abs(wrap(a)); back=x>math.pi/2; x=math.pi-x if back else x
        return zsh+(.0 if not back else .015)-.012*bump(x,.35)*(0 if back else 1)-.115*(1/(1+math.exp(-(x-1.02)/.10)))
    keel=lambda a,z:.013*bump(wrap(a),.16)*np.clip((z-1.0)/.1,0,1)
    def chest(a,z): return B.torso(a,z,lerp(.012,.021,np.clip((z-1.10)/.08,0,1))-.011*bk(a)+keel(a,z)+.008*bump(abs(wrap(a))-.45,.35)*bump(z-1.28,.07))
    for a0,a1 in((-1.50,1.50),(math.pi-1.50,math.pi+1.50)):
        fnc=lambda u,v,a0=a0,a1=a1:(lambda a:chest(a,lerp(1.075,top(a),v)))(lerp(a0,a1,u)); sh.plate(fnc,wC,22,9,STEEL,RED,rim=.013,lift=.004,only='top')
    low=lambda a:1.165+.055*bump(wrap(a),.45)+.02*bump(wrap(a-math.pi),.6)
    sh.plate(lambda u,v:(lambda a:B.torso(a,lerp(1.005,low(a),v),.034+.006*v-(.018+.006*v)*bk(a)+keel(a,1.1)*.9))(u*2*math.pi),wL,44,3,STEEL,STEEL,rim=.012,closed=True,only='top')
    for s in(1,-1):   # side straps and buckles
        for z in(1.13,1.20):
            P=[B.torso(s*(math.pi/2+t),z,.024+(.010 if z<1.16 else 0)) for t in np.linspace(-.38,.38,7)]; U=[unit(p-axis(p)) for p in P]; sh.sweep(P,[Z]*7,U,strap(.022,.007),HIDE,wP(P[0])); sh.buckle(P[2]+U[2]*.010,unit(P[3]-P[1]),Z,U[2],.026,.030,.003,BRASS,wP(P[2]))
        for a,z in((.30,1.335),(.62,1.335),(.30,1.135),(.75,1.10)): p=chest(s*a,z)+(0 if z>1.2 else unit(chest(s*a,z)-axis(chest(s*a,z)))*.009); sh.stud(p,p-axis(p),.0065,IRON,wP(p))
    # gorget: two rings round the neck and a bib under the plates' edge
    ell=lambda a,rx,ry,z,dy=0: np.array([nc[0]+math.sin(a)*rx,nc[1]+dy-math.cos(a)*ry,z]); wn=lambda p:{'PT_Neck':.55,'PT_Spine3':.45}
    sh.sign=lambda p: np.array([nc[0],nc[1],p[2]])
    sh.plate(lambda u,v:ell(u*2*math.pi,lerp(nr[0]+.060,nr[0]+.026,v**.7),lerp(nr[1]+.058,nr[1]+.028,v**.7),lerp(zc-.030-.026*bump(wrap(u*2*math.pi),.7),zc+.022,v)),lambda p:{'PT_Spine3':1.},30,3,STEEL,RED,rim=.010,closed=True)
    sh.plate(lambda u,v:ell(u*2*math.pi,lerp(nr[0]+.025,nr[0]+.030,v),lerp(nr[1]+.026,nr[1]+.034,v),lerp(zc+.010,zc+.050,v)),wn,28,1,STEEL,IRON,rim=.009,closed=True,only='top')
    # ---- skirt: stiff leather panels with red edges round the hips, over the mail
    sh.sign=axis
    def panel(a0,half,z0,off,w,point=0.):
        def f(u,v):
            x=lerp(-1,1,u); zb=z0+point*abs(x); z=lerp(zb,.985,v); q=B.torso(a0+x*half*(1-.10*v),max(z,.80),off+(.026 if abs(a0)<2 else .010)*(1-v)+.004*bump(x,.3)); return q+np.array([0,0,min(z-.80,0)])
        sh.plate(f,w,8,6,CLOTH,RED,rim=.013,lift=.003,thick=.005,solid=True)
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.99-p[2])/.20,0,1)**.8))
    for s in(1,-1):
        q=.5+.5*s
        panel(s*2.62,.44,.745,.012,legs(.5+.35*s,.75)); panel(s*1.62,.52,.735,.030,legs(q,.75)); panel(s*.80,.36,.745,.038,legs(q,.85))
    def wG(p): return legs(.5+.22*float(np.clip(p[0]/.078,-1,1)),.92)(p)
    def flap(u,v):
        x=lerp(-1,1,u); z=lerp(.640+.075*abs(x),.985,v); w=lerp(.074,.066,v); e=B.torso(x*w/.17,max(z,.90),.044); y0=B.torso(0,.93,.056)[1]
        return np.array([x*w,lerp(y0,e[1],np.clip((z-.90)/.05,0,1))-.008*(1-v)-.006*bump(x,.25)+.010*x*x,z])
    sh.sign=lambda p: np.array([p[0],B.C(.95),p[2]]); sh.plate(flap,wG,8,9,CLOTH,RED,rim=.014,lift=.002,thick=.005,solid=True); sh.sign=axis
    # ---- red belt, square buckle, a chain slung on one hip, padlock and keys on the other
    zb=1.0; bo_=lambda a:.040-.021*bk(a); bt=[B.torso(a,zb,bo_(a)) for a in B.A]; un=[unit(p-axis(p)) for p in bt]; sh.sweep(bt,[Z]*72,un,strap(.046,.010),RED,wB,True)
    for i in range(6,72,6): sh.stud(bt[i]+un[i]*.009,un[i],.0055,IRON,wB)
    c=bt[0]+un[0]*.012
    for w,h,t,col in((.076,.066,.008,IRON),(.046,.038,.010,CLOTH)):
        R=[[c+X*x*w/2*k+Z*y*h/2*k-Y*d for x,y in((-1,-1),(0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0))] for d,k in((-.002,1.),(t-.003,1.),(t,.90))]; sh.grid(R,col,wB,True); sh.cap(R[-1],col,wB)
    hp=lambda a,z,o:B.torso(a,z,o); hang=legs(1.,.45)
    for a0,a1,dip,o in((.50,1.75,.105,.078),(.62,1.60,.060,.074)):
        P=[hp(lerp(a0,a1,t),.990-dip*(1-(2*t-1)**2),lerp(.052,o,1-(2*t-1)**4)) for t in np.linspace(0,1,24)]; sh.chain(P,[unit(p-axis(p)) for p in P],.0235,.034,.0225,.0040,IRON,hang)
    for a in(.50,1.75): p=hp(a,.992,.050); sh.stud(p,p-axis(p),.011,IRON,wB,.7,10)
    a_=-1.25; p=hp(a_,.985,.056); d=unit(p-axis(p)); w=wl=legs(0.,.45)(p-Z*.07); c=p+d*.012-Z*.072; a=unit(np.cross(Z,d))
    def lock(c,a,b,n,w,h,t,col):
        R=[]
        for y,k in((-.002,.96),(.003,1.),(t-.004,1.),(t,.90)): R.append([c+a*math.copysign(abs(math.cos(q))**.45,math.cos(q))*w/2*k+b*math.copysign(abs(math.sin(q))**.45,math.sin(q))*h/2*k+n*y for q in np.linspace(0,2*np.pi,20,endpoint=False)])
        sh.grid(R,col,wl,True); sh.cap(R[0],col,wl); sh.cap(R[-1],col,wl)
    lock(c,a,Z,d,.062,.056,.026,BRASS); lock(c+d*.024,a,Z,d,.044,.038,.004,IRON); sh.stud(c+d*.028+Z*.005,d,.007,DARK,w,.2); lock(c+d*.0275-Z*.007,a,Z,d,.005,.016,.0012,DARK)
    sh.tube([c+d*.012+Z*.022+a*.019*math.cos(q)+Z*(.030*max(math.sin(q),0)) for q in np.linspace(math.pi,0,11)],.0055,IRON,w,6,False)
    p=hp(-.78,.965,.062); d=unit(p-axis(p)); a=unit(np.cross(Z,d)); w=legs(0.,.45)(p-Z*.05); sh.tube([p+a*.022*math.cos(t)+Z*(.022*math.sin(t)-.012) for t in np.linspace(0,2*np.pi,14,endpoint=False)],.003,IRON,w,5)
    for k in(-1,0,1):   # three keys on a ring
        o=p-Z*.032+a*.010*k+d*(.003*k+.003); v=unit(-Z+a*.28*k); h=np.cross(d,v); sh.tube([o+v*.010+(v*math.cos(t)+h*math.sin(t))*.010 for t in np.linspace(0,2*np.pi,10,endpoint=False)],.0024,BRASS,w,4); sh.tube([o+v*.020,o+v*.045,o+v*.070],.0026,BRASS,w,5,False)
        for q in(.056,.066): sh.tube([o+v*q,o+v*q+h*.007,o+v*q+h*.014],.0026,BRASS,w,4,False)
    # ---- shoulders: a keeled cop, two plates down the arm, and a raised neck guard on the left
    for s,Sd in((1,'Left'),(-1,'Right')):
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.022,0,-.018]); sh.sign=lambda p,cx=cx: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.74)**2-(min(u,0)*.60)**2,.05)); q=.122*r+g+.010*bump(ph,.22); return cx+np.array([s*u*.140,math.sin(ph)*q*1.02,math.cos(ph)*q*1.05+.006])
        for u0,u1,g,sp in((.42,1.06,.004,84),(-.60,.62,.018,98)):
            sh.plate(lambda u,v,u0=u0,u1=u1,g=g,sp=sp:cop(lerp(u0+.10*abs(2*u-1)**2*(u0>0),u1-.10*abs(2*u-1)**2,v),math.radians(lerp(-sp,sp,u)),g+.004*v),wt,16,6 if u0<0 else 3,STEEL,RED,rim=.015 if u0<0 else .012,lift=.004,solid=True)
        for ph in(-66,-22,22,66): p=cop(.30,math.radians(ph),.0245); sh.stud(p,p-cx,.0065,BRASS,wt)
        # a raised edge towards the neck, and spikes
        sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*.2,0,0]); sh.plate(lambda u,v:(lambda ph:cop(-.50-.10*v,ph,.020)+np.array([-s*.006*v,0,.060*v*max(math.cos(ph),0)**.8]))(math.radians(lerp(-74,74,u))),wt,14,2,STEEL,RED,rim=.013,lift=.004,solid=True)
        for u,ph,g,rr,LL,dv in((.40,0,.024,.024,.088,(1.,0,.42)),(-.10,-30,.026,.017,.050,(.45,-.45,.8)),(-.10,30,.026,.017,.050,(.45,.45,.8)),(-.56,0,.066,.018,.062,(-.15,0,1.)),(.34,-52,.022,.013,.034,(.7,-.75,.1)),(.34,52,.022,.013,.034,(.7,.75,.1))): p=cop(u,math.radians(ph),g); spike(sh,p,np.array(dv)*np.array([s,1,1]),rr,LL,wt)
        # ---- vambrace with an elbow cop
        f,h=J[Sd+'ForeArm'],J[Sd+'Hand']; L=h-f; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f,L,.05,.95,12,32,Z,-Y); b.sign=lambda p,f=f,L=L: f+L*((p-f)@L/(L@L))
        for t0,t1,g in((-1.75,1.75,.016),(math.pi-1.52,math.pi+1.52,.011)):
            b.plate(lambda u,v,t0=t0,t1=t1,g=g:(lambda t:fn(t,lerp(.20,.86,v),g+.022*(1-v)**1.5+(.007*bump(t,.25) if g>.012 else 0)+.006*bump(v-0,.12)))(lerp(t0,t1,u)),wb,14 if g>.012 else 8,5,STEEL,STEEL,rim=.012)
        for q in(.40,.72):
            P=[fn(t,q,.019) for t in np.linspace(1.5,2*math.pi-1.5,16)]; U=[unit(p-b.sign(p)) for p in P]; b.sweep(P,[unit(L)]*16,U,strap(.018,.006),HIDE,wb); b.buckle(P[4]+U[4]*.009,unit(P[5]-P[3]),unit(L),U[4],.024,.024,.0028,BRASS,wb)
        for q in(.34,.78):
            for t in(-1.15,1.15): p=fn(t,q,.021); b.stud(p,p-b.sign(p),.0055,BRASS,wb)
        P=[fn(t,.88,.013) for t in np.linspace(0,2*np.pi,28,endpoint=False)]; U=[unit(p-b.sign(p)) for p in P]; b.sweep(P,[unit(L)]*28,U,[(-.020,-.008),(-.019,.010),(-.008,.016),(.008,.016),(.019,.010),(.020,-.008)],RED,wb,True)
        for q,LL in((.26,.060),(.44,.048),(.62,.040)):
            for t,k in((-.35,1.),): p=fn(t,q,.020+.016*(1-q)**2); spike(b,p,unit(p-b.sign(p))-unit(L)*.55,.015*k,LL*k,wb,RED if q>.3 else STEEL)
        # ---- gauntlet: flared cuff, back-of-hand plates
        g_=S['gloves']; GL=B.base['cloth_00_gauntlets']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wg=B.near('cloth_00_gauntlets'); wh={f'PT_{Sd}Hand':1.}
        wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:(lambda t:h+X*s*lerp(-.085,.012,v)+(gn(t,-.02,0)-(h-X*s*.02))*1.0+unit(gn(t,-.02,0)-(h-X*s*.02))*(.015+.022*(1-v)**1.6))(u*2*math.pi),wc,22,3,STEEL,RED,rim=.010,closed=True)
        for k,(x0,x1,o_) in enumerate(((.050,.090,.0075),(.026,.060,.0095),(.000,.036,.0115))):
            g_.plate(lambda u,v,x0=x0,x1=x1,o_=o_:gn(math.radians(lerp(-78,78,u)),lerp(x0,x1,v),o_+.003*v),wh,8,1,STEEL,STEEL,rim=.007,lift=.0025,thick=.004)
        # ---- legs
        l=S['legs']; K=J[Sd+'Leg']; hip=J[Sd+'UpLeg']; ft=J[Sd+'Foot']; wl_=B.near('cloth_00_legs'); LG=B.base['cloth_00_legs']['co']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zb_=.87,.12; ca,cb=cen(za),cen(zb_+.12); o=np.array([ca[0],ca[1],za]); ax=np.array([(cb[0]-ca[0]),(cb[1]-ca[1]),zb_+.12-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}
        l.plate(lambda u,v:(lambda t:lf(t,F(lerp(kz+.045,.80+.03*math.sin(t),v)),.012+.007*bump(t,.22)))(math.radians(lerp(-88,112,u))),wu,14,5,STEEL,STEEL,rim=.011)
        for z in(kz+.105,.745):
            P=[lf(t,F(z),.003) for t in np.linspace(math.radians(100),math.radians(278),14)]; U=[unit(p-l.sign(p)) for p in P]; l.sweep(P,[Z]*14,U,strap(.022,.006),HIDE,wu); l.buckle(P[3]+U[3]*.009,unit(P[4]-P[2]),Z,U[3],.028,.028,.003,BRASS,wu)
        for z0,z1,w_,g in((kz+.030,kz+.075,{f'PT_{Sd}UpLeg':.75,f'PT_{Sd}Leg':.25},.022),(kz-.075,kz-.030,{f'PT_{Sd}UpLeg':.2,f'PT_{Sd}Leg':.8},.022)):
            l.plate(lambda u,v,z0=z0,z1=z1,g=g:(lambda t:lf(t,F(lerp(z0,z1,v)),g+.006*bump(t,.25)))(math.radians(lerp(-72,72,u))),w_,10,1,STEEL,STEEL,rim=.008,lift=.003)
        kc=lf(0,F(kz),0)
        def cap(u,v):
            t=u*2*math.pi; k=math.cos(v*math.pi/2)**.75; r=.062*k; q=np.array([math.cos(t)*r*1.0,0,math.sin(t)*r*1.12]); return kc+q+np.array([0,.018-.050*math.sin(v*math.pi/2)**.9+.034*(q[0]/.062)**2-.007*bump(q[0],.014)*(v>.02),0])
        l.sign=lambda p,kc=kc: kc+np.array([0,.09,0]); l.plate(cap,wk,20,4,RED,IRON,rim=.011,closed=True,only='bottom')
        def fan(u,v): t=math.radians(lerp(-75,75,u)); r=lerp(.012,.052*(1+.10*math.cos(t*4)),v); return kc+np.array([s*(.056+.012*(1-v)),.052+0*r,0])+np.array([0,math.cos(t)*r*.9,math.sin(t)*r])
        l.sign=lambda p,kc=kc: p-X*s; l.plate(fan,wk,8,1,STEEL,IRON,rim=.009)
        # ---- greave and plated shoe
        bo=S['boots']; bt_=B.base['cloth_00_boots']; BC=bt_['co'][bt_['co'][:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots')
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2])
        for t0,t1,g in((math.pi-1.45,math.pi+1.45,.010),(-1.72,1.72,.015)):
            bo.plate(lambda u,v,t0=t0,t1=t1,g=g:(lambda t:shin(t,lerp(.135-.012*math.cos(t),kz-.085+.022*math.cos(t),v),g+(.009*bump(t,.20) if g>.012 else 0)))(lerp(t0,t1,u)),wd,12,6,STEEL,STEEL,rim=.011)
        for z in(.20,.33):
            P=[shin(t,z,.017) for t in np.linspace(1.62,2*math.pi-1.62,14)]; U=[unit(p-bo.sign(p)) for p in P]; bo.sweep(P,[Z]*14,U,strap(.020,.006),HIDE,wd); bo.buckle(P[3]+U[3]*.009,unit(P[4]-P[2]),Z,U[3],.026,.026,.003,BRASS,wd)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); fl=B.limb('cloth_00_boots',ot,-Y,0.,fy1-fy0-.012,12,28,Z,X*s,2,.16); n=5; Lf=fy1-fy0-.012; bo.sign=lambda p: np.array([ot[0],p[1],.02])
        for k in range(n)[::-1]:
            y0,y1=.90*Lf*k/n-.004,.90*Lf*(k+1)/n+.010; bo.plate(lambda u,v,y0=y0,y1=y1,k=k:(lambda q:np.array([q[0],q[1],max(q[2],.012)]))(fl(math.radians(lerp(-84,84,u)),min(max(lerp(y0,y1,v),0),Lf),.012+.004*v+.006*bump(math.radians(lerp(-84,84,u)),.2))),wo,10,1,STEEL,STEEL,rim=.008,lift=.003,thick=.004,only='top',edges='v')
    # ---- helm: rounded skull, comb, and a barred window
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.028,.024,0]); zt=head[:,2].max()+.008; ze=J['Head'][2]+.098; zb0=J['Head'][2]-.010
    H.sign=lambda p: np.array([c[0],c[1],p[2]]); M=B.A[::2]
    def pot(a,z,g):   # a barrel, narrower at the top, with a ridge down the face
        k=lerp(1.0,.90,np.clip((z-ze)/(zt-ze),0,1)); f=bump(wrap(a),.42)*np.clip((zt-.01-z)/.05,0,1); x,y=math.sin(a),-math.cos(a); e=(abs(x)**2.3+abs(y)**2.3)**(-1/2.3); return np.array([c[0]+x*e*(hr[0]*k+g),c[1]+y*e*(hr[1]*k+g)-.026*f,z])
    low_=lambda a: zb0-.034*bump(wrap(a),.40)-.004*bump(abs(wrap(a))-math.pi/2,.5)
    H.grid([[pot(a,low_(a)+.006,-.006) for a in M],[pot(a,low_(a),0) for a in M]]+[[pot(a,lerp(low_(a)+.004,zt-.006,v),0) for a in M] for v in np.linspace(.03,1,11)],STEEL,wh,True)
    top=[[pot(a,zt+h,g)*np.array([1,1,1]) if q==1 else np.array([c[0],c[1],0])*(1-q)+pot(a,zt+h,g)*np.array([q,q,1]) for a in M] for h,g,q in((-.006,0,1),(.000,-.003,1),(.006,0,.80),(.010,0,.40))]; H.grid(top,STEEL,wh,True); H.cap(top[-1],STEEL,wh)
    band=lambda z,w,o,col:H.sweep([pot(a,z(a),0) for a in B.A],[Z]*72,[unit(pot(a,z(a),.02)-pot(a,z(a),0)) for a in B.A],strap(w,o),col,wh,True)
    band(lambda a:zt-.013,.024,.0055,IRON); band(lambda a:ze+.034,.020,.0060,IRON); band(lambda a:low_(a)+.012,.022,.0055,IRON)
    for a in B.A[1::5]:
        for z,o in((zt-.013,.005),(low_(a)+.012,.005)): p=pot(a,z,o); H.stud(p,p-H.sign(p),.0045,STEEL,wh,.7,7)
    for s in(1,-1):   # eye slits with their frames
        E=lambda u,v,g:pot(s*lerp(.13,1.02,u),lerp(ze-.013,ze+.013,v),g); H.grid([[E(u,v,.0022) for u in np.linspace(0,1,9)] for v in(0,1)],PAD,wh)
        H.tube([E(u,v,.004) for u,v in [(x,0) for x in np.linspace(0,1,9)]+[(1,.5)]+[(x,1) for x in np.linspace(1,0,9)]+[(0,.5)]],.0050,IRON,wh,5)
        for i,j in((0,0),(1,0),(2,0),(0,1),(1,1),(2,1),(0,2),(1,2)): p=pot(s*(.36+.17*i+.08*(j%2)),ze-.050-.024*j,.0008); H.stud(p,p-H.sign(p),.0062,PAD,wh,.12,8)
    zz=np.linspace(low_(0)-.004,ze+.075,14); H.sweep([pot(0,z,0) for z in zz],[X]*14,[-Y]*14,[(-.015,-.006),(-.013,.005),(0,.013),(.013,.005),(.015,-.006)],IRON,wh)
    spike(H,pot(0,ze+.070,.001),Z-Y*.05,.0125,.050,wh,IRON,5)
    H.grid([[[nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+g),z] for a in B.A[::3]] for z,g in((zc+.006,.018),(zc+.04,.018),(zb0+.012,.013),(zb0+.03,.004))],STEEL,lambda p:{'PT_Neck':.7,'PT_Head':.3} if p[2]<zb0 else wh,True,mail=(34,1/RING))
    # ---- what the body lends
    LJ=J['LeftLeg'][2]
    def bare(p):   # leave out the cloth that plates cover on every side they are seen from
        if p[2]<LJ-.11: return False
        return not(LJ+.015<p[2]<.76 and p[1]<cen_y(p)-.018)
    LC=B.base['cloth_00_legs']['co']
    def cen_y(p): m=LC[(abs(LC[:,2]-p[2])<.03)&(LC[:,0]*p[0]>0)]; return(m[:,1].min()+m[:,1].max())/2
    B.lend(S['legs'],'cloth_00_legs',PAD,lambda p:p+np.array([0,.020*np.clip((cen_y(p)-p[1])/.03,0,1),0]) if LJ-.13<p[2]<.80 else p,bare); B.lend(S['boots'],'cloth_00_boots',DARK,None,lambda p:p[2]<.165); B.lend(S['gloves'],'cloth_00_gauntlets',DARK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.008)
    B.lend(S['body'],'cloth_00_body',None,None,lambda p:abs(p[0])>lerp(J['LeftArm'][0],J['LeftForeArm'][0],.60))
    B.write(S,UV,f'{OUT}/oathchain_{sex.lower()}_{{}}.glb')
for s in(sys.argv[4:] or['Male','Female']): run(s)
