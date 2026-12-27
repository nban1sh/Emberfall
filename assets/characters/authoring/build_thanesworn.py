"""Models the Thanesworn set (crypt section 1, the Barrow, warrior): an old war chief's burial gear. A coat of small
laced iron plates over mail and a blue tunic, a wolf fur collar pinned with two bronze brooches, round shoulder plates, strips
of iron strapped to the arms and shins, and a ridged helm with a boar on its crest. First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_thanesworn.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/thanesworn
  python3 assets/characters/authoring/stiff_plates.py assets/characters/thanesworn/*.glb"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
IRON,OLD,BRONZE,BLUE,LINEN,FUR,HIDE,DARK,BLACK='metal2','metal3','metal1','cloth2','cloth1','cloth3','leather1','leather2','leather3'
RING=.0125
def run(sex):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']); J=B.J; S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    wT=B.near('cloth_00_body'); sh=S['body']; zsh=J['LeftArm'][2]; xsh=abs(J['LeftArm'][0]); axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2; zc=max(zsh+.075,nk[:,2].min()+.03)
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18); hips=B.ring('cloth_00_body',1.0); wC,wL,wB=(B.ring('cloth_00_body',z) for z in(1.27,1.09,1.0)); ell=lambda a,g,h,z: np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+h),z])
    def wM(p):   # the mail skirt hangs between both legs
        if p[2]>1.08: return wT(p)
        if p[2]>1.0: k=(p[2]-1.0)/.08; a=wT(p); m={b:a.get(b,0)*k+hips.get(b,0)*(1-k) for b in{**a,**hips}}; m=dict(sorted(m.items(),key=lambda t:-t[1])[:4]); q=sum(m.values()); return{b:x/q for b,x in m.items()}
        k=.80*np.clip((1.0-p[2])/.23,0,1); q=.5+.5*math.tanh(p[0]/.09); return{'PT_Hips':1-k,'PT_LeftUpLeg':k*q,'PT_RightUpLeg':k*(1-q)}
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.99-p[2])/.20,0,1)**.8))
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.99-p[2])/.20,0,1)**.8))
    # ---- a blue tunic that shows under the mail, and the mail over it, cut in points
    flare=lambda z:.014*max(0,(.93-z)/.17)
    def coat(a,z,g):
        if z>=.80: return B.torso(a,z,g+flare(z),False)
        q=B.torso(a,.80,g+flare(z)+.10*(.80-z)*(1-.8*bk(a))+.014*(.80-z)/.1*math.cos(10*a)*(1-bk(a)),False); return np.array([q[0],q[1],z])
    AA=B.A[::2]; dag=lambda a:.030*abs(((a*9/(2*np.pi)+.5)%1)*2-1)
    sh.grid([[coat(a,lerp(.700,.96,v),.0015) for a in AA] for v in np.linspace(0,1,8)],lambda i,j:LINEN if i<1 else BLUE,wM,True); sh.grid([[coat(a,lerp(.700,.92,v),-.004) for a in AA] for v in(0,.5,1.)],BLACK,wM,True)
    G=[[coat(a,lerp(.775+dag(a),.99,v),.008) for a in AA] for v in np.linspace(0,1,9)]+[[B.torso(a,z,.006,False) for a in AA] for z in np.linspace(1.02,zsh+.02,14)]
    last=np.array(G[-1]); ct=np.array([ell(a,.012,.012,zc+.012) for a in AA])
    for f in(.25,.5,.75,1.): q=last*(1-f)+ct*f; q[:,2]=last[:,2]+(ct[:,2]-last[:,2])*f**1.4; G.append(q)
    sh.grid(G,OLD,wM,True,mail=(80,1/RING))
    # ---- the coat of plates: rows of small upright plates, each row laced over the one above
    sh.sign=axis; on=lambda a,z,g:B.torso(a,z,g-.008*bk(a)); rows=7; z0,z1=1.045,zsh-.045; hgt=(z1-z0)/rows*1.42; n=30
    def top(a): x=abs(wrap(a)); x=math.pi-x if x>math.pi/2 else x; return zsh-.028-.085/(1+math.exp(-(x-1.05)/.09))
    for k in range(rows):
        zt=z1-(z1-z0)*k/(rows-1)*.985+.012; w_=wC if zt>1.18 else wL
        for i in range(n):
            a=2*np.pi*(i+.5)/n
            if zt>top(a)+.012: continue
            r=max(np.linalg.norm(on(a,zt,.02)-axis(on(a,zt,.02))),.08); hw=math.pi*2/n*.54
            def plate_(x,y,g,a=a,zt=zt,hw=hw): return on(a+x*hw,zt-y*hgt,.013+.0045*(rows-k)/rows+.006*y+g)
            rnd_=[(0,.6),(.06,.95),(.82,1.),(1.,.55)]
            sh.grid([[plate_(x*wd,y,.0042*(1-x*x)+(0 if 0<y<1 else -.003)) for x in(-1,-.4,.4,1)] for y,wd in rnd_],IRON if (i*5+k*3)%7 else OLD,w_)
            if (i+k)%2: p=plate_(0,.70,.004); sh.stud(p,p-axis(p),.0034,BRONZE,w_,.6,5)
    for k in(0,3): ribbon(sh,[on(a,lerp(z1,z0,k/(rows-1))+.012,.024) for a in B.A if True],axis,.012,.004,HIDE,wC if k<4 else wL,True) if k else None
    # ---- belt: broad leather, bronze mounts, a round buckle, a hanging end
    zb=1.005; off=lambda a:.034-.022*bk(a); P=[B.torso(a,zb,off(a)) for a in B.A]; un=[unit(p-axis(p)) for p in P]; ribbon(sh,P,axis,.058,.009,HIDE,wB,True)
    for e in(-1,1): ribbon(sh,[p+Z*e*.025+u*.004 for p,u in zip(P,un)],axis,.007,.008,DARK,wB,True)
    for i in range(6,68,6):
        if abs(i-36)>8: slab(sh,P[i]+un[i]*.007,un[i],Z,.012,.016,.005,BRONZE,wB,3.2,12)
    c=P[0]+un[0]*.008; disc(sh,c,-Y,[(.040,-.004,BRONZE),(.040,.006,BRONZE),(.035,.011,BRONZE),(.029,.010,BRONZE),(.026,.005,DARK),(.013,.005,DARK),(.011,.012,BRONZE),(.002,.014,BRONZE)],wB,24)
    def wG(p): return legs(.5+.22*float(np.clip(p[0]/.078,-1,1)),.92)(p)
    def flap(u,v):
        x=lerp(-1,1,u); z=lerp(.640+.050*(1-abs(x))**1.*-1+.05,.975,v); w=lerp(.078,.062,v); e=B.torso(x*w/.17,max(z,.90),.030); y0=B.torso(0,.93,.050)[1]
        return np.array([x*w,lerp(y0,e[1],np.clip((z-.90)/.05,0,1))-.010*(1-v)-.006*bump(x,.25)+.010*x*x,z])
    sh.sign=lambda p: np.array([p[0],B.C(.95),p[2]]); sh.plate(flap,wG,8,9,BLUE,LINEN,rim=.012,lift=.002,thick=.005,solid=True)
    p=np.array(flap(.5,.38)); 
    for L_,r_ in((.026,.0035),(.013,.003)): sh.tube([p-Y*.004+X*math.sin(t)*L_+Z*math.cos(t)*L_ for t in np.linspace(0,2*np.pi,20,endpoint=False)],r_,LINEN,wG(p),5)
    sh.sign=axis
    # ---- fur round the neck, and two brooches with a chain between them
    wn=lambda p:{'PT_Spine3':1.}; rs=np.random.RandomState(9)
    pelt(sh,lambda u,v:(lambda a:ell(a,lerp(.028,.104-.040*bk(a),v),lerp(.030,.092-.046*bk(a),v),lerp(zc+.016,zc-.066-.010*math.cos(a),v)))(u*2*math.pi),27,4,.056,.0135,(DARK,FUR,FUR,DARK),wn,lambda p:np.array([nc[0],nc[1],zc-.09]),rs,.42,True,lambda u:bk(u*2*math.pi))
    br=[]
    for s in(1,-1):
        p=on(s*.62,zsh-.070,.050); m=unit(unit(p-axis(p))+Z*.15); br.append((p,m)); disc(sh,p,m,[(.034,-.014,BRONZE),(.034,.005,BRONZE),(.030,.010,BRONZE),(.024,.008,BRONZE),(.022,.006,BLUE),(.013,.009,BLUE),(.011,.014,BRONZE),(.002,.017,BRONZE)],wC,20)
    (p,m),(q,o)=br; T=np.linspace(0,1,14); path=[]
    for t in T: z=lerp(p[2],q[2],t)-.030-.050*math.sin(math.pi*t); path.append(on(lerp(.62,-.62,t),z,.042))
    sh.chain(path,[unit(x-axis(x)) for x in path],.0095,.0150,.0095,.0019,BRONZE,wC)
    for s,Sd in((1,'Left'),(-1,'Right')):
        # ---- shoulders: a round cop with a bronze boss, and two plates below it
        A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; cx=A_+np.array([s*.022,0,-.020]); sh.sign=lambda p,cx=cx,s=s: cx+np.array([s*np.clip((p[0]-cx[0])*s,-.03,.07),0,0])
        def cop(u,ph,g):
            r=math.sqrt(max(1-(max(u,0)*.72)**2-(min(u,0)*.60)**2,.05)); q=.120*r+g; return cx+np.array([s*u*.138,math.sin(ph)*q*1.02,math.cos(ph)*q*1.05+.004])
        for u0,u1,g,sp,nv in((.70,1.20,.000,78,2),(.42,.98,.008,84,3),(-.34,.68,.019,96,6)):
            sh.plate(lambda u,v,u0=u0,u1=u1,g=g,sp=sp:cop(lerp(u0,u1+.09*(max(0,1-(2*u-1)**2)-.5),v),math.radians(lerp(-sp,sp,u)),g+.004*v),wt,18,nv,IRON if u0<.5 else OLD,BRONZE,rim=.012,lift=.004,solid=True)
        for ph in(-62,-31,31,62): p=cop(.52,math.radians(ph),.026); sh.stud(p,p-cx,.0065,BRONZE,wt)
        p=cop(.10,0,.018); n=unit(np.array([s*.42,0,.9])); disc(sh,p,n,[(.036,-.008,BRONZE),(.036,.006,BRONZE),(.031,.011,BRONZE),(.025,.009,OLD),(.014,.014,OLD),(.012,.020,BRONZE),(.002,.026,BRONZE)],wt,20)
        f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; La=f_-A_; ua=B.limb('cloth_00_body',A_,La,.05,1.12,13,28,Z,-Y)
        sh.grid([[ua(t,q-.03*abs(((t*6/(2*np.pi)+.5)%1)*2-1)*(q>.7),.006+.006*q) for t in np.linspace(0,2*np.pi,24,endpoint=False)] for q in np.linspace(.05,.74,8)],OLD,wT,True,mail=(34,1/RING))
        ribbon(sh,[ua(t,.93,.004) for t in np.linspace(0,2*np.pi,24,endpoint=False)],lambda p,A_=A_,La=La: A_+La*((p-A_)@La/(La@La)),.020,.004,LINEN,wT,True)
        # ---- bracer: iron strips on leather, held by three bands
        L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,-.02,.95,13,32,Z,-Y); b.sign=lambda p,f_=f_,L=L: f_+L*((p-f_)@L/(L@L)); fl_=lambda q:.010+.012*(1-q)**1.6
        b.plate(lambda u,v:(lambda t:fn(t,lerp(.20,.88,v),fl_(v)))(u*2*math.pi),wb,32,5,HIDE,DARK,rim=.010,lift=.003,closed=True)
        for i in range(9):
            t0=2*np.pi*i/9
            b.plate(lambda u,v,t0=t0:(lambda t,q:fn(t,q,fl_((q-.20)/.68)+.006+.004*(1-(2*u-1)**2)))(t0+(u-.5)*.46,lerp(.265,.83,v)),wb,2,2,IRON,IRON,rim=.004,lift=.001,thick=.005,solid=True)
        for q in(.33,.545,.76):
            R_=[fn(t,q,fl_((q-.20)/.68)+.0125) for t in np.linspace(0,2*np.pi,30,endpoint=False)]; ribbon(b,R_,b.sign,.017,.004,BRONZE if q==.545 else DARK,wb,True)
            if q!=.545: p=R_[24]; u=unit(p-b.sign(p)); b.buckle(p+u*.006,unit(R_[25]-R_[23]),unit(L),u,.020,.022,.0026,BRONZE,wb)
        # ---- gloves: a leather cuff and one iron plate over the hand
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}
        g_.plate(lambda u,v:(lambda t:h+X*s*lerp(-.066,.012,v)+(gn(t,-.02,0)-(h-X*s*.02))+unit(gn(t,-.02,0)-(h-X*s*.02))*(.011+.014*(1-v)**1.6))(u*2*math.pi),wc,26,3,HIDE,DARK,rim=.009,closed=True)
        for x0,x1,o_,pt in((.046,.088,.0065,.0),(.002,.062,.0095,.014)): g_.plate(lambda u,v,x0=x0,x1=x1,o_=o_,pt=pt:gn(math.radians(lerp(-66,66,u)),lerp(x0,x1-pt*abs(2*u-1),v),o_+.003*v),wh_,10,2,IRON,BRONZE if pt else OLD,rim=.006,lift=.0025,thick=.004)
        # ---- legs: a thigh guard of leather with iron strips, a round knee with a boss
        l=S['legs']; K=J[Sd+'Leg']; LG=B.base['cloth_00_legs']['co']
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]
        l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax)); kz=K[2]+.005; wu={f'PT_{Sd}UpLeg':1.}; wd={f'PT_{Sd}Leg':1.}; wk={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}
        l.plate(lambda u,v:(lambda t:lf(t,F(lerp(kz+.075,.800+.03*math.sin(t),v)),.010))(math.radians(lerp(-92,118,u))),wu,16,5,HIDE,DARK,rim=.010)
        for i in range(5):
            t0=math.radians(-62+i*37); l.plate(lambda u,v,t0=t0:lf(t0+(u-.5)*.42,F(lerp(kz+.095,.775+.02*math.sin(t0),v)),.016+.004*(1-(2*u-1)**2)),wu,2,3,IRON,IRON,rim=.004,lift=.001,thick=.005,solid=True)
        for z in(kz+.120,.745): P=[lf(t,F(z),.0215 if -1.6<wrap(t)<2.05 else .008) for t in np.linspace(0,2*np.pi,32,endpoint=False)]; ribbon(l,P,l.sign,.018,.004,DARK,wu,True)
        def knee(u,v): t=u*2*math.pi; r=1-.98*v; return lf(math.sin(t)*r*.95,F(kz+math.cos(t)*r*.072),.022+.026*(1-r*r))
        l.plate(knee,wk,26,4,IRON,BRONZE,rim=.012,lift=.004,closed=True,only='bottom',solid=True); p=lf(0,F(kz),.047); n=unit(p-l.sign(p)); disc(l,p,n,[(.020,-.006,BRONZE),(.020,.004,BRONZE),(.014,.008,BRONZE),(.002,.013,BRONZE)],wk,14)
        ribbon(l,[lf(t,F(kz-.004),.006) for t in np.linspace(1.1,2*math.pi-1.1,14)],l.sign,.026,.005,DARK,wk)
        # ---- shins: iron strips on leather with three straps and fur at the top, and a strapped boot
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots'); ft=J[Sd+'Foot']
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*s,4,.11); F2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,F2(z),g),gb(t,F2(z),g); c=o2+ax2*F2(z); k=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,k); return c+unit(p-c)*r
        bo.sign=lambda p: o2+ax2*F2(p[2]); zu=kz-.085
        bo.plate(lambda u,v:shin(u*2*math.pi,lerp(.128,zu,v),.009),wd,32,6,HIDE,DARK,rim=.010,closed=True)
        for i in range(7):
            t0=(i-3)*.47; bo.plate(lambda u,v,t0=t0:shin(t0+(u-.5)*.37,lerp(.140+.010*abs(t0),zu-.030,v),.0155+.0045*(1-(2*u-1)**2)),wd,2,4,IRON if i%2 else OLD,IRON,rim=.004,lift=.001,thick=.005,solid=True)
        for z in(.180,.262,.340): P=[shin(t,z,.0215 if abs(wrap(t))<1.65 else .013) for t in np.linspace(0,2*np.pi,32,endpoint=False)]; ribbon(bo,P,bo.sign,.017,.004,BRONZE if z==.262 else DARK,wd,True)
        rs2=np.random.RandomState(5); pelt(bo,lambda u,v:shin(u*2*math.pi,lerp(zu+.012,zu-.028,v),.014+.010*v),17,1,.040,.0115,(DARK,FUR,FUR),wd,bo.sign,rs2,.35,True)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16)
        for y in(.12,.42): ribbon(bo,[(lambda q:np.array([q[0],q[1],max(q[2],.010)]))(fl(math.radians(t),y*Lf,.005)) for t in np.linspace(-100,100,14)],lambda p:np.array([ot[0],p[1],.02]),.020,.005,DARK,wo)
        bo.sign=lambda p: np.array([ot[0],p[1],.02]); bo.plate(lambda u,v:(lambda q:np.array([q[0],q[1],max(q[2],.012)]))(fl(math.radians(lerp(-80,80,u)),min(lerp(.66,.965,v),.99)*Lf,.009+.004*v)),wo,12,2,IRON,BRONZE,rim=.008,lift=.003,thick=.004,only='bottom',edges='v')
    # ---- helm: iron panels between bronze ribs, bronze brows and nose guard, cheek plates, and a boar on the crest
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.022,.023,0]); zt=head[:,2].max()+.036; ze=J['Head'][2]+.098; zb=ze+.044; hz=zt-zb; zlo=J['Head'][2]-.010
    C1=np.array([c[0],c[1],zb]); H.sign=lambda p: np.array([c[0],c[1],min(p[2],zb)])
    def skin(a,z,g):
        t=min(max((z-zb)/hz,0),1); r=(1-t**1.75)**(1/1.9); dn=max(zb-z,0)/(zb-zlo); x,y=math.sin(a),-math.cos(a); k=1-.045*dn
        return np.array([c[0]+x*(hr[0]*k*r+g*max(r,.15)),c[1]+y*(hr[1]*k*r+g*max(r,.15)),z+g*t])
    dome=lambda a,q,g:skin(a,zb+hz*math.sin(q),g)
    H.grid([[skin(a,zb-.010+(hz+.010)*math.sin(q),0) for a in B.A[::2]] for q in np.linspace(0,1.555,12)],IRON,wh,True)
    for s in(1,-1):   # ribs over the ears, studded
        P=[dome(s*1.5708,q,.003) for q in np.linspace(.05,1.50,10)]; ribbon(H,P,lambda p:C1,.026,.006,BRONZE,wh)
        for i in range(1,9,2): H.stud(P[i]+unit(P[i]-C1)*.005,P[i]-C1,.0045,OLD,wh,.6,6)
    band=[skin(a,zb+.004,.004) for a in B.A[::2]]; ribbon(H,band,lambda p:np.array([c[0],c[1],p[2]]),.034,.006,BRONZE,wh,True)
    for i in range(0,36,3): p=band[i]; u=unit(p-np.array([c[0],c[1],p[2]])); H.stud(p+u*.005,u,.0045,OLD,wh,.6,6)
    for s in(1,-1):   # brows
        P=[skin(s*a,ze+.016+.020*math.sin(min((a-.05)/.75,1)*2.4)-.012*max(0,a-.62),.012) for a in np.linspace(.05,.92,10)]; horn(H,P,[.0085*(1-.55*t)+.002 for t in np.linspace(0,1,10)],BRONZE,wh,8)
        # cheek plates on a hinge
        def cheek(u,v,s=s): a=lerp(.62+.16*(1-v)**2*0+.10*math.sin(v*math.pi),1.62,u); return skin(s*a,lerp(zlo-.040+.050*abs(u-.35),ze+.010,v),.004+.004*math.sin(u*math.pi))
        H.plate(cheek,wh,8,6,IRON,BRONZE,rim=.0095,lift=.004,thick=.006,solid=True); p=np.array(cheek(.55,.50)); u=unit(p-H.sign(p)); disc(H,p,u,[(.016,-.004,BRONZE),(.016,.004,BRONZE),(.010,.007,BRONZE),(.002,.009,BRONZE)],wh,12)
    nose=lambda u,v:(lambda x,z:skin(x*lerp(.13,.085,v)*(1+.5*(1-v)**4),z,.012+.016*(1-abs(x))*(1-.4*v)))(2*u-1,lerp(ze-.052,ze+.040,v)); H.plate(nose,wh,4,6,BRONZE,BRONZE,rim=.004,lift=.001,thick=.005,solid=True)
    # the neck: mail that hangs from the band behind
    H.sign=lambda p: np.array([c[0],c[1],p[2]]); G=[[skin(a,z,.003+g)+np.array([0,.012*(ze-z)/.1 if z<ze else 0,0]) for a in np.linspace(1.50,2*math.pi-1.50,28)] for z,g in((zb-.004,0),(ze,.001),(ze-.05,.004),(zlo,.009),(zlo-.045,.020))]; H.grid(G,OLD,wh,False,mail=(40,1/RING)); H.grid([[p*np.array([.97,.97,1])+np.array([c[0]*.03,c[1]*.03,0]) for p in r] for r in G],BLACK,wh)
    # the ridge, and the boar that stands on it
    arc=[dome(0,q,.004) for q in np.linspace(.12,1.50,9)]+[dome(math.pi,q,.004) for q in np.linspace(1.50,.05,11)]; ribbon(H,arc,lambda p:C1,.030,.009,BRONZE,wh); tp=np.array([c[0],c[1]-.006,zt+.010])
    bx=[(-.062,.000,.0050),(-.052,.006,.0090),(-.038,.017,.0145),(-.018,.027,.0190),(.006,.030,.0195),(.028,.025,.0165),(.044,.016,.0100),(.050,.012,.003)]
    horn(H,[tp+np.array([0,y,z+.004]) for y,z,_ in bx],[r for *_,r in bx],BRONZE,wh,12,.95)
    for i in range(9): t=i/8; y=lerp(-.036,.034,t); z=lerp(.032,.040,math.sin(t*math.pi)); p=tp+np.array([0,y,z+.010*math.sin(t*math.pi)]); horn(H,[p,p+np.array([0,.006,.013]),p+np.array([0,.013,.020])],[.0062,.0042,.0006],OLD,wh,6,.6)
    for s in(1,-1):
        horn(H,[tp+np.array([s*.006,-.050,.008]),tp+np.array([s*.013,-.058,.012]),tp+np.array([s*.013,-.060,.024])],[.0030,.0025,.0005],LINEN,wh,6)
        for y in(-.026,.022): horn(H,[tp+np.array([s*.010,y,.018]),tp+np.array([s*.012,y,-.002]),tp+np.array([s*.012,y-.002,-.012])],[.0075,.0050,.0045],BRONZE,wh,7)
    # ---- what the body lends
    B.lend(S['legs'],'cloth_00_legs',DARK,None,lambda p:p[2]>=J['LeftLeg'][2]-.15); B.lend(S['boots'],'cloth_00_boots',HIDE,None,lambda p:p[2]<.180); B.lend(S['gloves'],'cloth_00_gauntlets',DARK,None,lambda p:abs(p[0])>abs(J['LeftHand'][0])-.012)
    B.lend(S['body'],'cloth_00_body',BLUE,None,lambda p:abs(p[0])>lerp(xsh,abs(J['LeftForeArm'][0]),.25))
    B.write(S,UV,f'{OUT}/thanesworn_{sex.lower()}_{{}}.glb')
for s in(sys.argv[4:] or['Male','Female']): run(s)
