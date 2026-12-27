"""Models the Skull Shaman set (crypt section 3, the Broken Deep, Cleric) after Nick's Skull Shaman concept:
a horned beast skull, small skulls on furred shoulders, a tooth necklace, bone charms and a skirt of torn red strips.
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_skullshaman.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/skullshaman"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
BEAD,BLACK,BONE,OCHRE,HIDE,RED,FUR='metal1','leather3','cloth3','cloth1','leather1','leather2','leather3'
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
    rnd=np.random.RandomState(7); sh.sign=axis
    def tuft(S_,p,d,down,L,r,wt,col=FUR):   # one flat lock of fur or hide
        d=unit(d); t=np.linspace(0,1,5); horn(S_,[p+d*L*x*(1-.35*x)+np.asarray(down)*L*.6*x*x for x in t],[r*(1-x)**.7+.0012 for x in t],col,wt,5,.55)
    def bone(S_,p,L,r,wt):   # a small hanging bone
        horn(S_,[p-Z*L*x for x in(0,.06,.14,.24,.76,.86,.94,1.)],[r*k for k in(.5,1.15,1.1,.6,.6,1.1,1.2,.5)],BONE,wt,7)
    # ---- a snug hide tunic with a cord of teeth
    sh.grid([[B.torso(a,z,.007-.004*bk(a)+.004*bump(abs(wrap(a))-.42,.30)*bump(z-1.29,.05)-.004*bump(wrap(a),.10)*step((1.3-z)/.1),False) for a in B.A[::2]] for z in np.linspace(.90,zsh-.02,20)],OCHRE,wT,True)
    ell=lambda a,g,z:np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+g),z])
    top=np.array([B.torso(a,zsh-.02,.007-.004*bk(a),False) for a in B.A[::2]]); col_=np.array([ell(a,.010,zc+.008) for a in B.A[::2]]); G=[]
    for f in(0,.25,.5,.75,1.): q=top*(1-f)+col_*f; q[:,2]=top[:,2]+(col_[:,2]-top[:,2])*f**1.4; G.append(q)
    sh.grid(G,OCHRE,wT,True); wS={'PT_Spine3':1.}
    sh.grid([[ell(a,g,z) for a in B.A[::3]] for z,g in((zc-.055,.004),(zc-.01,.006),(zc+.022,.008),(zc+.034,.005))],FUR,lambda p:{'PT_Neck':.6,'PT_Spine3':.4},True)
    neck=lambda a:(lambda k:lerp(ell(a,.030,zc-.004),B.torso(a,zsh-.045,.020),k))(.95*max(math.cos(a),0)**1.5+.10)
    P=[neck(a) for a in B.A[::2]]; sh.tube(P,.0050,HIDE,wS,6)
    for i,a in enumerate(np.linspace(-1.05,1.05,9)):
        p=neck(a); n=unit(p-axis(p)); L=.030+.034*bump(a,.55); horn(sh,[p+n*.006-Z*L*x+n*.004*math.sin(x*3) for x in(-.12,0,.25,.5,.75,1.)],[r*(.8+.4*bump(a,.5)) for r in(.004,.0082,.0085,.0070,.0045,.0008)],BONE,wS,8); sh.tube([p+n*.003+(X*math.cos(t)+Z*math.sin(t))*.0055 for t in np.linspace(0,2*np.pi,8,endpoint=False)],.0022,HIDE,wS,5) if i%2 else None
    # ---- the ribs of some beast, tied over the chest
    sh.sign=axis; wR=B.ring('cloth_00_body',1.24); zr=J['LeftArm'][2]-.115
    horn(sh,[B.torso(0,z,.014+.004*math.sin(i*1.9)) for i,z in enumerate(np.linspace(zr+.035,1.075,9))],[.008,.0135,.0115,.0130,.0110,.0120,.0095,.0070,.0010],BONE,wR,9,.8)
    for i in range(5):
        z=zr-.043*i; L=(1.02,1.20,1.26,1.16,.92)[i]
        for s in(1,-1):
            T=np.linspace(0,1,10); horn(sh,[B.torso(s*(.05+L*t),z+.030*math.sin(t*2.6)-.050*t*t,.012+.007*math.sin(t*math.pi)) for t in T],[.0098*(1-.30*i/4)*(1-t**3)**.6+.0012 for t in T],BONE,wR,8,.75)
            if i in(0,2): p=B.torso(s*(.05+L*.78),z+.022,.016); sh.tube([p+Z*.013*math.cos(t)+unit(p-axis(p))*.013*math.sin(t) for t in np.linspace(0,2*np.pi,10,endpoint=False)],.003,RED,wR,5)
    # ---- two belts, a buckle, a pouch, and bones hung from them
    off=lambda a,g:g-.010*bk(a)
    for z,w,g,t in((1.005,.040,.014,.008),(.960,.028,.017,.007)): ribbon(sh,[B.torso(a,z+.010*math.sin(a+.6)*(z<1),off(a,g)) for a in B.A[::2]],axis,w,t,HIDE,wB,True)
    p=B.torso(0,1.005,.024); sh.buckle(p,X,Z,-Y,.046,.046,.0050,BONE,wB)
    for i in range(3,34,3): p=B.torso(B.A[::2][i],1.005,off(B.A[::2][i],.021)); sh.stud(p,p-axis(p),.0045,BEAD,wB,.6,7)
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.98-p[2])/.20,0,1)**.8))
    for a,L in((-.42,.052),(.36,.060),(.62,.050),(.95,.056)): p=B.torso(a,.948,.036); bone(sh,p,L,.0085,legs(.5+.5*math.tanh(a*3),.45)(p-Z*.03)); sh.tube([p+Z*.026,p+Z*.012,p],.0025,HIDE,wB,5,False)
    p=B.torso(-1.05,.965,.034); n=unit(p-axis(p)); t1=unit(np.cross(Z,n)); w_=legs(.1,.25)(p)   # pouch
    sh.grid([[p+t1*math.cos(t)*.034*r+Z*(math.sin(t)*.036*r-.012)+n*d for t in np.linspace(0,2*np.pi,16,endpoint=False)] for r,d in((.9,-.012),(1.,.002),(1.,.014),(.82,.022),(.3,.026),(.02,.026))],HIDE,w_,True); sh.plate(lambda u,v:p+t1*(2*u-1)*.036+Z*(.028-.036*v+.010*(2*u-1)**2*v)+n*(.018+.012*math.sin(v*2)),w_,6,3,HIDE,HIDE,rim=.005,lift=.0015,thick=.004,solid=True); sh.stud(p+n*.031-Z*.006,n,.006,BONE,w_,.6,8)
    p=B.torso(.02,.940,.050); wg=legs(.5,.5)(p-Z*.05); horn(sh,[p-Z*x for x in(0,.006,.016,.024,.040,.062,.080,.090)],[.005,.012,.012,.008,.015,.021,.017,.004],BONE,wg,12); sh.tube([p+Z*.03,p+Z*.012,p-Z*.003],.003,HIDE,wB,5,False)
    for z in(.050,.066): sh.tube([p-Z*z+(X*math.cos(t)+Y*math.sin(t))*.0205 for t in np.linspace(0,2*np.pi,12,endpoint=False)],.0025,HIDE,wg,5)
    # ---- torn red strips; the front ones ride on the thighs
    LG=B.base['cloth_00_legs']['co']; KZ=J['LeftLeg'][2]
    torn=lambda x,k:.020*abs(x-.35*math.sin(k*3.1))+.016*abs(math.sin(x*5.1+k*2.3))
    for i,a_ in enumerate((1.60,1.86,2.12,2.38,2.64,2.90,3.10)):
        for s in(1,-1):
            L=KZ+.075+.040*math.sin(i*2.7+s*1.3)**2; f=lambda u,v,a=a_,s=s,L=L,i=i:(lambda x,z:B.torso(s*(a+x*.145*(1-.25*(1-v))),max(z,.80),lerp(.017,.046,step((2.3-a)/.6))+.005*(i%2)+.018*(1-v)*step((2.7-a)/.6))+np.array([0,0,min(z-.80,0)]))(lerp(-1,1,u),lerp(L+torn(2*u-1,i+s),.965,v))
            sh.plate(f,legs(.5+.5*s*math.tanh(math.sin(a_)*2.6),lerp(.60,.82,step((2.75-a_)/.6))),4,5,RED,RED,rim=.005,lift=.0015,thick=.004,solid=True)
    for x0,L in((-.030,KZ+.10),(.034,KZ+.075)):
        def mid(u,v,x0=x0,L=L): x=lerp(-1,1,u); z=lerp(L+torn(x,x0*90),.960,v); X_=x0+x*.036; e=B.torso(X_/.17,max(z,.90),.022); y0=B.torso(X_/.17,.93,.036)[1]; return np.array([X_,lerp(y0,e[1],np.clip((z-.90)/.05,0,1))+.006*x*x-(.004 if x0>0 else 0),z])
        sh.plate(mid,legs(.5+.5*math.tanh(x0*12),.90),4,6,RED,RED,rim=.005,lift=.0015,thick=.004,solid=True)
    H=S['helmet']
    for s,Sd in((1,'Left'),(-1,'Right')):
        # ---- furred shoulders
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.014,0,-.018])
        def cop(u,ph,g): r=math.sqrt(max(1-(max(u,0)*.74)**2-(min(u,0)*.50)**2,.05)); q=.100*r+g; return cx+np.array([s*u*.125,math.sin(ph)*q*1.02,math.cos(ph)*q*1.05+.004])
        sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        sh.plate(lambda u,v:cop(lerp(-.62,.72,v),math.radians(lerp(-98,98,u)),.004+.004*math.sin(v*3)),wt,14,5,FUR,FUR,rim=.010,lift=.002,solid=True)
        for u_,g,n_,LL in((.70,.006,9,.075),(.42,.010,9,.072),(.12,.012,8,.066),(-.22,.012,7,.060)):
            for k in range(n_):
                ph=math.radians(lerp(-98,98,(k+.5*(1 if u_ in(.42,-.22) else 0)+.25)/n_)+rnd.uniform(-5,5)); p=cop(u_,ph,g-.006); n=unit(p-cx); tuft(sh,p,np.array([s*1.,0,0])+n*.35+np.array([0,rnd.uniform(-.2,.2),0]),[0,0,-.8],LL*rnd.uniform(.85,1.15),.017,wt)
        # arm: a sleeve and two red bands
        f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; La=f_-A_; ua=B.limb('cloth_00_body',A_,La,.05,1.0,12,28,Z,-Y); wa_={f'PT_{Sd}Arm':1.}; sg=lambda p,A_=A_,La=La: A_+La*((p-A_)@La/(La@La))
        for q,cl in((.62,RED),(.72,HIDE)): ribbon(sh,[ua(t,q,.004) for t in np.linspace(0,2*np.pi,20,endpoint=False)],sg,.022,.005,cl,wa_,True)
        # ---- wrist wraps with a row of beads
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,.05,.95,12,32,Z,-Y); b.sign=lambda p,f_=f_,L=L: f_+L*((p-f_)@L/(L@L))
        b.plate(lambda u,v:fn(u*2*math.pi,lerp(.34,.90,v),.008+.003*(1-v)),wb,22,3,HIDE,FUR,rim=.007,closed=True)
        for i,q in enumerate((.40,.52,.80)): ribbon(b,[fn(t,q+.03*math.sin(t+i*2),.0115) for t in np.linspace(0,2*np.pi,20,endpoint=False)],b.sign,.020,.0045,RED if i==1 else FUR,wb,True)
        for t in np.linspace(0,2*np.pi,14,endpoint=False): p=fn(t,.67,.012); b.stud(p,p-b.sign(p),.0062,BEAD if round(t*2.23)%2 else BONE,wb,.8,7)
        for t in(-.7,-.25,.2): p=fn(t,.36,.012); tuft(b,p,-unit(L)+unit(p-b.sign(p))*.5,[0,0,0],.040,.0085,wb,BONE)
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}
        for x,w in((-.010,.016),(.036,.014),(.054,.014)): ribbon(g_,[gn(t+.0,x+.006*math.sin(t),.0025) for t in np.linspace(0,2*np.pi,20,endpoint=False)],g_.sign,w,.004,HIDE,wh_ if x>0 else {f'PT_{Sd}ForeArm':.4,f'PT_{Sd}Hand':.6},True) if x<.04 else None
        # ---- legs: strips over the thighs, a cord and teeth under the knee
        l=S['legs']; K=J[Sd+'Leg']; ft=J[Sd+'Foot']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wd={f'PT_{Sd}Leg':1.}; wu={f'PT_{Sd}UpLeg':1.}
        for i,t0 in enumerate((-24,2,28,54,80,104)):
            t0=math.radians(t0); L_=kz+.075+.045*math.sin(i*2.1+s)**2; g=.025+.006*(i%2)+.010*(i>3)
            def fr(u,v,t0=t0,L_=L_,g=g,i=i):
                x=lerp(-1,1,u); z=lerp(L_+torn(x,i*1.7+s),.965,v); t=t0+x*.27*(1-.25*(1-v)); q=lf(t,F(min(z,.84)),g+.012*(1-v)); w=lf(t,F(.84),.026); a=math.atan2(w[0],-(w[1]-B.C(.84))); return q if z<.80 else lerp(q+np.array([0,0,z-q[2]]),B.torso(a,max(z,.80),g+.004),step((z-.80)/.10))
            sh.sign=axis; sh.plate(fr,lambda p:(lambda m:{'PT_Hips':1-m,f'PT_{Sd}UpLeg':m})(.94*step((.945-p[2])/.13)),4,6,RED,RED,rim=.005,lift=.0015,thick=.004,solid=True)
        ribbon(l,[lf(t,F(kz-.085),.004) for t in np.linspace(0,2*np.pi,20,endpoint=False)],l.sign,.016,.005,HIDE,wd,True)
        for t in(-.5,-.15,.2,.55): p=lf(t,F(kz-.092),.009); tuft(l,p,-Z+unit(p-l.sign(p))*.15,[0,0,0],.036,.0075,wd,BONE)
        # ---- furred ankles, and sandal straps over the foot
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots')
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2])
        bo.plate(lambda u,v:shin(u*2*math.pi,lerp(.135,.250,v),.007),wd,22,3,HIDE,FUR,rim=.010,closed=True)
        for i,z in enumerate((.160,.195)): ribbon(bo,[shin(t,z+.010*math.sin(t+i*3),.0105) for t in np.linspace(0,2*np.pi,20,endpoint=False)],bo.sign,.018,.005,FUR,wd,True)
        for r_,(z,LL) in enumerate(((.236,.060),(.250,.050))):
            for k in range(13): t=(k+.5*r_)/13*2*math.pi; p=shin(t,z,.009-.004*r_); tuft(bo,p,Z+unit(p-bo.sign(p))*.55,[0,0,-.2],LL*rnd.uniform(.85,1.2),.014,wd)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); bo.sign=lambda p: np.array([ot[0],p[1],.02])
        for y in(.18,.48,.74): ribbon(bo,[(lambda q:np.array([q[0],q[1],max(q[2],.010)]))(fl(t,Lf*y,.002)) for t in np.linspace(-1.5,1.5,14)],bo.sign,.018,.005,HIDE,wo)
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.020,.026,0]); zt=head[:,2].max()+.026; ze=J['Head'][2]+.098; zb=ze+.036; hz=zt-zb; zlo=J['Head'][2]-.020
    C1=np.array([c[0],c[1],zb]); H.sign=lambda p: np.array([c[0],c[1],min(p[2],zb)])
    def skin(a,z,g):
        t=min(max((z-zb)/hz,0),1); r=(1-t**2.05)**(1/2.05); dn=max(zb-z,0)/(zb-zlo); x,y=math.sin(a),-math.cos(a); back=step((abs(wrap(a))-1.5)/1.1)
        k=1-.055*dn; fl_=.034*back*max(dn-.45,0)**1.6/.38; nose=.010*max(0,1-abs(wrap(a))/.55)*(1-t)**.5
        return np.array([c[0]+x*((hr[0])*k*r+g*max(r,.15)+fl_),c[1]+y*(hr[1]*k*r+g*max(r,.15)+fl_)-nose,z+g*t])

    # ---- the skull: a smooth cranium with a brow, deep sockets, cheekbones, a nose hole and a toothed upper jaw
    H.sign=lambda p:np.array([c[0],c[1],min(max(p[2],zlo),zb)]); ey=ze+.004
    low=lambda a:lerp(zlo+.004,ze-.040,step((abs(wrap(a))-.75)/.35))-.050*step((abs(wrap(a))-1.7)/.6)
    ex=lambda x,z:math.hypot((abs(x)-.043)/.031,(z-ey-.22*(abs(x)-.043))/.025)
    def bone_(a,z,g=0,dent=True):
        p=skin(a,z,.006); n=unit(p-np.array([c[0],c[1],lerp(z,zb,.35)])); x=p[0]-c[0]; f=step(math.cos(a)*3)
        d=.034*bump(x,.050)*step((ze-.018-z)/.05)+.013*bump(abs(x)-.070,.020)*bump(z-(ze-.040),.018)-.013*bump(abs(x)-.062,.018)*bump(z-(ze-.080),.020)
        e=ex(x,z); d+=(.009*bump(e-1.55,.42)*step((z-ey+.022)/.045) if dent else 0)-.004*bump(x,.012)*step((z-zb)/.03)-.006*bump(abs(wrap(a))-1.35,.35)*bump(z-(zb+.01),.05)
        if dent: d-=.024*step((1.50-e)/.85)+.022*step((1.2-math.hypot(x/.0135,(z-(ze-.050))/.021))/.6)
        return p+n*(d*f+g)
    A=[math.pi*math.copysign(abs(t)**1.45,t) for t in np.linspace(-1,1,73)[:-1]]
    rows=[0,.05,.10,.15,.20,.25,.30,.35]+list(np.linspace(.39,.86,20))+[.90,.95,1.]; R=[[bone_(a,lerp(low(a),zb+.02,v)) for a in A] for v in rows]+[[bone_(a,zb+.02+(hz-.02)*math.sin(q)) for a in A] for q in np.linspace(.12,1.553,12)]
    H.grid([[p+(np.array([c[0],c[1],p[2]+.010])-p)*.10 for p in R[0]]]+R,BONE,wh,True); H.cap(R[-1],BONE,wh)
    ang=lambda x,z:min(np.linspace(-1.3,1.3,105),key=lambda a:abs(skin(a,z,.006)[0]-c[0]-x))
    for s in(1,-1):   # dark sockets
        H.grid([[(lambda x,z:bone_(ang(x,z),z,-.0075,False))(s*(.043+.043*r*math.cos(t)),ey+.035*r*math.sin(t)+.008*r*math.cos(t)) for t in np.linspace(0,2*np.pi,20,endpoint=False)] for r in(1.,.6,.002)],BLACK,wh,True)
    H.grid([[(lambda x,z:bone_(ang(x,z),z,-.0075,False))(.0165*r*math.cos(t)*(1-.35*math.sin(t)),ze-.050+.027*r*math.sin(t)) for t in np.linspace(0,2*np.pi,16,endpoint=False)] for r in(1.,.5,.002)],BLACK,wh,True)
    for i in range(10):   # teeth, with long fangs at the corners
        x=(i-4.5)/4.5; a=ang(x*.060,zlo+.02); p=bone_(a,low(a)+.006,-.004); fang=i in(1,8); L=.048 if fang else .022; r=.0095 if fang else .0072; horn(H,[p+Z*.004-Z*L*t-Y*.006*math.sin(t*2.6) for t in np.linspace(0,1,5)],[r*(1-t)**.6+.001 for t in np.linspace(0,1,5)],BONE,wh,7)
    for s in(1,-1):   # big ringed horns
        p=skin(s*1.30,zb+.040,-.004); T=np.linspace(0,1,16); horn(H,[p+X*s*(.088*math.sin(t*2.1)-.010*t)+Z*(.205*t**1.5+.004*t)+Y*(.020*t) for t in T],[(.027*(1-t)**.72+.0012)*(1+(.07 if i%2 else 0)*(t<.7)) for i,t in enumerate(T)],HIDE,wh,12)
    for r_,(z,LL,n_) in enumerate(((zlo+.030,.070,13),(zlo+.004,.062,12))):   # fur behind the jaw and round the neck
        for k in range(n_): a=lerp(1.05,2*math.pi-1.05,(k+.5*r_)/(n_-1)); p=skin(a,z,-.020); tuft(H,p,unit(p-np.array([c[0],c[1],z]))*.55-Z,[0,0,-.3],LL*rnd.uniform(.85,1.15),.019,wh)
    H.grid([[skin(a,z,-.016) for a in B.A[::3]] for z in np.linspace(zlo-.004,ze,4)],FUR,wh,True)
    # ---- a small beast skull on each shoulder, looking outward
    C0=np.array([c[0],c[1],ze])
    for s,Sd in((1,'Left'),(-1,'Right')):
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; k=.50; yaw=s*math.radians(52); Rz=np.array([[math.cos(yaw),-math.sin(yaw),0],[math.sin(yaw),math.cos(yaw),0],[0,0,1]]); Rx=np.array([[1,0,0],[0,math.cos(-.35),-math.sin(-.35)],[0,math.sin(-.35),math.cos(-.35)]])
        O=A_+np.array([s*.040,-.030,.098]); M=lambda p:O+Rz@(Rx@((np.asarray(p)-C0)*np.array([k*.95,k*1.35,k])))
        sh.grid([[M(p) for p in r[::2]] for r in R[::2]],BONE,wt,True)
        for q in(1,-1):
            sh.grid([[M((lambda x,z:bone_(ang(x,z),z,-.0075,False))(q*(.043+.043*r*math.cos(t)),ey+.029*r*math.sin(t)+.008*r*math.cos(t))) for t in np.linspace(0,2*np.pi,12,endpoint=False)] for r in(1.,.002)],BLACK,wt,True)
            p=M(skin(q*1.25,zb+.03,0)); d=Rz@np.array([q*.7,.2,.8]); hook(sh,p,d,[0,0,1.],.010,.055,BONE,wt,6)
        for i in range(6): x=(i-2.5)/2.5; a=ang(x*.055,zlo+.02); p=M(bone_(a,low(a)+.006,-.004)); hook(sh,p,Rz@np.array([0,-.3,-1.]),-Z,.0052,.022,BONE,wt,5)
    # ---- what the body lends
    B.lend(S['legs'],'cloth_00_legs',OCHRE); B.lend(S['boots'],'cloth_00_boots',OCHRE,None,lambda p:p[2]<.20); B.lend(S['gloves'],'cloth_00_gauntlets',OCHRE)
    B.lend(S['body'],'cloth_00_body',OCHRE,None,lambda p:abs(p[0])>xsh-.03 and p[2]>1.15)
    B.write(S,UV,f'{OUT}/skullshaman_{sex.lower()}_{{}}.glb',alone=('helmet',))
for s in(sys.argv[4:] or['Male','Female']): run(s)
