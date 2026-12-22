"""Models the Deepstone set (crypt section 3, the Broken Deep, warrior) after Nick's Deepdelver concept: dark leather
and bronzed iron with thorned brass edges, a horned open helm, a studded mantle and hanging leather strips.
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_deepstone.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/deepstone"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
IRON,STUD,BRASS,HORN,BROWN,DARK,BLACK='metal2','metal3','metal1','cloth1','leather1','leather2','leather3'
bump=lambda x,w: math.exp(-(x/w)**2)
lerp=lambda a,b,t:a+(b-a)*t
step=lambda x:(lambda t:t*t*(3-2*t))(min(max(x,0.),1.))
def wrap(a): return(a+math.pi)%(2*math.pi)-math.pi
def horn(sh,P,R,col,w,seg=10,flat=1.):
    """a tapering, curving horn along P with radii R"""
    P=np.asarray(P,float); T=np.gradient(P,axis=0); n=unit(np.cross(T[0],[.31,.52,.79])); G=[]
    for p,t,r in zip(P,T,R): t=unit(t); a=unit(n-t*(n@t)); n=a; b=np.cross(t,a); G.append([p+a*r*math.cos(q)+b*r*flat*math.sin(q) for q in np.linspace(0,2*np.pi,seg,endpoint=False)])
    sh.grid(G,col,w,True); sh.cap(G[-1],col,w)
def hook(sh,c,d,up,r,L,col,w,seg=7):
    """a short thorn that bends towards up"""
    d=unit(d); up=unit(up); t=np.linspace(0,1,6); horn(sh,[c-d*.005+d*L*x*(1-.25*x)+up*L*.55*x*x for x in t],[r*(1-x)**.8+.0008 for x in t],col,w,seg)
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
def ribbon(sh,P,ref,w,t,col,wt,closed=False):
    P=np.asarray(P); T=np.gradient(P,axis=0) if not closed else np.roll(P,-1,0)-np.roll(P,1,0); U=[];Sd=[]
    for p,q in zip(P,T): q=unit(q); u=unit(p-ref(p)); u=unit(u-q*(u@q)); U.append(u); Sd.append(np.cross(u,q))
    sh.sweep(P,Sd,U,strap(w,t),col,wt,closed)
def boss(sh,p,n,r,wt):
    n=unit(n); a=unit(np.cross(n,[.3,.5,.8])); b=np.cross(n,a); sh.tube([p+n*.002+(a*math.cos(t)+b*math.sin(t))*r for t in np.linspace(0,2*np.pi,14,endpoint=False)],r*.24,BRASS,wt,5); sh.stud(p,n,r*.72,STUD,wt,.75,9)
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
    # ---- jerkin: black front between brown sides, thorned brass along the joins, and a seam down the middle
    sh.sign=axis; tor=lambda a,z,g:B.torso(a,z,.012+g,False); nA=len(B.A)
    G=[[tor(a,z,0) for a in B.A] for z in np.linspace(.80,zsh+.03,26)]
    hem=np.array(G[0]); sh.grid([hem*np.array([.95,1,1])+np.array([0,0,.012]),hem],BLACK,wM,True)
    sh.grid(G,lambda i,j:BLACK if i<5 else (BLACK if j<8 or j>=nA-8 else BROWN if j<26 or j>=nA-26 else DARK),wM,True)
    a0=8*2*math.pi/nA
    for s in(1,-1):
        thorns(sh,tor,lambda t:(s*(a0+.05),lerp(1.02,zsh-.075,t)),lambda t:(-s*7.,0),6,.010,.040,BRASS,wT,g=.008,seed=s)
        thorns(sh,tor,lambda t:(s*(math.pi-.95),lerp(1.02,zsh-.075,t)),lambda t:(s*7.,0),5,.009,.030,BRASS,wT,g=.008,seed=2+s)
    for a in(0,): ribbon(sh,[tor(a,z,.004) for z in np.linspace(1.02,zsh-.07,12)],axis,.011,.005,BRASS,wT)
    # ---- mantle: a studded collar plate over chest, back and shoulders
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
        zb=zsh-.118+.10*step((abs(math.sin(a))-.72)/.25)+.050*bk(a)*(abs(math.sin(a))<.9)*step((.95-abs(math.sin(a)))/.25); pts=[mp(a,e,.018) for e in es]; lo.append(next((e for e,p in zip(es,pts) if p[2]>=zb),0.)); nx=1/math.sqrt((math.sin(a)/(nr[0]+.030))**2+(math.cos(a)/(nr[1]+.030))**2)
        hi.append(next((e for e,p in zip(es,pts) if e>.3 and (p[2]>zc-.004 or math.hypot(p[0],p[1]-C0[1])<nx)),es[-1]))
    lo,hi=smooth(lo,4),smooth(np.maximum(hi,smooth(hi,30)),12); at=lambda T,a:np.interp(a%(2*np.pi),B.A,T,period=2*np.pi)
    man=lambda a,v,g:mp(a,lerp(at(lo,a),at(hi,a),v),.017-.005*bk(a)+.004*(1-v)+g)
    def wS(p): k=.55*step((abs(p[0])-.07)/.09); q='Left' if p[0]>0 else 'Right'; return{'PT_Spine3':1-k,f'PT_{q}Shoulder':k}
    sh.sign=lambda p:C0; sh.plate(lambda u,v:man(u*2*math.pi,v,0),wS,60,9,DARK,BRASS,rim=.012,lift=.005,closed=True)
    for a in(.66,-.66,math.pi-.66,math.pi+.66): ribbon(sh,[man(a,v,.001) for v in np.linspace(.03,.95,12)],lambda p:C0,.017,.006,BRASS,wS)
    ribbon(sh,[man(0,v,.001) for v in np.linspace(.06,.95,9)],lambda p:C0,.010,.004,BROWN,wS)
    for a in(.27,-.27,1.02,-1.02): p=man(a,.27,.002); boss(sh,p,p-C0,.0165,wS)
    for a in(.3,-.3,.95,-.95): p=man(math.pi+a,.22,.001); sh.stud(p,p-C0,.009,STUD,wS)
    ell=lambda a,g,z:np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+g),z]); sh.sign=lambda p: np.array([nc[0],nc[1],p[2]])
    sh.plate(lambda u,v:ell(u*2*math.pi,lerp(.024,.022,v),lerp(zc-.030,zc+.042,v)),lambda p:{'PT_Neck':.5,'PT_Spine3':.5},28,2,BROWN,BRASS,rim=.008,closed=True,only='top')
    # ---- baldric over one shoulder
    sh.sign=axis; way=[(-.55,zsh-.10),(-.10,1.285),(.45,1.20),(.95,1.115),(1.45,1.062),(2.0,1.075),(2.6,1.16),(3.15,1.25),(3.65,zsh-.10)]; t_=np.linspace(0,len(way)-1,40); wa=smooth(np.interp(t_,range(len(way)),[q[0] for q in way]),4,False); wz=smooth(np.interp(t_,range(len(way)),[q[1] for q in way]),4,False)
    bp=[B.torso(a,z,.002+.023*min(step(i/7),step((39-i)/22))) for i,(a,z) in enumerate(zip(wa,wz))]; ribbon(sh,bp,axis,.036,.006,BROWN,wT); p=bp[11]; u=unit(p-axis(p)); t=unit(bp[12]-bp[10]); sh.buckle(p+u*.009,t,np.cross(u,t),u,.034,.046,.0036,BRASS,wT(p))
    for i in(5,17,20,28,33): q=bp[i]; sh.stud(q+unit(q-axis(q))*.005,q-axis(q),.005,STUD,wT(q),.6,7)
    # ---- two belts, buckle, pouches
    off=lambda a:.032-.019*bk(a)
    def hoop(z,w,t,col,o=0.): P=[B.torso(a,z,off(a)+o*(1-bk(a))) for a in B.A]; ribbon(sh,P,axis,w,t,col,wB,True); return P
    b2=hoop(.955,.050,.008,DARK,.006); b1=hoop(1.012,.042,.010,BROWN)
    for i in range(3,nA,6):
        if bk(B.A[i])>.6: continue   # a cloak lies here
        p=b2[i]; u=unit(p-axis(p)); t=unit(np.cross(Z,u)); R_=[[p+u*(.006+d)+t*x*.013*k+Z*y*.013*k for x,y in((-1,-1),(1,-1),(1,1),(-1,1))] for d,k in((0,1.),(.004,1.),(.008,.45))]; sh.grid(R_,STUD if i%12==3 else BRASS,wB,True); sh.cap(R_[-1],STUD if i%12==3 else BRASS,wB)
    for i in range(6,nA-4,6): p=b1[i]; sh.stud(p+unit(p-axis(p))*.009,p-axis(p),.0055,BRASS,wB,.6,7)
    p=b1[0]; sh.buckle(p-Y*.014,X,Z,-Y,.050,.062,.0055,BRASS,wB)
    def pouch(a,w,h,d,z):
        c=B.torso(a,z,off(a)+.014); u=unit(c-axis(c)); t=unit(np.cross(Z,u)); wt=legs(.5+.5*np.sign(math.sin(a)),.25)(c)
        ring=lambda y,k,o:[c+t*math.copysign(abs(math.cos(q))**.5,math.cos(q))*w/2*k+u*(d/2+math.copysign(abs(math.sin(q))**.5,math.sin(q))*d/2*o)+Z*y for q in np.linspace(0,2*np.pi,20,endpoint=False)]
        G=[ring(y,k,o) for y,k,o in((-h/2,.80,.7),(-h/2+.006,.95,.95),(-h*.2,1.05,1.1),(h*.25,.98,1.),(h/2-.004,.95,.95),(h/2,.85,.8))]; sh.grid(G,BROWN,wt,True); sh.cap(G[0],BROWN,wt); sh.cap(G[-1],BROWN,wt)
        F=[ring(y,k,o) for y,k,o in((h*.12,1.10,1.18),(h*.16,1.12,1.22),(h/2+.002,1.05,1.08),(h/2+.006,.9,.85))]; sh.grid(F,DARK,wt,True); sh.cap(F[-1],DARK,wt); sh.stud(c+u*d*1.09+Z*h*.17,u,.007,BRASS,wt)
    pouch(-1.32,.068,.075,.036,.948); pouch(-1.85,.052,.062,.030,.950); pouch(1.45,.060,.070,.034,.950)
    # ---- hanging leather strips; they follow the thighs closely, or the thighs swallow them
    swing=lambda q,back:legs(q,.80) if back>.5 else (lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(.94*step((.965-p[2])/.10)))
    n=18
    for i in range(n):
        a=(i+.5)*2*math.pi/n; s=math.sin(a); q=.5+.5*math.tanh(s*2.2); back=bk(a); half=.128; L=.765+.012*math.sin(i*2.7)
        def f(u,v,a=a,half=half,L=L,back=back):
            x=lerp(-1,1,u); z=lerp(L-.010*(1-x*x),.945,v); q=B.torso(a+x*half,max(z,.80),lerp(.030+.008*(1-v),.012+.010*(1-v),back)); return q+np.array([0,0,min(z-.80,0)])
        sh.plate(f,swing(q,back),2,6,DARK if i%2 else BROWN,DARK if i%2 else BROWN,rim=.005,lift=.002,thick=.004,solid=True)
        p=np.array(f(.5,.10)); sh.stud(p,p-axis(p),.0065,BRASS,swing(q,back)(p),.5,7)
    for s,Sd in((1,'Left'),(-1,'Right')):
        # ---- shoulders: two lapped plates with thorns, then two leather bands down the arm
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.018,0,-.018]); sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.74)**2-(min(u,0)*.50)**2,.05)); q=.112*r+g+.006*bump(ph,.22); return cx+np.array([s*u*.140,math.sin(ph)*q*1.02,math.cos(ph)*q*1.05+.004])
        for u0,u1,g,sp,col in((.38,1.02,.003,86,DARK),(-.34,.58,.014,96,IRON)):
            sh.plate(lambda u,v,u0=u0,u1=u1,g=g,sp=sp:cop(lerp(u0,u1+.12*bump(2*u-1,.35)-.06,v),math.radians(lerp(-sp,sp,u)),g+.004*v),wt,16,5,col,BRASS,rim=.012,lift=.004,solid=True)
        for u,ph,g,LL in((.02,-34,.019,.052),(.02,34,.019,.052),(.30,0,.026,.075)): p=cop(u,math.radians(ph),g); hook(sh,p,p-cx+np.array([s*.05,0,0]),[-s*.35,0,1.],.0135,LL,HORN,wt)
        for ph in(-68,-15,15,68): p=cop(.42,math.radians(ph),.018); sh.stud(p,p-cx,.006,STUD,wt)
        f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; La=f_-A_; ua=B.limb('cloth_00_body',A_,La,.05,1.0,12,28,Z,-Y); wa_={f'PT_{Sd}Arm':1.}; sh.sign=lambda p,A_=A_,La=La: A_+La*((p-A_)@La/(La@La))
        for v0,v1,g in((.58,.88,.007),(.34,.68,.015)):
            sh.plate(lambda u,v,v0=v0,v1=v1,g=g:(lambda t:ua(t,lerp(v0,v1+.035*bump(wrap(t),.5),v),g+.005*v))(u*2*math.pi),wa_,24,2,BROWN,BRASS,rim=.010,closed=True,only='top')
        # ---- bracer: dark leather, flared brass ends, a rib and a row of hooks
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,.05,.95,12,32,Z,-Y); b.sign=lambda p,f_=f_,L=L: f_+L*((p-f_)@L/(L@L))
        b.plate(lambda u,v:fn(u*2*math.pi,lerp(.17,.88,v),.012+.006*(1-v)),wb,30,6,DARK,DARK,rim=.006,closed=True)
        for v0,v1,g0,g1 in((.13,.25,.030,.019),(.80,.91,.016,.024)): b.plate(lambda u,v,v0=v0,v1=v1,g0=g0,g1=g1:fn(u*2*math.pi,lerp(v0,v1,v),lerp(g0,g1,v)),wb,30,2,BRASS,BRASS,rim=.006,closed=True)
        for t in(-.62,.62): ribbon(b,[fn(t,q,.0165-.003*q) for q in np.linspace(.24,.82,8)],b.sign,.011,.005,BRASS,wb)
        for q,k in((.33,1.),(.50,.9),(.67,.8)): p=fn(0,q,.017); hook(b,p,p-b.sign(p),-unit(L),.0125*k,.050*k,HORN,wb)
        for q in(.42,.60):
            P=[fn(t,q,.015) for t in np.linspace(math.radians(52),math.radians(308),18)]; ribbon(b,P,b.sign,.020,.005,BROWN,wb); u=unit(P[5]-b.sign(P[5])); b.buckle(P[5]+u*.007,unit(P[6]-P[4]),unit(L),u,.024,.026,.0028,BRASS,wb)
        # ---- glove: short cuff and a brass line over the hand
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:gn(u*2*math.pi,lerp(-.045,.014,v),.010+.010*(1-v)),wc,24,2,BROWN,BRASS,rim=.008,closed=True)
        g_.plate(lambda u,v:gn(math.radians(lerp(-62,62,u)),lerp(.004,.080-.022*abs(2*u-1)**1.5,v),.0065),wh_,10,3,DARK,BRASS,rim=.006,lift=.0025,thick=.004)
        for t in(-.5,0,.5): p=gn(t,.058-.012*abs(t),.010); g_.stud(p,p-g_.sign(p),.005,STUD,wh_,.8,7)
        # ---- legs: pointed leather over the thigh, wrapped knees
        l=S['legs']; K=J[Sd+'Leg']; LG=B.base['cloth_00_legs']['co']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}
        T0,T1,Tm=math.radians(-66),math.radians(140),math.radians(18)
        zlow=lambda t: kz+.052+.115*(abs(t-Tm)/((T1-Tm) if t>Tm else (Tm-T0)))**1.15
        flare=lambda t,z:.011+.022*step((.80-z)/.22)*bump(t-Tm,1.2)
        th=lambda t,z,g:lf(t,F(z),flare(t,z)+g)
        l.plate(lambda u,v:(lambda t:th(t,lerp(zlow(t),.815,v),0))(lerp(T0,T1,u)),wu,20,7,BROWN,BRASS,rim=.011,lift=.0035,thick=.005,solid=True)
        for t0,t1,k in((T0+.04,Tm,4),(Tm,T1-.04,5)): thorns(l,th,lambda t,t0=t0,t1=t1:(lerp(t0,t1,t),zlow(lerp(t0,t1,t))+.003),lambda t:(0,1.),k,.010,.034,BRASS,wu,seed=t0)
        ribbon(l,[lf(t,F(kz+.13),.005) for t in np.linspace(T1-.1,2*math.pi+T0+.1,14)],l.sign,.022,.006,DARK,wu)
        for i,(z,t_,w_) in enumerate(((kz+.044,.08,.038),(kz+.014,-.10,.038),(kz-.018,.10,.038),(kz-.048,-.06,.034))):
            m=.5+.5*math.tanh((z-kz)/.03); P=[lf(t,F(z+t_*.12*math.sin(t)),.0075) for t in np.linspace(0,2*np.pi,26,endpoint=False)]; ribbon(l,P,l.sign,w_,.0055,BROWN if i%2 else DARK,{f'PT_{Sd}UpLeg':m,f'PT_{Sd}Leg':1-m},True)
        # ---- greave: iron shield with a broad thorned brass border over a leather boot
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots'); ft=J[Sd+'Foot']
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2])
        bo.plate(lambda u,v:shin(u*2*math.pi,lerp(.125,kz-.080,v),.010),wd,28,6,DARK,BROWN,rim=.012,closed=True,only='top')
        half=1.12; zt_=lambda x:kz-.022-.030*(1-abs(x))**1.2+.012*bump(x,.25); zb_=lambda x:.128+.052*abs(x)**1.1; gs=lambda x,z,g:shin(x*half*lerp(.80,1.0,step((z-.15)/.25)),z,.017+.009*bump(x,.22)+g)
        bo.plate(lambda u,v:(lambda x:gs(x,lerp(zb_(x),zt_(x),v),0))(lerp(-1,1,u)),wd,14,7,IRON,BRASS,rim=.013,lift=.004,solid=True)
        thorns(bo,gs,lambda t:(lerp(-.88,.88,t),zt_(lerp(-.88,.88,t))-.004),lambda t:(0,-1.),6,.018,.052,BRASS,wd,seed=1); thorns(bo,gs,lambda t:(lerp(.80,-.80,t),zb_(lerp(.80,-.80,t))+.004),lambda t:(0,1.),5,.018,.046,BRASS,wd,seed=2)
        for z in(.20,.33):
            P=[shin(t,z,.013) for t in np.linspace(1.05,2*math.pi-1.05,16)]; ribbon(bo,P,bo.sign,.020,.006,BROWN,wd); u=unit(P[4]-bo.sign(P[4])); bo.buckle(P[4]+u*.008,unit(P[5]-P[3]),Z,u,.026,.026,.003,BRASS,wd)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); bo.sign=lambda p: np.array([ot[0],p[1],.02])
        def toe(t,y,g): q=fl(t,min(max(y,0),Lf),.007+g); return np.array([q[0],q[1],max(q[2],.012)])
        bo.plate(lambda u,v:(lambda t:toe(t,lerp(Lf*(.40+.22*abs(2*u-1)**1.3),Lf*.93,v),.003*bump(t,.25)))(math.radians(lerp(-84,84,u))),wo,14,4,IRON,BRASS,rim=.008,lift=.003,thick=.004,solid=True)
        ribbon(bo,[toe(t,Lf*.16,.002) for t in np.linspace(-1.4,1.4,14)],bo.sign,.018,.005,BROWN,wo)
    # ---- helm: ribbed dome with a studded comb, brow band, nose guard, cheeks and a flared neck
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.021,.021,0]); zt=head[:,2].max()+.022; ze=J['Head'][2]+.098; zb=ze+.036; hz=zt-zb
    C1=np.array([c[0],c[1],zb]); H.sign=lambda p: np.array([c[0],c[1],min(p[2],zb)])
    def dome(a,h,g):   # h: 0 at the brow, 1 on top
        q=h*math.pi/2; r=math.cos(q)**.72; z=math.sin(q)**.95; rib=.0035*abs(math.cos(a*4))**6*min(1,(1-h)*4)
        x,y=math.sin(a),-math.cos(a); return np.array([c[0]+x*((hr[0]+g+rib)*r),c[1]+y*((hr[1]+g+rib)*r),zb+z*(hz+g)])
    H.grid([[dome(a,h,0) for a in B.A] for h in np.linspace(0,.985,13)],IRON,wh,True)
    H.plate(lambda u,v:(lambda a:dome(a,lerp(-.02,.16,v)if v>.1 else lerp(-.02,.16,v),.004))(u*2*math.pi),wh,48,1,IRON,BRASS,rim=.008,lift=.004,closed=True)
    arc=[dome(0,h,.003) for h in np.linspace(.13,.97,12)]+[dome(math.pi,h,.003) for h in np.linspace(.97,.13,12)]; ribbon(H,arc,lambda p:C1,.036,.008,BRASS,wh); ribbon(H,[p+unit(p-C1)*.006 for p in arc],lambda p:C1,.022,.006,IRON,wh)
    for i in(2,5,8,11,15,18,21): p=arc[i]; H.stud(p+unit(p-C1)*.011,p-C1,.0072,BRASS,wh,.8,8)
    zlo=J['Head'][2]-.022
    edge=lambda z:.40+.44*(step((z-(ze-.040))/.022)-.0*z)-.10*step((zlo+.02-z)/.03)
    def side(u,v,s=1):
        z0=zlo+.030*step((u-.30)/.30); z=lerp(z0,zb+.006,v); a=lerp(edge(z),math.pi,u); fl_=.040*(1-v)**2.2*step((u-.42)/.3); x,y=math.sin(a),-math.cos(a); k=lerp(.93,1.,step(v*1.6)); return np.array([c[0]+s*x*((hr[0]+.001)*k+fl_),c[1]+y*((hr[1]+.001)*k+fl_),z])
    for s in(1,-1):
        H.sign=lambda p: np.array([c[0],c[1],p[2]]); H.plate(lambda u,v,s=s:side(u,v,s),wh,24,12,IRON,BRASS,rim=.009,lift=.004,thick=.005,solid=True)
        for u,v in((.16,.20),(.42,.62),(.72,.62)): p=side(u,v,s); H.stud(p,p-H.sign(p),.006,STUD,wh)
        p=dome(s*1.42,.24,0); n=unit(p-C1-Z*.03); t=np.linspace(0,1,12)
        path=[p-n*.012+X*s*(.040*q+.085*q**2.1)+Z*.098*math.sin(q*1.45)*(.35+.65*q)-Y*(.010*q+.022*q*q) for q in t]; path=path
        horn(H,path,[.029*(1-q)**.60+.0015+.0012*math.sin(q*38)*(1-q) for q in t],HORN,wh,12)
        a=unit(np.cross(n,Y)); b_=np.cross(n,a); H.tube([p+n*.003+(a*math.cos(q)+b_*math.sin(q))*.029 for q in np.linspace(0,2*np.pi,18,endpoint=False)],.007,BRASS,wh,6)
    fy=lambda z:min(head[(abs(head[:,2]-z)<.012)&(abs(head[:,0]-c[0])<.02)][:,1].min()-.007,c[1]-hr[1]+.004)
    zz=np.linspace(ze-.036,zb+.012,8); yy=smooth([fy(z) for z in zz],2,False); H.sign=lambda p:np.array([c[0],c[1],p[2]])
    H.plate(lambda u,v:np.array([c[0]+lerp(-1,1,u)*lerp(.017,.012,v),np.interp(lerp(zz[0],zz[-1],v),zz,yy)-.010+.010*abs(2*u-1)**1.5,lerp(zz[0]-.006*(1-abs(2*u-1)),zz[-1],v)]),wh,6,6,IRON,BRASS,rim=.0055,lift=.0025,thick=.005,solid=True)
    # ---- what the body lends
    LJ=J['LeftLeg'][2]; LC=B.base['cloth_00_legs']['co']
    def cen_y(p): m=LC[(abs(LC[:,2]-p[2])<.03)&(LC[:,0]*p[0]>0)]; return(m[:,1].min()+m[:,1].max())/2
    B.lend(S['legs'],'cloth_00_legs',BLACK,lambda p:p+np.array([0,.018*np.clip((cen_y(p)-p[1])/.03,0,1),0]) if LJ-.12<p[2]<.80 else p,lambda p:p[2]>LJ-.13)
    B.lend(S['boots'],'cloth_00_boots',DARK,None,lambda p:p[2]<.150); B.lend(S['gloves'],'cloth_00_gauntlets',DARK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.030)
    B.lend(S['body'],'cloth_00_body',DARK,None,lambda p:abs(p[0])>xsh-.03)
    B.write(S,UV,f'{OUT}/deepstone_{sex.lower()}_{{}}.glb')
for s in(sys.argv[4:] or['Male','Female']): run(s)
