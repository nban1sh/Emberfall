"""Models the five mail sets for the Stalker's Gladiator branch. Each is a mail shirt with a skirt, a broad belt, one heavy
shoulder on the left and a guarded sword arm on the right, like an arena fighter; each set adds its own helm and ornaments:
  gravelink  section 1: iron mail, crossed leather straps with a bronze boss, fur collar, spectacle helm
  ironlash   section 2: dark mail, three brass discs on the chest, banded sword arm, chain round the other, crested arena helm
  riftscale  section 3: rows of sea-green scales over mail, tall shoulder guard, finned helm
  pyreborn   section 4: black mail, sunburst chest plate with a burning core, gold face mask under a crest of flames
  blackscale  section 4: rows of black scales over mail, bone spikes on the shield shoulder and the sword arm, a horned helm of bone
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_gladiator.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters [set] [Male|Female]"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
GOLD,MAIL,PLATE,TRIM,CLOTH,GLOW,HIDE,STRAP,DARK='metal1','metal2','metal3','cloth1','cloth2','cloth3','leather1','leather2','leather3'
RING=.0125   # size of a mail ring
def flame(sh,p,d,up,L,r,col,wt,lean=.35):
    """a tongue of fire: broad low down, bending towards up at the tip"""
    d=unit(d); up=unit(up); T=np.linspace(0,1,8); horn(sh,[p-d*.004+d*L*t+up*L*(lean*t*t-.16*math.sin(t*math.pi)) for t in T],[r*(.55+1.5*t)*(1-t)**.9+.0008 for t in T],col,wt,8,.5)
def run(sex,LOOK):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']); J=B.J; S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    ONE,TWO,THREE,FOUR,FIVE=(LOOK==x for x in('gravelink','ironlash','riftscale','pyreborn','blackscale'))
    wT=B.near('cloth_00_body'); sh=S['body']; zsh=J['LeftArm'][2]; xsh=abs(J['LeftArm'][0]); axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2; zc=max(zsh+.075,nk[:,2].min()+.03)
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18); wC,wL,wB=(B.ring('cloth_00_body',z) for z in(1.27,1.09,1.0)); wP=lambda p:wC if p[2]>1.15 else wL
    KZ=J['LeftLeg'][2]; ell=lambda a,g,h,z: np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+h),z]); vee=lambda a,w=.85:max(0,1-abs(wrap(a))/w)
    # ---- mail shirt, then a mail skirt to the middle of the thighs; the back stays thin for the cloak
    hem0=KZ+(.150 if not TWO else .175)
    def coat(a,z,g=0,stiff=False):
        if z>=.80: return B.torso(a,z,.008+g-.006*bk(a)*step((z-1.0)/.1)+.024*step((.98-z)/.18)*(1-.9*bk(a)),stiff)
        q=B.torso(a,.80,0,stiff); d=q-np.array([0,B.C(.80),.80]); r=np.linalg.norm(d); h=.80-z; r2=r+.008+g+.024*(1-.9*bk(a))+.20*h*(1-.75*bk(a))+.022*h*math.cos(11*a+.6*math.sin(3*a)); d=d/r
        return np.array([d[0]*r2,B.C(.80)+d[1]*r2,z])
    def wG(p):   # the skirt hangs from the hips and follows both legs
        if p[2]>1.06: return wT(p)
        m=.96*np.clip((1.0-p[2])/.165,0,1)**.85; q=.5+.5*math.tanh(p[0]/.055); w={'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q),'PT_Hips':1-m}
        if p[2]>1.0: k=(p[2]-1.0)/.06; a=wT(p); w={b:a.get(b,0)*k+w.get(b,0)*(1-k) for b in{**a,**w}}
        w=dict(sorted(w.items(),key=lambda t:-t[1])[:4]); q=sum(w.values()); return{b:x/q for b,x in w.items()}
    def wF(p): w=wG(p); l,q=w.get('PT_LeftUpLeg',0),w.get('PT_RightUpLeg',0); m=(l+q)/2; k=.5; return{**w,'PT_LeftUpLeg':lerp(m,l,k),'PT_RightUpLeg':lerp(m,q,k)} if p[2]<1.0 else w   # the cloth in front stays between the legs
    dag=lambda a:(.038*abs(((a*9/(2*np.pi)+.5)%1)*2-1) if ONE else .030*abs(((a*12/(2*np.pi)+.5)%1)*2-1) if FOUR else 0)
    AA=np.linspace(0,2*np.pi,72,endpoint=False); G=[[coat(a,lerp(hem0+dag(a),1.0,v)) for a in AA] for v in np.linspace(0,1,12)]+[[coat(a,z) for a in AA] for z in np.linspace(1.03,zsh+.02,16)]
    last=np.array(G[-1]); ct=np.array([ell(a,.012,.012,zc+.012) for a in AA])
    for f in(.25,.5,.75,1.): q=last*(1-f)+ct*f; q[:,2]=last[:,2]+(ct[:,2]-last[:,2])*f**1.4; G.append(q)
    sh.grid(G,MAIL,wG,True,mail=(88,1/RING)); sh.grid([[coat(a,lerp(hem0+dag(a),.93,v),-.0045 if v else -.001) for a in AA] for v in(0,.02,.4,1.)],DARK,wG,True)
    sh.grid([[ell(a,g,g,z) for a in B.A[::3]] for z,g in((zc-.055,.004),(zc-.01,.006),(zc+.022,.008),(zc+.034,.005))],DARK,lambda p:{'PT_Neck':.6,'PT_Spine3':.4},True)
    sh.sign=axis; on=lambda a,z,g:coat(a,z,(g if z>1.02 else g*(1-.7*bk(a)))+.002,z>1.02)
    def strip(a0,a1,z0,z1,hw,g,col,trim,nv=8,rim=.007,point=0.,wt=None,taper=0.):   # a flat band that lies on the mail; hw in metres
        def f(u,v):
            x=lerp(-1,1,u); z=lerp(z0+point*abs(x),z1,v); a=lerp(a0,a1,v); p=on(a,z,g); r=max(math.hypot(p[0],p[1]-B.C(max(z,.8))),.08); return on(a+x*hw*(1-taper*v)/r,z,g)
        sh.plate(f,wt or wG,4,nv,col,trim,rim=rim,lift=.0015,thick=.004,solid=True); return f
    # ---- broad fighter's belt with a round buckle
    zb=1.005; bw=.074; off=lambda a:.026-.016*bk(a); P=[B.torso(a,zb,off(a)) for a in B.A]; ribbon(sh,P,axis,bw,.008,HIDE if ONE or THREE or FIVE else STRAP,wB,True); un=[unit(p-axis(p)) for p in P]
    for e in(-1,1): ribbon(sh,[p+Z*e*(bw/2-.004)+u*.004 for p,u in zip(P,un)],axis,.010,.007,PLATE if ONE else GOLD,wB,True)
    for i in range(5,68,5):
        if ONE: sh.stud(P[i]+un[i]*.007,un[i],.0075,PLATE,wB)
        elif TWO or FOUR or FIVE: disc(sh,P[i]+un[i]*.006,un[i],[(.018,0,GOLD),(.018,.003,GOLD),(.013,.0045,GOLD),(.009,.003,STRAP if TWO else GLOW),(.003,.0045,STRAP if TWO else GLOW)],wB,10)
        else: sh.stud(P[i]+un[i]*.006,un[i],.012,GOLD,wB,.55,10)
    c=P[0]+un[0]*.008; core=PLATE if ONE else DARK if TWO else GLOW if FOUR or FIVE else MAIL
    disc(sh,c,-Y,[(.046,-.004,GOLD),(.046,.006,GOLD),(.041,.011,GOLD),(.034,.011,GOLD),(.031,.006,core),(.018,.012 if not TWO else .008,core),(.004,.014,core)],wB)
    if TWO: sh.tube([c-Y*.012+X*.015*math.sin(t)+Z*.015*math.cos(t) for t in np.linspace(0,2*np.pi,14,endpoint=False)],.004,GOLD,wB,5)
    # ---- over the skirt: a cloth in front, and strips all round
    zt_=zb-.030
    if ONE:
        strip(0,0,KZ+.055,zt_,.058,.015,CLOTH,TRIM,10,.009,0.,wF,.12); strip(math.pi,math.pi,KZ+.08,zt_,.070,.022,CLOTH,TRIM,8,.009)
        for s in(1,-1): strip(s*1.35,s*1.30,.770,zt_,.075,.010,HIDE,STRAP,7,.010,.020); strip(s*2.05,s*2.05,.800,zt_,.055,.007,HIDE,STRAP,6,.010,.020)
    elif TWO:
        strip(0,0,KZ+.040,zt_,.050,.012,CLOTH,GOLD,10,.007,.045,wF)
        for i in range(1,16):
            a=.42+(2*np.pi-.84)*(i-1)/14; z0=.775 if i%2 else .790; f=strip(a,a,z0,zt_,.027,.007+.003*(i%2),HIDE,STRAP,6,.005)
            if abs(a-math.pi)<.75: continue   # nothing hard under the cloak
            for v in(.12,.42): p=f(.5,v); sh.stud(p,p-axis(p) if p[2]>.8 else p-np.array([0,B.C(.8),p[2]]),.007,GOLD,wG(p))
            p=f(.5,0.); q=unit(p-np.array([0,B.C(.8),p[2]])); disc(sh,p+q*.002,q,[(.016,-.003,GOLD),(.016,.003,GOLD),(.008,.006,GOLD)],wG(p),10)
    elif FOUR:
        strip(0,0,KZ+.045,zt_,.056,.012,CLOTH,GOLD,10,.008,.055,wF)
        for i in range(1,14):
            a=.50+(2*np.pi-1.0)*(i-1)/12; f=strip(a,a,.765+.012*(i%2),zt_,.034,.007+.003*(i%2),PLATE,GOLD,6,.006,.026)
            if abs(a-math.pi)<.75: continue
            p=f(.5,.22); q=unit(p-np.array([0,B.C(.8),p[2]])); disc(sh,p+q*.001,q,[(.012,-.002,GOLD),(.012,.003,GOLD),(.008,.0045,GLOW),(.002,.007,GLOW)],wG(p),8,lambda t:.8+.45*abs(math.cos(t)))
    # ---- scales: rows of rounded, slightly domed plates
    def scale(S_,at,w,h,col,wt,rim=None):   # at(x,y,g): a point x to the side and y down from the top, g off the surface
        G=[[at(x*w*wd,y*h,.003+.007*y+.0045*(1-x*x)*(1-.3*y)) for x in(-1,-.5,0,.5,1)] for y,wd in((0,.94),(.40,1.),(.68,.88),(.88,.55),(1.,.10))]; S_.grid(G,(lambda i,j:col if i<3 else rim or col),wt)
    def scales(z0,z1,n,m,hw,L,g,wt,a0=0,a1=2*np.pi,edge=None,cols=(CLOTH,PLATE)):
        for k in range(n):
            zt=lerp(z0,z1,k/max(n-1,1)); e=edge(k) if edge else 1
            for i in range(m):
                a=a0+(a1-a0)*(i+.5*(k%2)+.25)/m
                def at(x,y,q,a=a,zt=zt): p=on(a,zt-y,g+q); r=max(math.hypot(p[0],p[1]-B.C(max(zt-y,.8))),.08); return on(a+x/r,zt-y,g+q)
                scale(sh,at,hw,L,cols[(i*7+k*3)%5==0],wt,GOLD if k==0 else None)
    if FIVE:   # long pointed scales over the hips, a coat of them on the chest, and a fur edge under the belt
        scales(.815,.962,4,20,.0340,.080,.012,wG); scales(1.075,zsh-.030,8,19,.0310,.062,.001,wT)
        strip(0,0,KZ+.045,zt_,.052,.030,TRIM,GOLD,10,.007,.050,wF); p=on(0,.80,.036); crown(sh,p-Y*.004,-Y,Z,.036,.0026,GOLD,wG(p))
    if THREE:
        scales(.835,.965,5,26,.0265,.056,.012,wG)                      # over the hips
        scales(1.075,zsh-.035,9,22,.0265,.052,.001,wT)                 # over the chest
        strip(0,0,KZ+.050,zt_,.046,.030,TRIM,GOLD,10,.006,.050,wF)
    # ---- the chest ornament of each set
    pt_=lambda a,z,g:B.torso(a,z,.008+g-.006*bk(a))
    if ONE:
        for s in(1,-1):   # crossed straps, front and back, meeting under a bronze boss
            for a0,a1 in((s*1.02,-s*.95),(math.pi-s*1.02,math.pi+s*.95)):
                f=a1<2 and a0<2; g=.004+(.004 if s>0 else 0)*(1 if f else .3); Q=[pt_(lerp(a0,a1,t),lerp(zsh+.005,1.035,t),g) for t in np.linspace(0,1,18)]; ribbon(sh,Q,axis,.034,.006,HIDE,wP)
                if f:
                    for i in(3,5,12,14): sh.stud(Q[i]+unit(Q[i]-axis(Q[i]))*.005,Q[i]-axis(Q[i]),.006,PLATE,wP(Q[i]))
        p=pt_(0,lerp(zsh+.005,1.035,.515),.010); disc(sh,p,unit(p-axis(p)),[(.056,-.006,GOLD),(.056,.004,GOLD),(.050,.008,GOLD),(.042,.006,GOLD),(.040,.008,PLATE),(.024,.013,PLATE),(.022,.017,GOLD),(.012,.022,GOLD),(.002,.024,GOLD)],wC,28)
    elif TWO:   # three brass discs hung from a yoke
        for s in(1,-1):
            Q=[pt_(s*lerp(.80,.42,t),lerp(zsh+.01,zsh-.10,t),.005) for t in np.linspace(0,1,8)]; ribbon(sh,Q,axis,.030,.006,STRAP,wC); Q=[pt_(s*lerp(.55,2.5,t),1.245,.004) for t in np.linspace(0,1,18)]; ribbon(sh,Q,axis,.034,.006,STRAP,wC)
        for a,z,r in((.40,zsh-.105,.068),(-.40,zsh-.105,.068),(0,zsh-.225,.072)):
            p=pt_(a,z,.010); n=unit(unit(p-axis(p))+Z*.05); disc(sh,p,n,[(r,-.016,GOLD),(r,.004,GOLD),(r*.93,.009,GOLD),(r*.82,.009,GOLD),(r*.77,.005,PLATE),(r*.52,.012,PLATE),(r*.48,.017,GOLD),(r*.30,.021,GOLD),(.002,.025,GOLD)],wC,30)
        p=pt_(0,zsh-.075,.014); disc(sh,p,-Y,[(.020,-.010,GOLD),(.020,.004,GOLD),(.012,.009,GOLD),(.002,.011,GOLD)],wC,12)
    elif FOUR:   # a small sunburst plate with a burning core
        zq=zsh-.150; hx=.150
        def sun(u,v):
            t=u*2*math.pi; r=v*(1+.0*t); x=math.sin(t)*r*hx; z=zq+math.cos(t)*r*(.120 if math.cos(t)>0 else .150); R_=max(np.linalg.norm(pt_(0,z,0)-axis(pt_(0,z,0))),.08); return pt_(x/R_/1.25,z,.012+.010*(1-v*v))
        sh.plate(sun,wC,40,6,PLATE,GOLD,rim=.012,lift=.004,closed=True,only='top')
        for i in range(12):
            t=i*math.pi/6; L=.98 if i%2==0 else .72
            def ray(u,v,t=t,L=L): r=lerp(.36,L*.93,v); w=(.20 if i%2==0 else .15)*(1-v)**.9+.004; return sun(((t+(u-.5)*2*w*.8/max(r,.3))/(2*math.pi))%1,r)+unit(sun(0,.01)-axis(sun(0,.01)))*(.003+.007*(1-abs(2*u-1)))
            sh.plate(ray,wC,2,3,GOLD,GOLD,rim=.003,lift=.0005,thick=.003,edges='')
        p=sun(0,.001); disc(sh,p-Y*.001,-Y,[(.050,-.004,GOLD),(.050,.008,GOLD),(.043,.013,GOLD),(.037,.010,GOLD),(.034,.010,GLOW),(.022,.019,GLOW),(.008,.023,GLOW),(.001,.0235,GLOW)],wC,26)
        for s in(1,-1):
            for a0,a1,z0,z1 in((.78,2.5,1.215,1.215),): ribbon(sh,[pt_(s*lerp(a0,a1,t),lerp(z0,z1,t),.005) for t in np.linspace(0,1,14)],axis,.030,.006,STRAP,wC)
    elif FIVE:   # splinters of bone round a burning heart
        p=pt_(0,zsh-.150,.014); n=unit(p-axis(p))
        for i in range(12): t=i*math.pi/6+.26; L=(.090,.062)[i%2]; d=X*math.sin(t)+Z*math.cos(t); crystal(sh,p+d*.034+n*.002,d+n*.12,.0125 if i%2==0 else .0095,L,wC,GOLD if i%2==0 else PLATE,5)
        disc(sh,p,n,[(.046,-.012,GOLD),(.046,.008,GOLD),(.040,.014,GOLD),(.034,.011,GOLD),(.031,.012,GLOW),(.018,.024,GLOW),(.002,.030,GLOW)],wC,6)
    # ---- collar
    sh.sign=lambda p: np.array([nc[0],nc[1],p[2]]); wn=lambda p:{'PT_Spine3':1.}
    if FIVE: rs=np.random.RandomState(9); pelt(sh,lambda u,v:(lambda a:ell(a,lerp(.030,.088-.036*bk(a),v),lerp(.030,.084-.044*bk(a),v),lerp(zc+.014,zc-.050,v)))(u*2*math.pi),25,3,.052,.0130,(STRAP,HIDE,HIDE),wn,lambda p:np.array([nc[0],nc[1],zc-.09]),rs,.45,True,lambda u:bk(u*2*math.pi))
    elif ONE:
        rs=np.random.RandomState(4)
        for k,(g0,z,n,L) in enumerate(((.070,zc-.052,46,.072),(.050,zc-.026,40,.066),(.030,zc-.002,34,.055))):
            for i in range(n):
                a=2*np.pi*(i+.5*(k%2))/n+rs.uniform(-.03,.03); thin=.55*bk(a); p=ell(a,g0*(1-.4*thin),g0*(1-.4*thin),z+.004*rs.uniform(-1,1)); o=np.array([math.sin(a),-math.cos(a),-.15-.5*bk(a)]); lock(sh,p,o,L*rs.uniform(.8,1.15)*(1-.35*thin),.0125,STRAP if (i+k)%4 else HIDE,wn)
        sh.grid([[ell(a,g,g,z) for a in B.A[::3]] for z,g in((zc-.070,.070),(zc-.045,.066),(zc-.012,.045),(zc+.012,.022),(zc+.014,.010))],STRAP,wn,True)
    else:
        sh.plate(lambda u,v:(lambda a:ell(a,lerp(.074,.027,v**.7),lerp(.070+.012*vee(a),.029,v**.7),lerp(zc-.040-(.040 if FOUR else .018)*vee(a),zc+.018,v)))(u*2*math.pi),wn,36,4,PLATE if not THREE else CLOTH,GOLD,rim=.010,lift=.004,closed=True)
        sh.plate(lambda u,v:(lambda a:ell(a,.026,.028,lerp(zc+.008,zc+.046,v)))(u*2*math.pi),lambda p:{'PT_Neck':.55,'PT_Spine3':.45},28,2,PLATE if not THREE else CLOTH,GOLD,rim=.009,closed=True,only='top')
    LG=B.base['cloth_00_legs']['co']
    for s,Sd in((1,'Left'),(-1,'Right')):
        A_=J[Sd+'Arm']; f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.022,0,-.018]); big=s>0   # the left shoulder leads
        # ---- sleeve of mail to the elbow
        La=f_-A_; ua=B.limb('cloth_00_body',A_,La,-.05,1.12,14,28,Z,-Y); lim_=lambda p:A_+La*((p-A_)@La/(La@La)); sh.sign=lim_; T24=np.linspace(0,2*np.pi,28,endpoint=False); q1=.80 if ONE or THREE else .98
        sh.grid([[ua(t,q,.009+(.007*step((q-.4)/.4) if ONE or THREE else 0)) for t in T24] for q in np.linspace(-.02,q1,10)],MAIL,wT,True,mail=(36,1/RING)); sh.grid([[ua(t,q,o) for t in T24] for q,o in((q1,.0155 if ONE or THREE else .009),(q1-.01,.004),(q1-.12,.002))],DARK,wT,True)
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.72)**2-(min(u,0)*.58)**2,.05)); q=.126*r+g+.006*max(0,1-abs(ph)/.5); return cx+np.array([s*u*.144,math.sin(ph)*q*1.02,math.cos(ph)*q*1.06+.006])
        def cap_(layers,col,trim,nu=16,rim=.012):
            sh.sign=lambda p: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
            for u0,u1,g,sp,nv in layers: sh.plate(lambda u,v:cop(lerp(u0,u1+.07*(max(0,1-abs(2*u-1)/.8)-.5),v),math.radians(lerp(-sp,sp,u)),g+.006*v),wt,nu,nv,col,trim,rim=rim,lift=.004,solid=True)
        if big:
            if ONE:
                cap_(((.62,1.08,.004,84,2),(.24,.76,.012,92,2),(-.52,.40,.020,98,5)),HIDE,PLATE)
                for ph in(-70,-35,0,35,70):
                    for u,g in((.05,.0250),(.60,.0215),(.95,.0135)): p=cop(u,math.radians(ph),g); sh.stud(p,p-cx,.0070,PLATE,wt)
                p=cop(-.12,0,.027); disc(sh,p,p-cx+np.array([s*.02,0,0]),[(.034,-.006,GOLD),(.034,.004,GOLD),(.026,.008,GOLD),(.012,.016,PLATE),(.001,.018,PLATE)],wt,18)
            elif TWO:
                cap_(((.90,1.28,-.004,80,2),(.60,1.04,.004,86,2),(.26,.76,.012,92,2),(-.58,.44,.020,100,5)),PLATE,GOLD)
                for ph in(-60,-20,20,60): p=cop(.12,math.radians(ph),.0265); sh.stud(p,p-cx,.0075,GOLD,wt)
            elif FIVE:   # lapped plates with a ridge of bone spikes growing out of them
                cap_(((.60,1.10,.002,86,2),(.24,.78,.011,92,2),(-.58,.42,.020,100,5)),PLATE,GOLD)
                for ph,u_,L,r in((-58,.02,.085,.0135),(-30,-.06,.130,.0170),(0,-.12,.175,.0200),(30,-.06,.140,.0175),(58,.02,.090,.0140),(-44,.40,.075,.0120),(-14,.36,.105,.0140),(16,.36,.110,.0145),(46,.40,.078,.0120),(-28,.78,.055,.0095),(2,.76,.070,.0110),(32,.78,.055,.0095)):
                    p=cop(u_,math.radians(ph),.018); crystal(sh,p,unit(p-cx)*.8+np.array([s*(.35+.35*u_),0,.55]),r,L,wt,GOLD,5)
            elif THREE:   # scales on the shoulder, ending in a broad gold-edged cap
                cap_(((-.60,.02,.016,100,3),),PLATE,GOLD)
                for k in range(5)[::-1]:
                    n_=9+(k%2); u0=.02+.235*k
                    for i in range(n_):
                        ph=math.radians(lerp(-84,84,(i+.5)/n_)); scale(sh,lambda x,y,q,ph=ph,u0=u0,k=k:cop(u0+y/.144,ph+x/.126,.014-.0028*k+q),.0225,.058,(CLOTH,PLATE)[(i*3+k)%4==0],wt,GOLD if k==4 else None)
            else:
                cap_(((.90,1.28,-.004,80,2),(.60,1.04,.004,86,2),(.26,.76,.012,92,2),(-.58,.44,.020,100,5)),PLATE,GOLD)
                for u_,LL,phs in((.34,.070,(-55,-18,18,55)),(.68,.060,(-36,0,36))):
                    for ph in phs: p=cop(u_,math.radians(ph),.020-.010*u_); flame(sh,p,unit(p-cx)+np.array([s*.6,0,0]),[s*.1,0,1.],LL,.012,GLOW if u_<.5 else GOLD,wt)
            if not (ONE or FIVE):   # the raised guard that covers the neck on the shield side
                H_={'ironlash':.085,'riftscale':.120,'pyreborn':.080}[LOOK]; sh.sign=lambda p:cx+np.array([s*.2,0,0]); fan_=(lambda ph:1+.10*math.cos(ph*9)) if THREE else (lambda ph:1.)
                gd=lambda ph,v,g=0:cop(-.50-.10*v,ph,.020)+np.array([-s*(.004*v+g),0,H_*v*max(math.cos(ph),0)**(.6 if THREE else .8)*fan_(ph)])
                sh.plate(lambda u,v:gd(math.radians(lerp(-76,76,u)),v),wt,30 if THREE else 16,4,CLOTH if THREE else PLATE,GOLD,rim=.011,lift=.004,solid=True)
                if THREE:
                    for ph in(-.70,-.35,0,.35,.70): ribbon(sh,[gd(ph,v) for v in np.linspace(.05,.93,6)],lambda p:p+np.array([-s*.1,0,0]) if 0 else cx+np.array([s*.2,0,0]),.007,.006,GOLD,wt)
                else: p=gd(0,.50); disc(sh,p+np.array([s*.0,0,0]),np.array([-s,0,.1]),[(.022,-.002,GOLD),(.022,.005,GOLD),(.012,.010,GLOW if FOUR else GOLD),(.001,.012,GLOW if FOUR else GOLD)],wt,16)
        elif ONE: cap_(((-.40,.42,.008,86,4),),HIDE,STRAP,14,.009)
        elif THREE or FIVE:   # a plain cap, and scales down the sleeve
            cap_(((-.46,.36,.012,92,4),),PLATE,GOLD,14)
            for k in range(3)[::-1]:
                n_=8+(k%2)
                for i in range(n_): t=lerp(-2.0,2.0,(i+.5)/n_); scale(sh,lambda x,y,q,t=t,k=k:ua(t+x/.066,.34+.15*k+y/np.linalg.norm(La),.013+.004*k+q),.0205,.056,(CLOTH,PLATE)[(i*3+k)%4==0],wT,GOLD if k==2 else None)
        else:   # the sword arm: bands of metal that lap down from the shoulder
            cap_(((.52,.98,.000,86,2),(.12,.62,.007,90,2),(-.46,.26,.013,94,4)),PLATE,GOLD,14,.009)
            sh.sign=lim_; wa=lambda p:(lambda k:{f'PT_{Sd}Arm':1-k,f'PT_{Sd}ForeArm':k})(.5*step(((p-A_)@La/(La@La)-.85)/.2))
            for k in range(3): q0=.56+.145*k; sh.plate(lambda u,v:ua(lerp(-2.3,2.3,u),lerp(q0,q0+.185,v),.016+.006*v),wa,16,1,PLATE,GOLD if k%2 else PLATE,rim=.007,lift=.003,thick=.004,solid=True)
        # ---- forearms
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,-.02,.95,13,32,Z,-Y); b.sign=lambda p: f_+L*((p-f_)@L/(L@L)); pk=lambda t:vee(t,.9); TT=np.linspace(0,2*np.pi,24,endpoint=False)
        if ONE:
            b.plate(lambda u,v:fn(u*2*math.pi,lerp(.26,.88,v),.010+.006*(1-v)),wb,28,4,HIDE,STRAP,rim=.012,closed=True)
            if big:
                for t in(-1.05,-.35,.35,1.05): b.plate(lambda u,v:fn(t+(u-.5)*.34,lerp(.33,.82,v),.0175+.004*(1-v)),wb,3,4,PLATE,PLATE,rim=.004,lift=.001,thick=.004)
            for q in(.40,.74) if big else(.36,.48,.60,.72): ribbon(b,[fn(t,q+(0 if big else .03*math.sin(t)),.022 if big else .0165) for t in TT],b.sign,.018,.005,STRAP,wb,True)
            for q in(.40,.74): p=fn(1.6,q,.028 if big else .022); b.buckle(p,unit(fn(1.7,q,.02)-fn(1.5,q,.02)),unit(L),unit(p-b.sign(p)),.024,.024,.003,GOLD,wb)
        elif THREE or FIVE:
            b.plate(lambda u,v:(lambda t:fn(t,lerp(.22-.08*pk(t),.88,v),.011+.014*(1-v)**1.6))(u*2*math.pi),wb,32,5,PLATE,GOLD,rim=.011,lift=.004,closed=True)
            for k in range(4)[::-1]:
                for i in range(5): t=lerp(-1.1,1.1,(i+.5*(k%2)+.25)/5); scale(b,lambda x,y,q,t=t,k=k:fn(t+x/.05,.30+.125*k+y/np.linalg.norm(L),.022+.013*(1-(.3+.125*k))**1.6+q),.0165,.046,(CLOTH,PLATE)[(i+k)%4==0],wb)
            if FIVE:   # spikes in place of the fin
                for q,l_ in((.34,.052),(.46,.066),(.58,.058),(.70,.044)): p=fn(-math.pi/2+.35,q,.022+.012*(1-q)); crystal(b,p,unit(p-b.sign(p))-unit(h-f_)*.75,.0105,l_,wb,GOLD,5)
            else: e0=lambda v,u:fn(-math.pi/2,lerp(.30,.80,u),.014+.052*v*(1-.75*u)*(1+.14*math.cos(u*22)))-L*.10*v; b.sign=lambda p:p-Z; b.plate(lambda u,v:e0(v,u),wb,16,2,CLOTH,GOLD,rim=.006,lift=.002,thick=.005,solid=True)
        else:
            if big and TWO:   # a chain wound round the arm over leather
                b.plate(lambda u,v:fn(u*2*math.pi,lerp(.18,.90,v),.009+.004*(1-v)),wb,28,4,STRAP,HIDE,rim=.012,closed=True)
                Q=[fn(t,lerp(.27,.80,t/(8*math.pi)),.021) for t in np.linspace(0,8*math.pi,110)]; b.chain(Q,[unit(p-b.sign(p)) for p in Q],.0205,.030,.0195,.0036,PLATE,wb)
            elif big:
                b.plate(lambda u,v:(lambda t:fn(t,lerp(.22-.10*pk(t),.88,v),.012+.020*(1-v)**1.6+.006*vee(t,.35)))(u*2*math.pi),wb,36,6,PLATE,GOLD,rim=.013,lift=.005,closed=True)
                for q in(.36,.56,.74): p=fn(0,q,.020+.013*(1-q)); disc(b,p,p-b.sign(p),[(.015,-.004,GOLD),(.015,.003,GOLD),(.010,.005,GLOW),(.001,.008,GLOW)],wb,8,lambda t:.8+.4*abs(math.cos(t)))
            else:
                for k in range(5): q0=.10+.155*k; b.plate(lambda u,v:fn(lerp(-2.45,2.45,u),lerp(q0,q0+.195,v),.012+.012*(1-q0)**2+.006*v),wb if k else {f'PT_{Sd}ForeArm':.75,f'PT_{Sd}Arm':.25},18,1,PLATE,GOLD if k%2 else PLATE,rim=.007,lift=.003,thick=.004,solid=True)
                b.grid([[fn(t,q,.006) for t in TT] for q in(.02,.3,.6,.93)],DARK,wb,True)
                for q in(.40,.70): ribbon(b,[fn(t,q,.013) for t in np.linspace(2.2,2*math.pi-2.2,9)],b.sign,.018,.005,HIDE,wb)
        # ---- gloves
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:(lambda t:h+X*s*lerp(-.066-.010*pk(t),.010,v)+(gn(t,-.02,0)-(h-X*s*.02))+unit(gn(t,-.02,0)-(h-X*s*.02))*(.010+.013*(1-v)**1.6))(u*2*math.pi),wc,26,3,HIDE if ONE else PLATE,STRAP if ONE else GOLD,rim=.009,closed=True)
        if ONE:
            for t in(-.75,-.25,.25,.75): p=gn(t,.070,.003); g_.stud(p,p-g_.sign(p),.008,PLATE,wh_)
        for x0,x1,o_,pt in(((.010,.055,.0070,.0),) if ONE else ((.046,.090,.0070,.0),(.000,.062,.0100,.016))): g_.plate(lambda u,v:gn(math.radians(lerp(-74,74,u)),lerp(x0,x1-pt*abs(2*u-1),v),o_+.003*v),wh_,10,2,HIDE if ONE else CLOTH if THREE or FIVE else PLATE,STRAP if ONE else GOLD if pt else PLATE,rim=.007,lift=.0025,thick=.004)
        # ---- legs: padded, with a knee cop
        l=S['legs']; K=J[Sd+'Leg']; ft=J[Sd+'Foot']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}; rg=lambda t:.008*max(0,1-abs(t)/.4)
        T28=np.linspace(0,2*np.pi,28,endpoint=False)
        if ONE:
            for q,g in((kz+.060,.010),(kz+.085,.011)): ribbon(l,[lf(t,F(q+.010*math.sin(t+q*90)),g) for t in T28],l.sign,.026,.005,HIDE,wu,True)
        else: l.grid([[lf(t,F(z),.009) for t in T28] for z in np.linspace(kz+.045,.80,8)],MAIL,wu,True,mail=(40,1/RING)); l.grid([[lf(t,F(kz+.046),g) for t in T28] for g in(.009,-.002)],DARK,wu,True)
        kn=lambda u,v:(lambda x,y:lf(x*1.15,F(kz+y*(.074-(.026 if FOUR or TWO else .016)*abs(x)**(1 if FOUR or TWO else 2))),.018+.026*(1-y*y)*(1-.5*x*x)+rg(x*1.15)*(0 if ONE else 1)))(2*u-1,2*v-1)
        l.plate(kn,wk,14,8,HIDE if ONE else CLOTH if THREE or FIVE else PLATE,PLATE if ONE else GOLD,rim=.012,lift=.004,thick=.006,solid=True)
        if ONE: p=kn(.5,.5); l.stud(p,-Y,.014,GOLD,wk,.6,12)
        elif FIVE:
            for y,L in((.60,.050),(.80,.038)): p=kn(.5,y); crystal(l,p,-Y*.8+Z*.75,.0105,L,wk,GOLD,5)
        elif FOUR: p=kn(.5,.5); disc(l,p,-Y,[(.021,-.004,GOLD),(.021,.004,GOLD),(.014,.007,GLOW),(.001,.011,GLOW)],wk,10,lambda t:.8+.4*abs(math.cos(t)))
        ribbon(l,[lf(t,F(kz-.004),.010) for t in np.linspace(1.15,2*math.pi-1.15,14)],l.sign,.022,.005,HIDE if not ONE else STRAP,wk)
        # ---- greaves and shoes
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots')
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2])
        if ONE:   # leather wrapped with straps, and a splinted shin
            bo.plate(lambda u,v:shin(u*2*math.pi,lerp(.128,kz-.085,v),.008+.004*v),wd,28,5,HIDE,STRAP,rim=.014,closed=True)
            for t in(-.75,-.25,.25,.75): bo.plate(lambda u,v:shin(t+(u-.5)*.30,lerp(.165,kz-.115,v),.0145+.003*v),wd,3,5,PLATE,PLATE,rim=.004,lift=.001,thick=.004)
            for z in(.205,.290,.365): ribbon(bo,[shin(t,z,.020) for t in T28],bo.sign,.018,.005,STRAP,wd,True); p=shin(1.35,z,.026); bo.buckle(p,unit(shin(1.45,z,.02)-shin(1.25,z,.02)),Z,unit(p-bo.sign(p)),.024,.024,.003,GOLD,wd)
        else:
            bo.plate(lambda u,v:(lambda t:shin(t,lerp(.128+.034*vee(t,.9),kz-.078+.030*math.cos(t)*(t>-1.6)*(t<1.6),v),.014+1.1*rg(t)+.006*(1-v)**4))(lerp(-1.95,1.95,u)),wd,20,8,PLATE,GOLD,rim=.012,lift=.0045)
            if THREE or FIVE:
                for k in range(5)[::-1]:
                    for i in range(4): t=lerp(-.85,.85,(i+.5*(k%2)+.25)/4); scale(bo,lambda x,y,q,t=t,k=k:shin(t+x/.055,.395-.046*k-y,.0165+1.1*rg(t)+q),.0190,.050,(CLOTH,PLATE)[(i+k)%4==0],wd)
            elif TWO:
                for z in(.20,.30): p=shin(0,z+.03,.024); disc(bo,p,-Y,[(.019,-.006,GOLD),(.019,.003,GOLD),(.013,.007,GOLD),(.001,.009,GOLD)],wd,16)
            else:
                for i,z in enumerate((.215,.270,.325)): p=shin(0,z,.0235); disc(bo,p,-Y,[(.017+.002*i,-.006,GOLD),(.017+.002*i,.002,GOLD),(.011+.002*i,.005,GLOW),(.001,.008,GLOW)],wd,8,lambda t:.75+.55*abs(math.cos(t)))
            for z in(.215,.33): Q=[shin(t,z,.012) for t in np.linspace(1.85,2*math.pi-1.85,12)]; ribbon(bo,Q,bo.sign,.020,.006,HIDE,wd); U=unit(Q[3]-bo.sign(Q[3])); bo.buckle(Q[3]+U*.009,unit(Q[4]-Q[2]),Z,U,.026,.026,.003,GOLD,wd)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); bo.sign=lambda p: np.array([ot[0],p[1],.02]); low_=lambda q:np.array([q[0],q[1],max(q[2],.012)])
        if ONE or THREE or FIVE:   # straps over the foot and a toe cap
            for y in(.18,.44): ribbon(bo,[low_(fl(math.radians(t),Lf*(y+.05*math.cos(math.radians(t))),.004)) for t in np.linspace(-84,84,13)],bo.sign,.022,.005,STRAP if ONE else GOLD,wo)
            bo.plate(lambda u,v:low_(fl(math.radians(lerp(-80,80,u)),lerp(Lf*(.62+.16*abs(2*u-1)),Lf*.95,v),.005)),wo,10,2,PLATE if ONE else CLOTH,PLATE if ONE else GOLD,rim=.007,lift=.002,thick=.004,solid=True)
        else:
            for k in range(5)[::-1]: y0,y1=.90*Lf*k/5-.004,.90*Lf*(k+1)/5+.010; bo.plate(lambda u,v:low_(fl(math.radians(lerp(-84,84,u)),min(max(lerp(y0,y1-.008*abs(2*u-1),v),0),Lf),.012+.004*v+.005*max(0,1-abs(2*u-1)/.3))),wo,12,1,PLATE,GOLD if k==4 else PLATE,rim=.008,lift=.003,thick=.004,only='top',edges='v')
    helm(B,S['helmet'],head,ell,nc,nr,zc,J,(ONE,TWO,THREE,FOUR,FIVE),vee)
    # ---- what the body lends
    LJ=J['LeftLeg'][2]; B.lend(S['legs'],'cloth_00_legs',DARK if not ONE else STRAP,None,(lambda p:p[2]>=LJ-.12) if ONE else lambda p:p[2]>=.13 and not LJ+.085<p[2]<.75); B.lend(S['boots'],'cloth_00_boots',STRAP if ONE or THREE or FIVE else DARK,None,lambda p:p[2]<.165)
    B.lend(S['gloves'],'cloth_00_gauntlets',STRAP if ONE else DARK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.012); B.lend(S['body'],'cloth_00_body',DARK,None,lambda p:abs(p[0])>lerp(xsh,abs(J['LeftForeArm'][0]),.66))
    B.write(S,UV,f'{OUT}/{LOOK}/{LOOK}_{sex.lower()}_{{}}.glb',alone=('helmet',),glow=(GLOW,) if FOUR or FIVE else ())
def helm(B,H,head,ell,nc,nr,zc,J,which,vee):
    ONE,TWO,THREE,FOUR,FIVE=which; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.021,.022,0]); zt=head[:,2].max()+.024; ze=J['Head'][2]+.098; zb=ze+.034; hz=zt-zb; zlo=J['Head'][2]-.020; C1=np.array([c[0],c[1],zb])
    base=lambda p: np.array([c[0],c[1],min(p[2],zb)])
    def skin(a,z,g,nose=.016):
        t=min(max((z-zb)/hz,0),1); r=(1-t**2.05)**(1/2.05); dn=max(zb-z,0)/(zb-zlo); x,y=math.sin(a),-math.cos(a); back=step((abs(wrap(a))-1.5)/1.1); k=1-.055*dn; fl_=.030*back*max(dn-.45,0)**1.6/.38
        return np.array([c[0]+x*(hr[0]*k*r+g*max(r,.15)+fl_),c[1]+y*(hr[1]*k*r+g*max(r,.15)+fl_)-nose*vee(a,.55)*(1-t)**.5,z+g*t])
    dome=lambda q,a,g:skin(a,zb+hz*math.sin(q),g); H.sign=base; DOME=CLOTH if THREE else PLATE; Q=np.linspace(0,1.555,13)
    H.grid([[skin(a,zb-.004+(hz+.004)*math.sin(q),0) for a in B.A[::2]] for q in Q],DOME,wh,True); H.grid([[skin(a,z,-.010) for a in B.A[::2]] for z in(zb-.004,zb+.03)],DARK,wh,True); H.grid([[skin(a,zb-.004,g) for a in B.A[::2]] for g in(0,-.010)],DARK,wh,True)
    mid=lambda n,q0,q1,g:[dome(q0+(math.pi-q0-q1)*i/(n-1),0,g) if q0+(math.pi-q0-q1)*i/(n-1)<math.pi/2 else dome(math.pi-(q0+(math.pi-q0-q1)*i/(n-1)),math.pi,g) for i in range(n)]   # from brow to nape over the top
    def slit_eyes(sk,hw,h0,h1,col):   # two dark almond eyes
        for s in(1,-1): H.grid([[sk(s*lerp(.13,.13+hw,u),ze+(v-.5)*(h0+(h1-h0)*u)*math.sin(math.pi*min(max(u*.86+.10,0),1))**.6+.006*u) for u in np.linspace(0,1,9)] for v in(0,.5,1)],col,wh)
    wv=lambda p:(lambda k:{'PT_Head':1-.75*k,'PT_Neck':.45*k,'PT_Spine3':.30*k})(step((zlo+.03-p[2])/.09))
    if ONE:
        ribbon(H,[skin(a,zb+.008,.000) for a in B.A],base,.030,.006,GOLD,wh,True); M=mid(20,.05,.05,0); ribbon(H,M,lambda p:C1,.030,.005,GOLD,wh); ribbon(H,M,lambda p:C1,.012,.013,GOLD,wh)
        for s in(1,-1): ribbon(H,[dome(q,s*math.pi/2,0) for q in np.linspace(.05,1.45,10)],lambda p:C1,.024,.005,GOLD,wh)
        for a in B.A[3::6]: p=skin(a,zb+.008,.006); H.stud(p,p-base(p),.0055,PLATE,wh)
        # spectacles: a ring round each eye, a nose guard and heavy brows
        for s in(1,-1):
            R=[skin(s*(.36+.29*math.cos(t)),ze-.006+.031*math.sin(t),.006,.022) for t in np.linspace(0,2*np.pi,20,endpoint=False)]; H.tube(R,.0060,GOLD,wh,7)
            H.tube([skin(s*lerp(.06,.80,t),ze+.022+.020*math.sin(t*2.5)-.010*t,.011,.024) for t in np.linspace(0,1,10)],.0085,GOLD,wh,7,False)
            H.plate(lambda u,v:skin(s*lerp(.78,1.55,u),lerp(zlo-.012+.030*abs(u-.35),ze+.030,v),.003),wh,10,6,PLATE,GOLD,rim=.009,lift=.003,thick=.005,solid=True)
        z_=np.linspace(ze-.062,ze+.030,9); H.sweep([skin(0,z,.004+.010*bump(z-(ze-.055),.03),.022) for z in z_],[X]*9,[-Y]*9,[(-.013,-.004),(-.011,.004),(0,.009),(.011,.004),(.013,-.004)],GOLD,wh)
        T=np.linspace(1.15,2*math.pi-1.15,40); G=[[skin(a,z,.001) for a in T] for z in np.linspace(zb,zlo+.01,6)]+[[ell(a,g,g,z) for a in T] for z,g in((zlo-.020,.046),(zlo-.050,.062))]; H.grid(G,MAIL,wv,False,mail=(50,1/RING))
        H.grid([[p*np.array([.985,.985,1]) for p in g] for g in G],DARK,wv)
    elif TWO:
        # brim: a wide sheet that rises over the brow
        rim_=lambda a,v:skin(a,zb+.002,.001)+unit(np.array([math.sin(a),-math.cos(a),0]))*(.066+.014*vee(a,1.2)-.016*bump(abs(wrap(a))-math.pi/2,.5))*v+Z*(.024*bump(wrap(a),.6)*v-.020*v*v*(1-bump(wrap(a),.7)))
        H.sign=lambda p:p-Z; H.plate(lambda u,v:rim_(u*2*math.pi,v),wh,48,3,PLATE,GOLD,rim=.010,lift=.003,thick=.005,closed=True,only='top',solid=True); H.sign=base
        ribbon(H,[skin(a,zb+.014,.000) for a in B.A],base,.022,.006,GOLD,wh,True)
        vis=lambda a,z:skin(a,z,.013)-Y*.012*vee(a,1.0)*bump(z-(ze-.055),.07); bot=lambda a:zlo-.026*vee(a,.8)
        H.plate(lambda u,v:(lambda a:vis(a,lerp(bot(a),zb+.004,v)))(lerp(-1.30,1.30,u)),wh,28,9,PLATE,GOLD,rim=.011,lift=.004,thick=.006,solid=True)
        H.plate(lambda u,v:skin(lerp(1.22,2*math.pi-1.22,u),lerp(zlo+.004,zb+.004,v),.003),wh,26,5,PLATE,GOLD,rim=.010,lift=.004,thick=.006,solid=True)
        for s in(1,-1):   # round eye grilles
            E=lambda x,y,g:(lambda p:p+unit(p-base(p))*g)(vis(s*(.44+x/.098),ze-.006+y)); r=.031
            H.grid([[E(r*k*math.cos(t),r*k*math.sin(t),.003) for t in np.linspace(0,2*np.pi,20,endpoint=False)] for k in(1.,.5,.02)],DARK,wh,True); H.tube([E(r*math.cos(t),r*math.sin(t),.005) for t in np.linspace(0,2*np.pi,22,endpoint=False)],.0055,GOLD,wh,6)
            for d in(-.018,-.006,.006,.018): w_=math.sqrt(r*r-d*d); H.tube([E(d,y*w_,.005) for y in(-1,0,1)],.0020,GOLD,wh,4,False); H.tube([E(y*w_,d,.005) for y in(-1,0,1)],.0020,GOLD,wh,4,False)
            for i in range(3):
                for j in range(3-i%2): p=vis(s*(.20+.13*j+.065*(i%2)),ze-.062-.017*i); H.stud(p,p-base(p),.0048,DARK,wh,.2,7)
        ribbon(H,[vis(0,z) for z in np.linspace(bot(0)+.012,zb,10)],base,.012,.007,GOLD,wh)
        # crest: a tall fin with a square front, and a brush of feathers on it
        N=26; M=mid(N,.10,.02,.000); O=[unit((p-C1)*np.array([0,1,1])) for p in M]; hh=[.070+.030*math.sin(math.pi*min(i/(N-1)*1.25,1)) for i in range(N)]
        O=[unit(o_+np.array([0,-.55*(1-i/(N-1))**3,.20])) for i,o_ in enumerate(O)]
        for x in(1,-1): H.grid([[M[i]+O[i]*(-.006+hh[i]*v)+X*x*(.0085-.0035*v) for i in range(N)] for v in(0,.35,.7,1.)],PLATE,wh)
        H.sweep([M[i]+O[i]*hh[i] for i in range(N)],[X]*N,O,[(-.0085,-.006),(-.0085,.004),(0,.008),(.0085,.004),(.0085,-.006)],GOLD,wh); H.sweep([M[0]+O[0]*hh[0]*v for v in(-.05,.35,.7,1.)],[X]*4,[-Y]*4,[(-.010,-.004),(-.009,.005),(.009,.005),(.010,-.004)],GOLD,wh); H.sweep([M[-1]+O[-1]*hh[-1]*v for v in(-.05,.35,.7,1.)],[X]*4,[Y]*4,[(-.010,-.004),(-.009,.005),(.009,.005),(.010,-.004)],GOLD,wh)
        for k in range(22):
            i=1+k*(N-3)/21; j=int(i); p=M[j]+O[j]*(hh[j]+.004); q=unit(O[j]+Y*.35)
            for x in(-.4,.4): horn(H,[p+(q*t+Y*.35*t*t)*.060+X*x*.010*t for t in(0,.35,.7,1.)],[.0095,.0105,.0085,.001],CLOTH if k%2 else TRIM,wh,6)
    elif THREE:
        for k in range(4)[::-1]:   # scales on the dome
            n=20-2*k; q0=.62+.26*k-.16
            for i in range(n):
                a=2*np.pi*(i+.5*(k%2))/n
                if q0>1.3: continue
                G=[[skin(a+x*wd*math.pi/n*1.02,zb+hz*math.sin(max(q0-y*.40,.10)),.002+.006*y+.004*(1-x*x)) for x in(-1,-.5,0,.5,1)] for y,wd in((0,.94),(.40,1.),(.70,.86),(.90,.5),(1.,.10))]; H.grid(G,(CLOTH,PLATE)[(i*3+k)%5==0],wh)
        ribbon(H,[skin(a,zb+.008+.018*vee(a,.6),.001) for a in B.A],base,.022,.007,GOLD,wh,True)
        chk=lambda a:lerp(zlo-.020,zlo+.006,step((abs(a)-.4)/.8))
        for s in(1,-1):
            H.plate(lambda u,v:(lambda a:skin(s*a,lerp(chk(a),zb+.006,v),.004)-Y*.006*vee(a,1.))(lerp(.40+.34*math.sin(math.pi*min(v*1.12,1))**1.2*(v>.35)*step((v-.35)/.2)-.10*(1-v),1.45,u)),wh,14,10,CLOTH,GOLD,rim=.009,lift=.003,thick=.005,solid=True)
            # a ribbed fin behind each cheek
            e0=skin(s*1.52,ze-.004,.004); H.sign=lambda p:p-Y*.1
            def fin(u,v): t=lerp(-.95,1.05,u); R_=(.030+.092*v*(1-.22*abs(t)))*(1+.10*v*math.cos(u*math.pi*8)); return e0+X*s*(.004+.040*v)+Y*(R_*math.cos(t)*.80-.018)+Z*(R_*math.sin(t)*1.05+.010)
            H.plate(fin,wh,32,4,TRIM,GOLD,rim=.007,lift=.0025,thick=.005,solid=True)
            for u in(.125,.375,.625,.875,.0,1.):
                for sd in(1,-1): H.tube([fin(u,v)+np.array([s,0,0])*sd*.0025-X*s*(.0025) for v in(0,.35,.7,.96)],.0030,GOLD,wh,5,False)
            H.sign=base
        H.plate(lambda u,v:skin(lerp(1.35,2*math.pi-1.35,u),lerp(zlo-.004,zb+.006,v),.002),wh,26,5,CLOTH,GOLD,rim=.010,lift=.004,thick=.006,solid=True)
        z_=np.linspace(ze-.040,zb+.030,8); H.sweep([skin(0,z,.004,.022) for z in z_],[X]*8,[-Y]*8,[(-.011,-.004),(-.009,.004),(0,.009),(.009,.004),(.011,-.004)],GOLD,wh)
        # the fin along the top
        N=33; M=mid(N,.25,-.25 if 0 else .02,.000); O=[unit((p-C1)*np.array([0,1,1])+Y*.05) for p in M]; hh=[(.018+.085*math.sin(math.pi*(i/(N-1))**.75)**.8)*(1+.10*math.cos(i*math.pi/2)) for i in range(N)]
        H.sign=lambda p:p-X; at_=lambda A,u:(lambda i,f:np.asarray(A[i])*(1-f)+np.asarray(A[i+1])*f)(min(int(u*(N-1)),N-2),u*(N-1)-min(int(u*(N-1)),N-2))
        H.plate(lambda u,v:at_(M,u)+at_(O,u)*(-.004+at_(hh,u)*v),wh,2*N-2,3,TRIM,GOLD,rim=.007,lift=.0025,thick=.005,solid=True,edges='v',only='top')
        for i in range(0,N,4):
            for x in(.0005,-.0055): H.tube([M[i]+O[i]*hh[i]*v+X*x for v in(0,.5,1.)],.0032,GOLD,wh,5,False)
    elif FIVE:
        # a skull-like visor with narrow burning eyes, a ridge of bone along the brow, and two bone horns that sweep back
        vis=lambda a,z:skin(a,z,.008,.0)-Y*(.020*bump(a,.22)*step((z-(ze-.075))/.03)*step((ze+.028-z)/.05)+.018*bump(a,.42)*bump(z-(zlo+.020),.035)); bot=lambda a:zlo-.034*vee(a,.75)
        H.plate(lambda u,v:skin(lerp(1.16,2*math.pi-1.16,u),lerp(zlo+.002,zb+.004,v),.001),wh,26,5,PLATE,GOLD,rim=.010,lift=.004,thick=.006,solid=True)
        H.plate(lambda u,v:(lambda a:vis(a,lerp(bot(a),zb+.012+.026*vee(a,.5),v)))(lerp(-1.22,1.22,u)),wh,36,16,CLOTH,GOLD,rim=.009,lift=.003,thick=.006,solid=True)
        off_=lambda g:(lambda a,z:(lambda p:p+unit(p-base(p))*g)(vis(a,z))); slit_eyes(off_(.0035),.54,.030,.040,DARK)
        for s in(1,-1):
            H.grid([[off_(.0050)(s*lerp(.24,.56,u),ze+.003+.005*u+(v-.5)*.011*math.sin(math.pi*min(max(u*.86+.10,0),1))**.6) for u in np.linspace(0,1,8)] for v in(0,.5,1)],GLOW,wh)
            H.tube([off_(.005)(s*lerp(.08,.90,t),ze+.016+.030*t) for t in np.linspace(0,1,10)],.0080,GOLD,wh,7,False)
            for k in range(3): H.tube([off_(.0035)(s*(.10+.10*k),ze-.082-.006*k+.028*(v-.5)) for v in(0,.5,1)],.0040,DARK,wh,5,False)
            # the horn: out from the temple, back, then up
            p=skin(s*1.30,zb+.012,.004); T=np.linspace(0,1,16); C=[p+X*s*(.082*math.sin(min(t*1.9,1.571)))+Y*(.012+.110*t-.030*math.sin(t*3.1))+Z*(.018*math.sin(t*3.0)+.170*t**2.1) for t in T]
            horn(H,C,[(.0245*(1-t)**.62+.0009)*(1+.07*math.cos(t*46)) for t in T],GOLD,wh,10); H.tube([skin(s*1.30,zb+.012,.012)+X*s*.010+(Y*math.cos(q)+Z*math.sin(q))*.025 for q in np.linspace(0,2*np.pi,14,endpoint=False)],.0062,PLATE,wh,6)
            for i,L in((3,.046),(6,.040),(9,.030)): crystal(H,C[i],Z*.9+X*s*.5,.0080,L,wh,GOLD,5)
        M=mid(9,.62,.55,0)
        for i,p in enumerate(M): n=unit((p-C1)*np.array([0,1,1])); crystal(H,p,n+Y*.55,.0125-.0006*i,(.062,.080,.090,.088,.080,.070,.058,.046,.036)[i],wh,GOLD,5)
        ribbon(H,mid(24,.30,.02,0),lambda p:C1,.026,.007,PLATE,wh)
    else:
        vis=lambda a,z:skin(a,z,.006,.0)-Y*(.022*bump(a,.17)*step((z-(ze-.075))/.03)*step((ze+.030-z)/.05)+.012*bump(a,.45)*bump(z-(zlo+.010),.03)); bot=lambda a:zlo-.026*vee(a,.75)
        H.plate(lambda u,v:skin(lerp(1.20,2*math.pi-1.20,u),lerp(zlo+.002,zb+.004,v),.001),wh,26,5,PLATE,GOLD,rim=.010,lift=.004,thick=.006,solid=True)
        H.plate(lambda u,v:(lambda a:vis(a,lerp(bot(a),zb+.010+.022*vee(a,.5),v)))(lerp(-1.24,1.24,u)),wh,40,18,GOLD,GOLD,rim=.009,lift=.003,thick=.006,solid=True)
        off_=lambda g:(lambda a,z:(lambda p:p+unit(p-base(p))*g)(vis(a,z))); slit_eyes(off_(.0035),.50,.020,.030,DARK)
        for s in(1,-1):
            H.tube([off_(.004)(s*lerp(.10,.82,t),ze+.018+.016*math.sin(t*2.4)+.010*t) for t in np.linspace(0,1,12)],.0065,GOLD,wh,7,False)
            H.tube([off_(.003)(s*lerp(.14,.68,t),ze-.016-.004*math.sin(t*3.1)) for t in np.linspace(0,1,10)],.0032,GOLD,wh,6,False)
        H.grid([[off_(.0035)(lerp(-.27,.27,u),ze-.098+(v-.5)*.011*math.sin(math.pi*u)**.5-.006*(2*u-1)**2) for u in np.linspace(0,1,11)] for v in(0,.5,1)],DARK,wh)
        ribbon(H,[skin(a,zb+.014+.022*vee(a,.5),.006,.0) for a in np.linspace(-1.6,1.6,30)],base,.016,.007,PLATE,wh); p=skin(0,zb+.040,.012,.0); disc(H,p,-Y+Z*.3,[(.018,-.008,GOLD),(.018,.003,GOLD),(.012,.006,GLOW),(.001,.010,GLOW)],wh,12,lambda t:.8+.45*abs(math.cos(t)))
        M=mid(14,.42,.10,0); ribbon(H,mid(24,.30,.02,0),lambda p:C1,.030,.007,GOLD,wh)
        for i,p in enumerate(M):
            n=unit((p-C1)*np.array([0,1,1])); L=.075+.060*math.sin(math.pi*(i+1.5)/16)
            flame(H,p,n+Y*.25,Y+Z*.35,L,.0150,GLOW,wh,.45)
            for x in(1,-1): q=p+X*x*.008+Y*.006; flame(H,q,n+X*x*.38+Y*.25,Y+Z*.3,L*.62,.0110,GOLD if i%2 else GLOW,wh,.4)
    H.grid([[ell(a,g,g,z) for a in B.A[::3]] for z,g in((zc+.010,.016),(zc+.04,.016),(zlo+.012,.012),(zlo+.03,.004))],DARK,lambda p:{'PT_Neck':.7,'PT_Head':.3} if p[2]<zlo else wh,True)
if __name__=='__main__':
    A_=sys.argv[4:]
    for k in[x for x in A_ if x not in('Male','Female')] or['gravelink','ironlash','riftscale','pyreborn','blackscale']:
        os.makedirs(f'{OUT}/{k}',exist_ok=True)
        for s in[x for x in A_ if x in('Male','Female')] or['Male','Female']: run(s,k)
