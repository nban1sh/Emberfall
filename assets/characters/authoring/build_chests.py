"""Models the chest pieces that belong to no set: what is found and bought early on (squire, banded, ridged, hollow, trapper,
wolfhide, alphahide, scout, candlelit, starcharter) and what the smith makes. The smith's come in heavy, medium and light, each
with a plain cut (tiers 1 and 2) and a fine one (tiers 3 to 5). Built from the same pieces as the starting outfits.
data/items.json look.fine names the files and look.colors the colors. First fill /tmp/smooth (see refine_parts.py), then:
  python3 assets/characters/authoring/build_chests.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/chests [squire|banded|...] [Male|Female]
  python3 assets/characters/authoring/stiff_plates.py assets/characters/chests/*.glb
Colors: heavy and medium pieces have cloth2 as the main cloth, robes cloth3. cloth1 borders, leather1 and leather2 leather and fur,
metal1 brass, metal2 plate, metal3 mail."""
import sys,os
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from build_starters import *

MAILED=lambda q:(80,q/RING)
def armpit(F,a,low=.112): return F.zsh+(.012 if abs(wrap(a))>pi/2 else 0)-low/(1+math.exp(-(min(abs(wrap(a)),pi-abs(wrap(a)))-1.02)/.10))
def mail_shirt(F,z0=.80,arm=.80,col=M3,g=0.):
    """mail over cloth sleeves; g below 0 tucks it in under plate"""
    F.shirt(col,z0,MAILED(1),rows=18,g=g)
    for l in F.limbs(): l.sleeve(col,-.10,arm,.0155,(34,.27*arm/RING),0.); ribbon(F.suit,[l.upper(t,arm,.013) for t in circle(20)],l.armax(l.A,l.f),.014,.004,L2,F.wT,True)
def mail_collar(F,col=M3): F.suit.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]]); F.suit.grid([[F.ell(a,g,z) for a in circle(30)] for z,g in((F.zc-.012,.022),(F.zc+.034,.015),(F.zc+.038,.004))],col,F.wN,True,(40,1/RING))
def cuirass(F,col,trim,z0=1.02,g=.013,keel=.012,flute=0.,rim=.012):
    """a breastplate and a backplate"""
    sh=F.suit; B=F.B; wC=B.ring('cloth_00_body',1.27)
    def at(a,z,o=0.): return chest(F,a,z,g+.007*(1-F.bk(a))+o+keel*bump(wrap(a),.16)*step((z-1.0)/.1)*(1-F.bk(a))+flute*(.5+.5*math.cos(a*17))*(1-F.bk(a))*step((1.40-z)/.1)+.007*bump(abs(wrap(a))-.45,.35)*bump(z-1.28,.07))
    sh.sign=F.axis
    for a0,a1 in((-1.60,1.60),(pi-1.56,pi+1.56)): sh.plate(lambda u,v:(lambda a:at(a,lerp(z0,armpit(F,a),v)))(lerp(a0,a1,u)),wC,48 if flute and a0<0 else 24,9,col,trim,rim=rim,lift=.0035)
    for s in(1,-1):   # buckled at the sides
        for z in(1.10,1.19): P=[B.torso(s*(pi/2+t),z,g+.012) for t in np.linspace(-.36,.36,7)]; ribbon(sh,P,F.axis,.022,.005,L2,wC); u=unit(P[2]-F.axis(P[2])); sh.buckle(P[2]+u*.008,unit(P[3]-P[1]),Z,u,.026,.030,.003,M1,wC)
    return at
def fauld(F,col,trim,n=2,g=.030,top=1.05,h=.042):
    """hoops below the breastplate"""
    F.suit.sign=F.axis
    for i in range(n)[::-1]: F.suit.plate(lambda u,v:(lambda a:F.B.torso(a,lerp(top-h*(i+1)-.010*peak(a,.6),top-h*i+.008,v),g+.004*i+.005*(1-v)-.012*F.bk(a),False))(u*2*pi),F.wB,44,2,col,trim,rim=.008,lift=.002,closed=True,only='bottom')
def tassets(F,col,trim,z0,g=.026,spans=((.16,.92),(1.00,1.78),(1.86,2.85)),point=.030,rim=.011,mail=None):
    """plates or stiff leather round the hips, in front, at the side and behind"""
    for a0,a1 in spans:
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),z0+(.02 if a0>1.8 else 0),g if a0<1.8 else g*.35,col,trim,7,4,rag=lambda u:point*abs(2*u-1),flare=.16,fold=0.,rim=rim,top=.975,mail=mail)
def pads(F,col,trim,lames=3,g=.010,keel=.004,small=1.,rivet=M1,only=(1,-1),spread=94):
    """shoulder plates that lap over each other down the arm"""
    sh=F.suit
    for l in F.limbs():
        if l.k not in only: continue
        sh.sign=l.copax; P=[(-.52,.50,.014,spread,4),(.36,.84,.007,spread-10,2),(.68,1.12,.001,spread-16,1)][:lames]
        for u0,u1,o,sp,nv in P[::-1]: sh.plate(lambda u,v:l.cop(lerp(u0,u1+.09*(max(0,1-abs(2*u-1)/.85)-.5),v)*small,math.radians(lerp(-sp,sp,u)),g+o+.004*v,.114,keel),l.wSh,16,nv,col,trim,rim=.011,lift=.003,solid=True)
        for ph in(-58,0,58): p=l.cop(.30*small,math.radians(ph),g+.019,.114,keel); sh.stud(p,p-l.cx,.0065,rivet,l.wSh,.6,7)
def gorget(F,col,trim):
    sh=F.suit; sh.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]]); vee=lambda a:peak(a,.9)
    sh.plate(lambda u,v:(lambda a:F.ell(a,lerp(.068,.026,v**.7)+.012*vee(a)*(1-v),lerp(F.zc-.032-.046*vee(a)-.010*F.bk(a),F.zc+.016,v)))(u*2*pi),lambda p:{'PT_Spine3':1.},34,4,col,trim,rim=.010,lift=.003,closed=True)
def pelt_mantle(F,end,cols,L=.050,r=.0135,rows=4,n=30,off=.020,seed=3,lift=.34):
    """a hide with the fur on, over the shoulders"""
    G=F.mantle(end,cols[0],cols[0],seg=52,n=6,off=off); O=np.array([0,F.B.C(F.zsh-.03),F.zsh-.09]); F.suit.sign=lambda p:O; pelt(F.suit,lambda u,v:G(u,1-v),n,rows,L,r,cols,F.wT,lambda p:O,np.random.RandomState(seed),lift,True,lambda u:F.bk(u*2*pi)*.6); return G
def panel(F,at,z0,col,trim,w0=.17,w1=.080,top=None,g=.012,rim=.010,back=False):
    """a long narrow cloth hung from the collar, down the front of a robe"""
    sh=F.suit; sh.sign=F.axis; w=wGown(F); t=top or F.zsh-.045
    f=lambda u,v:(lambda z:(lambda a:at(a+(pi if back else 0),z,g) if z<1.0 else chest(F,a+(pi if back else 0),z,.013+g))((2*u-1)*w1/(.17+(w0*(1-(z-z0)/(1.0-z0)) if z<1.0 else 0))))(lerp(z0,t,v)); sh.plate(f,w,6,22,col,trim,rim=rim,lift=.002,thick=.004,solid=True); return f
def scales(F,at,z0,z1,cols,wt,dz=.036,n=34,w=.017,L=.050):
    """lapped scales over a surface at(a,z,off)"""
    sh=F.suit; k=0
    for z in np.arange(z1,z0,-dz):
        for i in range(n):
            a=2*pi*(i+.5*(k%2))/n
            if z>armpit(F,a)-.004: continue
            p=at(a,z,.003); d=unit(at(a,z-.03,.009)-p); m=unit(p-F.axis(p)); s=unit(np.cross(d,m)); q=w*(.80+.35*np.linalg.norm((p-F.axis(p))[:2])/.17); Q=[(-q,0),(0,0),(q,0),(-q,.6*L),(0,.6*L),(q,.6*L),(0,L)]; c=cols[(i*7+k*3)%len(cols)]; sh.add([p+s*x+d*y+m*(.007-.004*(x/q)**2+.05*y) for x,y in Q],[(0,1,4,3),(1,2,5,4),(3,4,6),(4,5,6)],c,wt(p) if callable(wt) else wt)
        k+=1
def studs(F,at,zz,aa,col=M1,r=.0058):
    for i,z in enumerate(zz):
        for a in aa+(aa[1]-aa[0])*.5*(i%2):
            if z<armpit(F,a)-.022: p=at(a,z,.004); F.suit.stud(p,p-F.axis(p),r,col,F.wT(p),.6,6)
def on_vest(F,g=.013): return lambda a,z,o=0.:chest(F,a,z,g+.003+o-.004*F.bk(a))
def lapped(F,col,trim,z0,z1,n,g,wt):
    """bands round the body, each over the one below"""
    F.suit.sign=F.axis; h=(z1-z0)/n
    for i in range(n)[::-1]:
        for a0,a1 in((-1.56,1.56),(pi-1.56,pi+1.56)): F.suit.plate(lambda u,v:(lambda a:F.B.torso(a,min(lerp(z0+h*i-.006,z0+h*(i+1)+.006,v),armpit(F,a)),g+.006*(1-v)+.004*(1-F.bk(a))))(lerp(a0,a1,u)),wt,22,1,col,trim,rim=.007,lift=.002,thick=.005,only='bottom')
def emblem(F,p,n,kind,r,col,wt):
    if kind=='star': star(F.suit,lambda x,y,g:p+X*x+Z*y+n*(.002+g),r,col,wt,.010)
    if kind=='crown': crown(F.suit,p+n*.004,n,Z,r,.0032,col,wt)
# ================================================================ found and bought
def squire(F):
    """a mail shirt under a short surcoat, for someone who carries another's shield"""
    mail_shirt(F,.80,.86); at=lambda a,z,o=0.:F.coat(a,z,.012+o,flare=.12,fold=.004); sh=F.suit; sh.sign=F.axis
    for b in(0,pi): sh.plate(lambda u,v:(lambda z:(lambda a:at(b+a,z,.003) if z<1.0 else F.B.torso(b+a,z,.022-.006*F.bk(b)))((2*u-1)*lerp(1.02,.80,step((z-.95)/.3))))(lerp(.745+.030*abs(2*u-1),min(F.zsh-.012,armpit(F,(2*u-1)*.8)-.004),v)),F.wS,18,16,C2,C1,rim=.012,lift=.002,thick=.004,solid=True)
    p=F.B.torso(0,1.27,.026); emblem(F,p,-Y,'star',.046,C1,F.wT(p)); mail_collar(F); sleeves(F,C1,'long',L2); leather_belt(F,1.0,.046,L1,M1,.010); F.pouch(-1.30,.945,.036,.040,.030,L1,L2,M1)
def banded(F):
    """bands of steel riveted to leather straps, over mail"""
    mail_shirt(F,.80,.62); lapped(F,M2,M2,1.02,1.42,6,.016,F.B.ring('cloth_00_body',1.2)); sh=F.suit
    for a in(-.62,.62,pi-.62,pi+.62): P=[F.B.torso(a,z,.031-.004*F.bk(a)) for z in np.linspace(1.03,F.zsh-.02,8)]; ribbon(sh,P,F.axis,.030,.005,L1,F.B.ring('cloth_00_body',1.2)); [sh.stud(p+unit(p-F.axis(p))*.005,p-F.axis(p),.0060,M1,F.B.ring('cloth_00_body',1.2),.6,6) for p in P[:7]]
    tassets(F,L1,L2,.80); pads(F,M2,M2,3); mail_collar(F); sleeves(F,C2,'long',L2); leather_belt(F,1.0,.050,L2,M1,.010)
def ridged(F):
    """a breastplate beaten into ridges that turn a blade aside"""
    mail_shirt(F,1.24,.70,g=-.005); cuirass(F,M2,M1,1.03,.014,.010,.009); fauld(F,M2,M1,2,.030,1.045); tassets(F,M2,M1,.815,.032,((.14,.95),(1.02,1.72)),.040); F.flap(1.80,2*pi-1.80,.82,.004,C2,C1,14,4,fold=.006,rim=.010)
    F.flap(-.13,.13,.76,.024,C2,C1,4,5,fold=0.,rim=.010); gorget(F,M2,M1); pads(F,M2,M1,3,.010,.012); sleeves(F,C2,'long',L2)
def hollow(F):
    """the dead king's own: black plate, a torn royal skirt, and grey fur that has lost its shine"""
    rag=lambda k:(lambda u:.040*abs(math.sin(u*10+k))**1.3); mail_shirt(F,1.24,.60,g=-.005); at=cuirass(F,M2,M1,1.03,.014,.014); fauld(F,M2,M1,3,.030,1.055,.036)
    for a0,a1,z0,k in((.16,1.55,.70,0.),(-1.55,-.16,.72,1.3),(1.45,3.10,.66,2.1),(-3.10,-1.45,.68,3.4)): F.flap(a0,a1,z0,.014 if abs(a0)<1.4 else .004,C2,C1,14,6,rag=rag(k),flare=.16,rim=.008)
    pads(F,M2,M1,3,.010,.014); pelt_mantle(F,lambda a:lerp(10,44,math.sin(a)**2)-6*peak(a,.7),[L1,L3,L1],.078,.0185,5); p=at(0,1.245,.004); emblem(F,p,unit(np.array([0,-1,.10])),'crown',.058,M1,F.B.ring('cloth_00_body',1.27)); sleeves(F,C2,'long',C1)
def trapper(F):
    """a hide vest over a linen shirt, with cord and a pouch for snares"""
    F.shirt(C2,.86,g=.001); vest(F,L1,L2,.96,.013,False,'button'); collar(F,C2,C2,.024,.016); sleeves(F,C2,'long',L2,.012); leather_belt(F,1.0,.042,L2,M1,.010); coil(F,1.30); F.pouch(-1.15,.945,.042,.046,.034,L1,L2,M1); patch(F,-.62,1.10,.13,.030,L3,on_vest(F))
    for a0,a1 in((.06,1.48),(1.60,3.08)):
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),.835,.008,L1,L2,9,3,fold=.010,flare=.13,rim=.008)
def wolfhide(F):
    """a laced jerkin with the wolf's fur left on round the neck and the hem"""
    F.shirt(C2,.90,g=.001); vest(F,L1,L2,.98,.013,True,'lace'); pelt_mantle(F,lambda a:lerp(8,34,math.sin(a)**2)-8*peak(a-pi,.9),[L3,L1,L3,L2],.072,.0175,4,30)
    for a0,a1 in((.08,1.48),(1.58,3.08)):
        for k in(1,-1):
            x=sorted((k*a0,k*a1)); F.flap(*x,.785,.008,L1,L2,9,4,fold=.010,flare=.15,rim=0.012); q=[F.coat(a,.790,.014,flare=.15,fold=.010) for a in np.linspace(*x,20)]; [lock(F.suit,p,-Z+unit(p-F.axis(p))*.25+X*.2*math.sin(i*3.1),.062,.0150,(L3,L2,L3)[i%3],F.wS(p)) for i,p in enumerate(q)]
    sleeves(F,C2,'long',L2,.010); leather_belt(F,1.0,.046,L2,M1,.010); bones=[F.B.torso(a,F.zsh-.150-.035*math.cos(a*2),.034) for a in np.linspace(-.42,.42,7)]; F.suit.tube(bones,.0028,L2,F.wT,4,False); [hook(F.suit,p,-Z-Y*.2,-Y,.0068,.034,C1,F.wT(p),6) for p in bones[1:-1]]
def alphahide(F):
    """riveted leather plates under the whole grey pelt of the pack's leader"""
    mail_shirt(F,.84,.50); v=on_vest(F,.015); vest(F,L1,L2,.99,.015,False); lapped(F,L1,L2,1.02,1.32,4,.021,F.B.ring('cloth_00_body',1.2)); studs(F,lambda a,z,o:F.B.torso(a,z,.030+o-.004*F.bk(a)),1.045+.075*np.arange(4),np.linspace(-1.3,1.3,9))
    pelt_mantle(F,lambda a:lerp(-4,6,math.sin(a)**2)-10*peak(a-pi,.9),[C1,L3,C1,L3],.092,.0215,6,34,.024,5,.26); tassets(F,L1,L2,.775,.024,point=.045); q=F.B.torso(0,F.zsh-.110,.060); wt=F.wT(q); slab(F.suit,q,-Y,Z,.026,.026,.012,M2,wt,2.,14)
    for s in(1,-1): hook(F.suit,q+X*s*.010-Z*.012,-Z+X*s*.5-Y*.2,X*-s,.0085,.058,M1,wt,7)
    sleeves(F,C2,'long',L2); leather_belt(F,1.0,.050,L2,M2,.012)
def scout(F):
    """layered leathers with long tails, a scarf, and a strap of pouches"""
    F.shirt(C2,.92,g=.001)
    for a0,a1,z0,g in((1.40,3.08,F.kz-.02,.002),(.34,1.50,F.kz+.10,.010)):
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),z0,g,L1 if a0<1 else C2,L2,12,6,rag=lambda u,k=k:.05*(u if k>0 else 1-u),flare=.17,rim=.009)
    vest(F,L1,L2,.985,.014,True,'lace'); scarf(F,C1); pads(F,L1,L2,2,.012,.003,.95); zs=F.zsh; sh=F.suit; zg=lambda t:lerp(zs+.01,1.03,t)
    for a0,a1 in((-1.0,1.52),(pi+.95,pi-1.58)): ribbon(sh,[chest(F,lerp(a0,a1,t),zg(t),.026-.004*F.bk(lerp(a0,a1,t))) for t in np.linspace(0,1,16)],F.axis,.040,.006,L2,F.wT)
    for t in(.36,.54,.72): a=lerp(-1.0,1.52,t); p=chest(F,a,zg(t),.031); n=unit(p-F.axis(p)); w=F.wT(p); slab(sh,p,n,Z,.021,.028,.020,L1,w,4.,14); slab(sh,p+Z*.012+n*.003,n,Z,.023,.016,.021,L2,w,4.,14); sh.stud(p+n*.025,n,.005,M1,w,.6,6)
    sleeves(F,C2,'long',L1); leather_belt(F,1.0,.046,L2,M1,.010); F.pouch(-1.30,.940,.038,.042,.030,L1,L2,M1)
def robe(F,z0=.17,flare=.135,band=.045,sleeve='wide',hem=C1,main=C3):
    at=gown(F,z0,flare,.020,10); body(F,main,.98); skirt(F,at,z0+.005,main,hem,band=band); sleeves(F,main,sleeve,hem); x0=lerp(abs(F.J['LeftForeArm'][0]),abs(F.J['LeftHand'][0]),.55)
    if sleeve=='wide': later(F,'cloth_00_body',C2,None,lambda p:abs(p[0])>x0)
    return at
def flame(F,p,n,r,col,wt):
    """a candle flame in thread"""
    a=unit(np.cross(Z,n)); at=lambda x,y:p+a*x*r+Z*y*r+n*.002; F.suit.tube([at(x,y) for x,y in((0,-.9),(-.5,-.45),(-.5,.05),(-.2,.45),(.05,1.),(.28,.5),(.55,.05),(.48,-.5))],.0036,col,wt,5)
def candlelit(F):
    """a plum robe with a scalloped cape and three candles hung at the belt"""
    at=robe(F,band=.040); f=panel(F,at,.34,C2,C1,.15,.075); cape=F.mantle(lambda a:lerp(0,24,math.sin(a)**2)+6*abs(math.sin(a*5)),C2,C1,seg=60,n=7,off=.026,side=.010); collar(F,C3,C1,.036,.018); F.suit.sign=F.axis
    for z in(.50,.68,.86): p=np.array(f(.5,(z-.34)/(F.zsh-.045-.34))); flame(F,p-Y*.003,-Y,.030,C1,wGown(F)(p))
    rope_belt(F,.995,L3); p=cape(0,.45); slab(F.suit,p,-Y+Z*.5,Z,.015,.015,.010,M1,F.wT(p),2.,14)
    for a,h in((.86,.070),(1.05,.092),(1.24,.060)):
        q,n,b,w=at_hip(F,a,.965,.040); c=q-Z*.045; ring=lambda r,z:[c+(n*math.cos(t)+b*math.sin(t))*r+Z*z for t in circle(9)]; F.suit.grid([ring(r,z) for r,z in((.004,-h),(.0135,-h+.002),(.0135,0.),(.003,.004))],L3,w,True); F.suit.tube([c,q+Z*.03],.0026,L2,w,4,False); F.suit.tube(ring(.0142,-h*.5),.003,M1,w,4)
def starcharter(F):
    """a night-blue robe sewn with stars, and a silver ring of the heavens on the chest"""
    at=robe(F,.16,.150,.055); rs=np.random.RandomState(11); sh=F.suit; w=wGown(F)
    for i in range(34):
        a=-pi+2*pi*((i*.618034)%1); z=lerp(.27,.92,((i+.5)/34)); r=.013+.011*rs.uniform()**2; p=at(a,z,.004); n=unit((p-F.axis(p))*np.array([1,1,.0])); b=np.cross(Z,n); star(sh,lambda x,y,g:at(a+x/max(np.linalg.norm((p-F.axis(p))[:2]),.1),z+y,.004+g*.7),r,C1,w(p),.004,4,.28)
    G=F.mantle(lambda a:lerp(-6,20,math.sin(a)**2)-14*peak(a,.8)-8*peak(a-pi,.8),C2,C1,seg=60,n=7,off=.024,side=.010); collar(F,C3,C1,.040,.018); sash(F,1.0,.052,C2,False,.008); c=F.B.torso(0,F.zsh-.135,.046); wt=F.wT(c); n=unit(np.array([0,-1,.12])); u=unit(np.cross(X,n)); u=u if u[2]>0 else -u
    for r,k in((.046,1.),(.046,.38)): sh.tube([c+X*math.cos(t)*r*(k if k<1 else 1)+u*math.sin(t)*r+n*(.004 if k<1 else 0) for t in circle(22)],.0032,M2,wt,5)
    star(sh,lambda x,y,g:c+X*x+u*y+n*g,.022,M1,wt,.012); [sh.tube(curve([c+u*.046,F.B.torso(k*.24,F.zsh-.070,.044),F.B.torso(k*.44,F.zsh-.030,.040)],9),.0026,M2,F.wT,4,False) for k in(1,-1)]
# ================================================================ the smith's
def heavy(F):
    """a plain breastplate over mail, with a leather skirt"""
    mail_shirt(F,1.24,.64,g=-.005); F.flap(-pi+.01,pi-.01,.80,-.002,M3,M3,36,4,mail=(80,.26/RING),fold=0.,rim=.006,top=1.06); cuirass(F,M2,M2,1.02,.014,.012); tassets(F,L1,L2,.785); pads(F,M2,M2,2); mail_collar(F); sleeves(F,C2,'long',L2); leather_belt(F,1.0,.050,L2,M1,.012)
def heavy_fine(F):
    """a full harness: bordered plate, hoops, hip plates and a cloth skirt"""
    mail_shirt(F,1.24,.60,g=-.005); at=cuirass(F,M2,M1,1.04,.014,.016); fauld(F,M2,M1,2,.031,1.060)
    for a0,a1 in((.05,1.52),(1.62,3.10)):
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),.725,.004 if a0<1 else 0.,C2,C1,11,6,fold=.012,flare=.14,rag=lambda u,k=k:.035*abs(2*u-1),rim=.010)
    tassets(F,M2,M1,.800,.034,((.20,.95),(1.04,1.72)),.040); gorget(F,M2,M1); pads(F,M2,M1,3,.012,.014); sleeves(F,C2,'long',C1); wC=F.B.ring('cloth_00_body',1.27); F.suit.sign=F.axis
    for k in(1,-1): P=[at(k*a,z,.003) for a,z in((.02,1.135),(.30,1.185),(.62,1.205),(.98,1.180),(1.30,1.165))]; F.suit.tube(curve(P,14),.0048,M1,wC,6,False)
    p=at(0,1.30,.004); slab(F.suit,p,unit(np.array([0,-1,.12])),Z,.020,.027,.010,M1,wC,2.,4)
def medium(F):
    """a jerkin of hard leather set with studs, over a padded skirt"""
    F.shirt(C2,.92,g=.001); vest(F,L1,L2,.985,.014,False,'lace'); v=on_vest(F,.014); studs(F,v,np.linspace(1.05,1.36,6),np.r_[np.linspace(-1.36,-.30,5)]); studs(F,v,np.linspace(1.05,1.36,6),np.linspace(.18,1.24,5)); studs(F,v,np.linspace(1.05,1.36,6),np.linspace(1.95,4.20,8)); z0=.775
    for a0,a1 in((.06,1.50),(1.60,3.08)):
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),z0,.007 if a0<1 else .002,C2,L2,10,4,fold=.010,flare=.13,mail=(6,18*(.985-z0),QUILT))
    pads(F,L1,L2,2,.012,.003); collar(F,L1,L2,.030,.020); sleeves(F,C2,'long',L2,.010); leather_belt(F,1.0,.048,L2,M1,.010); F.pouch(-1.25,.945,.038,.042,.030,L1,L2,M1)
def medium_fine(F):
    """a coat of small scales on leather, with long tails"""
    F.shirt(L2,.92,g=.002); wt=F.wT; scales(F,lambda a,z,o=0.:F.B.torso(a,z,.013+o-.003*F.bk(a)),1.035,F.zsh-.005,(M2,M2,M3),wt)
    for a0,a1 in((1.42,3.08),(.10,1.50)):
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),.665 if a0>1 else .735,.002 if a0>1 else .012,C2 if a0>1 else L1,L2 if a0<1 else C1,12,6,rag=lambda u,k=k:.05*(u if k>0 else 1-u),flare=.16,rim=.011)
    F.mantle(lambda a:lerp(28,46,math.sin(a)**2)-10*peak(a,.8)-8*peak(a-pi,.8),L1,M1,seg=52,n=5,off=.026); collar(F,L1,M1,.034,.020); pads(F,L1,M1,3,.012,.006); sleeves(F,C2,'long',L1); leather_belt(F,1.0,.052,L2,M1,.012)
    P=[F.coat(a,.955+.030*math.sin(a+.4),.028-.012*F.bk(a)) for a in F.B.A[::2]]; ribbon(F.suit,P,F.axis,.026,.006,L2,F.wS,True); F.pouch(1.20,.935,.038,.042,.030,L1,L2,M1)
def light(F):
    """a plain robe with a short cape and a cloth sash"""
    at=robe(F); F.mantle(lambda a:lerp(14,32,math.sin(a)**2)-8*peak(a,.7),C2,C1,seg=52,n=6,off=.024,side=.008); collar(F,C3,C1,.030,.018); sash(F,1.0,.050,C2,True,.006); F.pouch(-1.2,.935,.034,.040,.028,L1,L2,M1)
def light_fine(F):
    """a robe in two layers with a long front, signs sewn down it, and a pointed cape"""
    at=robe(F,.16,.150,.050); sh=F.suit; w=wGown(F)
    for k in(1,-1): sh.sign=F.axis; sh.plate(lambda u,v:at(k*lerp(.42+.18*(1-v),pi-.02,u),lerp(.36+.10*math.sin(u*pi),1.0,v),.012+.010*(1-v)),w,22,9,C2,C1,rim=.014,lift=.002,thick=.004,solid=True)
    f=panel(F,at,.26,C2,C1,.17,.080,g=.014); q=lambda x,z:np.array(f(.5+x*.42,(z-.26)/(F.zsh-.045-.26)))-Y*.010
    for z in(.40,.56,.72,.88): [sh.tube([q(x,z+y*.050) for x,y in L],.0034,M1,w,5,c) for L,c in(([(0,1),(.62,0),(0,-1),(-.62,0)],True),([(0,.45),(0,-.45)],False))]
    F.mantle(lambda a:lerp(-2,26,math.sin(a)**2)-16*peak(a,.6)-14*peak(a-pi,.6)+4*abs(math.sin(4*a)),C2,C1,seg=60,n=7,off=.026,side=.012); collar(F,C3,C1,.044,.018); P=F.belt(1.0,.050,L1,.012); c=P[0]-Y*.012; slab(sh,c,-Y,Z,.036,.036,.010,M1,F.wB,2.,20); slab(sh,c-Y*.010,-Y,Z,.020,.020,.007,M2,F.wB,2.,4)
def under_mail(F):
    F.lent=[(a[0],M3)+tuple(a[2:]) if a[0]=='cloth_00_body' and len(a)>4 else a for a in F.__dict__.get('lent',[])]
ALL=dict(squire=squire,banded=banded,ridged=ridged,hollow=hollow,trapper=trapper,wolfhide=wolfhide,alphahide=alphahide,scout=scout,candlelit=candlelit,starcharter=starcharter,heavy=heavy,heavy_fine=heavy_fine,medium=medium,medium_fine=medium_fine,light=light,light_fine=light_fine)
if __name__=='__main__':
    os.makedirs(OUT,exist_ok=True); pick=sys.argv[4:]
    for n in[x for x in pick if x in ALL] or ALL:
        for x in[x for x in pick if x in('Male','Female')] or['Male','Female']:
            F=Figure(x); ALL[n](F); n in('squire','banded','ridged','hollow','heavy','heavy_fine') and under_mail(F); [F.B.lend(F.suit,*a) for a in F.__dict__.get('lent',[])]; F.B.write({'body':F.suit},UV,f'{OUT}/{n}_{x.lower()}_{{}}.glb')
