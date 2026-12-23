"""Models what the people of the world wear at work: smiths, the ember-smith, chapel folk, farmers, stable hands, cooks and
millers, the innkeeper, stewards and merchants, the garrison off duty, workmen, the lost miner, the crypt's two shades and the
Hooded Trader. Built the way the uniforms are (build_uniforms.py: one skinned mesh from collar to boots, plus headgear).
Hats bring their own cropped or braided hair, in the wearer's hair colour, since the game hides the real hair under headgear.
data/art.json characters.modular.uniforms names the files and colours; an NPC wears one with look.uniform in data/npcs.json.
First fill /tmp/smooth (see refine_parts.py), then:
  python3 assets/characters/authoring/build_townsfolk.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/townsfolk [smith|farmer|...] [Male|Female]"""
import sys,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from build_uniforms import *
BARE='naked_gauntlets_s_01'   # the body's own hands
pi=math.pi

def later(F,*a): F.__dict__.setdefault('lent',[]).append(a)   # the body's own pieces go into the mesh last, see Body.lend
def pillow(sh,c,n,up,w,h,d,col,wt,p=4.,seg=24):
    """a stuffed bag"""
    n=unit(n); a=unit(np.cross(up,n)); b=np.cross(n,a); sg=lambda x:math.copysign(abs(x)**(2/p),x); sh.grid([[c+a*sg(math.cos(t))*w*k+b*sg(math.sin(t))*h*k+n*o for t in circle(seg)] for k,o in((1.,-.004),(1.02,d*.45),(.97,d*.75),(.80,d*.98),(.50,d*1.10),(.02,d*1.14))],col,wt,True)
def chest(F,a,z,o):
    """over the chest: bridges its hollows and clears its curves"""
    p,q,x=F.B.torso(a,z,o),F.B.torso(a,z,o,False),F.axis(np.array([0,0,z])); return p if np.linalg.norm(p-x)>np.linalg.norm(q-x) else q
# ================================================================ cloth
def gown(F,z0,flare=.17,fold=.020,folds=11,g=0.):
    """a full skirt as a surface: at(a,z,off)"""
    B=F.B
    def at(a,z,off=0.):
        d=F.B.torso(a,max(z,.90),.010+g+off+.012*step((1.0-z)/.10),False)
        if z>=.90: return d
        c=np.array([0,B.C(.90),.90]); v=d-c; v[2]=0; r=np.linalg.norm(v); h=.90-z; r2=r+flare*h+fold*min(h*2.2,1)*math.cos(folds*a+.8*math.sin(2*a))*(.6+.4*math.sin(3*a+1)); return np.array([v[0]/r*r2,c[1]+v[1]/r*r2,z])
    return at
def wGown(F):
    def w(p):
        if p[2]>1.0: return F.wS(p)
        m=.86*np.clip((1.0-p[2])/.18,0,1)**.85; q=.5+.5*math.tanh(p[0]/.09); k=.55*step((F.kz+.06-p[2])/.35)
        r={'PT_LeftUpLeg':m*q*(1-k),'PT_RightUpLeg':m*(1-q)*(1-k),'PT_LeftLeg':m*q*k,'PT_RightLeg':m*(1-q)*k,'PT_Hips':1-m}; r=dict(sorted(r.items(),key=lambda t:-t[1])[:4]); s=sum(r.values()); return{b:x/s for b,x in r.items() if x>1e-4}
    return w
def skirt(F,at,z0,col,hem=None,rag=None,seg=66,rows=11,band=.045):
    """the skirt itself, with a hem of its own colour and a turned-in edge"""
    r=rag or (lambda a:0.); AA=circle(seg); zz=[z0,z0+band]+list(np.linspace(z0+band+.02,1.01,rows)); G=[[at(a,z+r(a)*max(0,1-(z-z0)/.5)) for a in AA] for z in zz]
    inn=[[p*np.array([.95,.95,1])+Z*.05 for p in G[0]]]; F.suit.grid(inn+G,lambda i,j:(hem or col) if i<2 else col,wGown(F),True)
def apron(F,at,z0,col,trim,half=.80,top=1.0,bib=None,g=.012,wt=None,rim=.010,narrow=.52,point=0.):
    """an apron over the surface at(a,z,off), hung from the waist; bib: how high it goes on the chest, held by a strap round the neck"""
    sh=F.suit; sh.sign=F.axis; w=wt or F.wS
    sh.plate(lambda u,v:(lambda x:at(x*half*(1-.10*v),lerp(z0+.045*abs(x)**4-point*(1-abs(x)),top,v),g+.012*(1-v)))(2*u-1),w,24,14,col,trim,rim=rim,lift=.002,thick=.004,solid=True)
    if bib:
        half2=lambda v:lerp(half*.86,narrow,step(v*1.15)); sh.plate(lambda u,v:(lambda x:chest(F,x*half2(v),lerp(top-.01,bib,v),.0215+g*.3))(2*u-1),F.wT,14,7,col,trim,rim=rim,lift=.002,thick=.004)
        for k in(1,-1):
            P=[F.B.torso(k*narrow*.90,bib-.012,.027),F.B.torso(k*(narrow+.05),F.zsh-.005,.024),F.ell(k*1.15,.050,F.zc-.004),F.ell(k*1.75,.040,F.zc+.004),F.ell(k*2.5,.034,F.zc+.004),F.ell(k*pi,.034,F.zc+.004)]
            P=curve(P,16); ribbon(sh,P,F.axis,.026,.005,trim,lambda p:F.wT(p) if p[2]<F.zsh+.02 else F.wN(p)); p=F.B.torso(k*narrow*.88,bib-.020,.026); sh.stud(p,p-F.axis(p),.0075,M1,F.wT(p),.5,7)
def curve(P,n):
    """a smooth line through the points P"""
    P=np.asarray(P,float); Q=np.concatenate([[2*P[0]-P[1]],P,[2*P[-1]-P[-2]]]); out=[]
    for x in np.linspace(0,len(P)-1.0001,n):
        i=int(x); t=x-i; a,b,c,d=Q[i:i+4]; out.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return np.array(out)
def sash(F,z,w,col,at_back=True,g=.004,knot=M1):
    """a cloth band round the waist with a bow behind"""
    P=F.belt(z,w,col,g,t=.005)
    if at_back:
        q=F.B.torso(pi,z,.030); wt=F.wB
        for k in(1,-1):
            ribbon(F.suit,curve([q,q+X*k*.040+Z*.026+Y*.010,q+X*k*.072+Z*.004+Y*.004,q+X*k*.040-Z*.016+Y*.012,q],12),lambda p:q-Y*.05,.022,.004,col,wt)
            ribbon(F.suit,curve([q,q+X*k*.022-Z*.070+Y*.012,q+X*k*.034-Z*.150+Y*.020],8),lambda p:q-Y*.05,.024,.004,col,F.wS)
        slab(F.suit,q,Y,Z,.014,.016,.012,col,wt)
def leather_belt(F,z=1.0,w=.044,col=L2,buckle=M1,g=.004):
    P=F.belt(z,w,col,g); c=P[0]-Y*.010; F.suit.buckle(c,X,Z,-Y,.050,w+.012,.0046,buckle,F.wB); return P
def rope_belt(F,z=.995,col=L3,ends=True):
    for o in(.007,-.007): F.suit.tube([F.B.torso(a,z+o+.003*math.sin(a*14),.024-.012*F.bk(a)+.002*math.cos(a*14)) for a in F.B.A[::1]],.0062,col,F.wB,5)
    if ends:
        q=F.coat(.22,z,.026); [F.suit.tube(curve([q,q-Y*.012-Z*.05+X*x*.5,F.coat(.22,z-l,.034)+X*x],9),.0052,col,F.wS,5,False) for x,l in((-.012,.22),(.014,.28))]
        for x,l in((-.012,.22),(.014,.28)): F.suit.stud(F.coat(.22,z-l,.034)+X*x,-Z,.011,col,F.wS(F.coat(.22,z-l,.034)),1.2,7)
        slab(F.suit,q,-Y,Z,.017,.015,.010,col,F.wB)
def vest(F,col,trim,z0=1.0,g=.014,yoke=True,front=None):
    """a sleeveless jerkin closed in front; front='lace' or 'button'"""
    sh,B=F.suit,F.B; zs=F.zsh; sh.sign=F.axis; top=lambda a:zs+(.012 if abs(wrap(a))>pi/2 else 0)-.105/(1+math.exp(-(min(abs(wrap(a)),pi-abs(wrap(a)))-1.06)/.10)); s=lambda a,z,o=0.:chest(F,a,z,g+.003+o-.004*F.bk(a))
    for x in((-1.54,1.54),(pi-1.54,pi+1.54)): sh.plate(lambda u,v:(lambda a:s(a,lerp(z0,top(a),v)))(lerp(*x,u)),F.wT,24,10,col,trim,rim=.010,lift=.002)
    if yoke: F.mantle(lambda a:lerp(12,40,math.sin(a)**2),col,trim,seg=44,n=5,off=g+.010)
    zz=np.linspace(z0+.045,zs-.05,6)
    if front: ribbon(sh,[s(0,z,.004) for z in np.linspace(z0+.01,zs-.03,10)],F.axis,.018 if front=='button' else .034,.003,trim,F.wT)
    for i,z in enumerate(zz):
        p=s(0,z,.009); w=F.wT(p)
        if front=='button': sh.stud(p,-Y,.0075,M1,w,.6,8)
        if front=='lace':
            for k in(1,-1): sh.tube([p+X*k*.022+Z*.012,p-Y*.004,p-X*k*.022-Z*.012],.0030,L2,w,4,False); sh.stud(p+X*k*.023+Z*.012,-Y,.0048,M1,w,.5,6)
def collar(F,col,trim=None,h=.030,g=.018,lean=.004):
    sh=F.suit; sh.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]]); sh.plate(lambda u,v:(lambda a:F.ell(a,g+lean*v,lerp(F.zc-.010,F.zc+h-.016*peak(a,.55),v)))(u*2*pi),F.wN,28,2,col,trim or col,rim=.006,closed=True)
def scarf(F,col,knot=True,big=1.):
    """a kerchief wound round the neck, its point hanging in front"""
    sh=F.suit; sh.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]-.05]); wn=lambda p:(lambda k:{'PT_Neck':.35+.3*k,'PT_Spine3':.65-.3*k})(step((p[2]-F.zc+.02)/.05))
    for z0,z1,g0,g1,ph in((F.zc-.040,F.zc+.026,.078*big,.034,.6),(F.zc-.012,F.zc+.046,.058*big,.022,2.6)): sh.plate(lambda u,v:(lambda a:F.ell(a,(lerp(g0,g1,v**.8)+.010*math.sin(pi*v))*(1-.25*F.bk(a))+.004*math.cos(5*a+ph),lerp(z0-.034*peak(a,1.)+.006*math.sin(2*a+ph),z1,v)))(u*2*pi),wn,26,3,col,col,rim=.008,lift=.0015,thick=.005,closed=True,only='bottom')
def cape_hood(F,col,trim,end=(-14,20)):
    """a shoulder cape with its hood thrown back"""
    F.mantle(lambda a:lerp(end[0],end[1],math.sin(a)**2)+2*math.sin(5*a+.5),col,trim,seg=52,n=6,off=.030)
    r=lambda a:.016+.030*F.bk(a); G=[]
    for i in range(9): e=2*pi*i/8; G.append([F.ell(a,.026+r(a)*(1+math.cos(e))+.003*math.cos(6*a),F.zc+.004+r(a)*.9*math.sin(e)-.030*F.bk(a)+.010*(1-F.bk(a))) for a in circle(36)])
    F.suit.grid(G,col,lambda p:{'PT_Neck':.4,'PT_Spine3':.6},True)
def fur(F,G,col,wt,r=.014,L=.034):
    """tufts along a line of (point, outward)"""
    for i,(p,n_) in enumerate(G): n_=unit(n_); hook(F.suit,p-n_*r*.35,unit(n_*.30-Z*.95+np.array([.35*math.sin(i*2.4),.35*math.cos(i*1.7),0])),-n_,r*(1+.2*math.sin(i*5.1)),L*(1+.30*math.sin(i*3.3)),col,wt(p) if callable(wt) else wt,5)
# ================================================================ arms and legs
def arms(F,col,style='long',cuff=None,puff=.0,glove=None,g=.007):
    """long, rolled (bare below the elbow) or wide sleeves; glove: the colour of work gloves"""
    B,J,sh=F.B,F.J,F.suit; hx=abs(J['LeftHand'][0]); ex=abs(J['LeftForeArm'][0]); cu=cuff or col
    for l in F.limbs():
        ax=l.armax(l.f,l.h); q1={'long':.97,'wide':.97,'rolled':.16}[style]
        sh.grid([[l.upper(t,q,g+puff*math.sin(pi*min(max(q,0),1))**.7+.003*math.sin(q*20+t)+.002*math.cos(4*t+q*9)) for t in circle(22)] for q in np.linspace(.07,1.03,10)],col,F.wT,True)
        fg=lambda t,q:g+.002+puff*.5*math.sin(pi*min(max(q,0),1))+.0035*math.sin(q*24+1.3*t)*(1-q)
        if style=='wide':
            fg=lambda t,q:g+.004+(.058*max(q,0)**1.6)*(1-.75*math.cos(t))
        rows=[[l.fore(t,q,fg(t,q)) for t in circle(22)] for q in np.linspace(-.03,q1,9 if style!='rolled' else 4)]
        if style=='wide': rows+=[[l.fore(t,q1-.03,fg(t,q1)-.006) for t in circle(22)],[l.fore(t,q1-.35,.004) for t in circle(22)]]
        sh.grid(rows,(lambda i,j:cu if i>=7 else col) if style=='wide' else col,lambda p:l.wEl if abs(p[0])<ex+.012 else l.wFo,True)
        if style=='long': ribbon(sh,[l.fore(t,.92,g+.003) for t in circle(20)],ax,.034,.005,cu,l.wFo,True)
        if style=='rolled':
            for q,r in((.13,.0125),(.055,.0115)): sh.tube([l.fore(t,q+.012*math.sin(t+l.k),g+.006) for t in circle(22)],r,cu,l.wFo,7)
        if glove: l.cuff(glove,glove,.014,-.075)
    x1=ex+.020
    ay,az=J['LeftArm'][1:]; under=lambda p:np.array([p[0],ay+(p[1]-ay)*.94,az+(p[2]-az)*.94])   # fills the armhole from beneath, a little inside the shirt
    later(F,'cloth_00_body',col,under,lambda p:.125<abs(p[0])<F.xsh+.09 and p[2]>1.20,True)
    if style=='rolled': later(F,'naked_body_01',None,None,lambda p:x1<abs(p[0])<hx+.004)
    x0=hx-(.012 if glove else .004); later(F,'cloth_00_gauntlets' if glove else BARE,glove,None,lambda p:abs(p[0])>x0)
def feet(F,hose,shoe,kind='shoe',trim=L2,wrapcol=None,top=None):
    """shoe, boot (tall) or wrap (bound shins). Trousers and feet are the body's own"""
    sh=F.suit
    for l in F.limbs():
        if kind=='boot': l.boot(shoe,shoe,trim,top or F.kz-.085,.006,.055)
        else: l.boot(shoe,shoe,trim,.215,.005,.034)
        if kind=='wrap':
            for ph in(0,pi): ribbon(sh,[l.shin(t+ph,lerp(.20,F.kz-.110,t/(4*pi)),.0085) for t in np.linspace(0,4*pi,25)],l.shinax,.030,.004,wrapcol or C2,l.wLo)
def legs(F,hose,shoe,zmax=.90): later(F,'cloth_00_legs',hose,None,lambda p:.17<p[2]<zmax); later(F,'cloth_00_boots',shoe,None,lambda p:p[2]<.165)
def knees(F,col,trim):
    for l in F.limbs(): F.suit.sign=l.legax; F.suit.plate(lambda u,v:(lambda x,y:l.leg(x*1.05,F.kz+.005+y*(.060-.012*x*x),.013+.012*(1-y*y)*(1-.4*x*x)))(2*u-1,2*v-1),l.wKn,8,5,col,trim,rim=.010,lift=.003,thick=.005,solid=True)
def bracers(F,col,trim,q0=.16,strap_=M2):
    for l in F.limbs():
        sh=F.suit; sh.sign=ax=l.armax(l.f,l.h); sh.plate(lambda u,v:(lambda t:l.fore(t,lerp(q0,.88,v),.015+.006*(1-v)))(lerp(-2.75,2.75,u)),l.wFo,18,4,col,trim,rim=.012,lift=.003,solid=True)
        for q in(.34,.68): ribbon(sh,[l.fore(t,q,.018+.004*(1-q)) for t in circle(13)],ax,.018,.004,trim,l.wFo,True); p=l.fore(-.9,q,.028); sh.stud(p,p-ax(p),.007,strap_,l.wFo,seg=6)
# ================================================================ things at the belt
def at_hip(F,a,z=.985,off=.034):
    q=F.B.torso(a,z,off); n=unit((q-F.axis(q))*np.array([1,1,0])); return q,n,np.cross(Z,n),F.wS(q-Z*.06)
def hammer(F,a):
    sh=F.suit; q,n,b,w=at_hip(F,a); q=q+n*.010; sh.tube([q+Z*.030,q-Z*.220+b*.012],.0085,L3,w,7,False); c=q+Z*.040; ribbon(sh,[q+n*.012+b*.022,q+n*.018,q+n*.012-b*.022],lambda p:q-n*.05,.022,.004,L2,w)
    G=[[c+b*x+n*y*r+Z*z*r for y,z in((1,.8),(.8,1),(-.8,1),(-1,.8),(-1,-.8),(-.8,-1),(.8,-1),(1,-.8))] for x,r in((-.052,.016),(-.048,.021),(-.022,.021),(-.016,.016),(.016,.016),(.026,.019),(.056,.006))]; sh.grid(G,M2,w,True); sh.cap(G[0],M2,w); sh.cap(G[-1],M2,w)
def tongs(F,a):
    sh=F.suit; q,n,b,w=at_hip(F,a)
    for k in(1,-1): sh.tube(curve([q+b*k*.014+Z*.05,q+b*k*.012-Z*.05,q-b*k*.004-Z*.150,q-b*k*.022-Z*.185,q-b*k*.004-Z*.225],12)+n*.004*k,.0056,M2,w,6,False)
    sh.stud(q-Z*.143+n*.006,n,.010,M2,w,.6,7)
def keys(F,a,n_=4):
    sh=F.suit; q,n,b,w=at_hip(F,a,.975,.036); c=q-Z*.030; sh.tube([c+b*.022*math.cos(t)+Z*.022*math.sin(t) for t in circle(14)],.0030,M1,w,5)
    for i in range(n_):
        x=(i-(n_-1)/2)*.5; d=unit(-Z+b*x*.7+n*.10); o=c+d*.022+n*(.004+.002*(i%2)); e=o+d*(.050+.008*(i%2)); s=unit(np.cross(d,n)); m=M1 if i%2 else M2
        sh.tube([o,e],.0034,m,w,5,False); [slab(sh,e-d*y+s*.007,n,Z,.008,.0035,.003,m,w,4.,8) for y in(.004,.016)]
def book(F,a,col=L1,edge=C2):
    sh=F.suit; q,n,b,w=at_hip(F,a,.960,.030); c=q-Z*.050
    for d0,d1,k,m in((.000,.008,1.,col),(.008,.034,.93,edge),(.034,.042,1.,col)): slab(sh,c+n*d0,n,Z,.052*k,.072*k,d1-d0,m,w,9.,16)
    for z in(.040,-.040): ribbon(sh,[c+Z*z+b*.052,c+Z*z+b*.050+n*.044,c+Z*z-b*.050+n*.044,c+Z*z-b*.052],lambda p:c+n*.01+Z*z,.010,.003,M1,w)
    sh.tube([c+Z*.066+n*.02,q+Z*.040],.004,L2,w,5,False)
def coil(F,a,col=L3,z=.955,r=.062):
    sh=F.suit; q,n,b,w=at_hip(F,a,z,.040); c=q-Z*.055
    for i in range(4): sh.tube([c+n*(.004+.006*(i%2))+(b*math.cos(t)*.8+Z*math.sin(t)*1.15)*(r-.009*i)+n*.003*math.sin(t*3+i) for t in circle(18)],.0068,col,w,5)
    ribbon(sh,[c+Z*.085+n*.0,c+Z*.055+n*.020,c+Z*.020+n*.004],lambda p:c-n*.05,.018,.004,L2,w)
def ladle(F,a):
    sh=F.suit; q,n,b,w=at_hip(F,a); sh.tube(curve([q+Z*.030-n*.004,q+Z*.040+n*.008,q-Z*.02+n*.008,q-Z*.190+n*.010],12),.0046,L3,w,6,False); c=q-Z*.205+n*.022; sh.grid([[c+(b*math.cos(t)+Z*math.sin(t))*.030*math.cos(e)+n*.024*-math.sin(e) for t in circle(12)] for e in(1.45,1.0,.5,0,)]+[[c+(b*math.cos(t)+Z*math.sin(t))*.026+n*.001 for t in circle(12)],[c+(b*math.cos(t)+Z*math.sin(t))*.006-n*.012 for t in circle(12)]],L3,w,True)
def vial(F,a,col,z=.975):
    sh=F.suit; q,n,b,w=at_hip(F,a,z,.040); c=q-Z*.040; rg=lambda r,z_:[c+(n*math.cos(t)+b*math.sin(t))*r+Z*z_ for t in circle(9)]
    sh.grid([rg(r,z_) for r,z_ in((.003,-.032),(.014,-.028),(.017,-.012),(.014,.008),(.007,.016),(.007,.022))],col,w,True); sh.grid([rg(r,z_) for r,z_ in((.009,.018),(.010,.024),(.009,.034),(.002,.035))],L2,w,True); sh.tube(rg(.0165,-.010),.0022,M1,w,4)
def satchel(F,a,col=L1,flap=L2,strap_=L2):
    """a bag at the hip on a strap over the other shoulder"""
    B,sh=F.B,F.suit; k=1 if a>0 else -1; zs=F.zsh
    for a0,a1 in((-k*.98,a*.96),(k*(pi+.95),k*(pi-(pi-abs(a))))): ribbon(sh,[B.torso(lerp(a0,a1,t),lerp(zs+.018,.985,t),.028-.004*F.bk(lerp(a0,a1,t))) for t in np.linspace(0,1,16)],F.axis,.032,.005,strap_,F.wT)
    q,n,b,w=at_hip(F,a,.950,.036); c=q-Z*.045; slab(sh,c,n,Z,.085,.072,.052,col,w,5.,20); slab(sh,c+Z*.022+n*.004,n,Z,.089,.052,.054,flap,w,5.,20); [sh.stud(c+b*x-Z*.018+n*.060,n,.008,M1,w,.6,7) for x in(-.040,.040)]
# ================================================================ headgear
class Head:
    """The skull as a surface: at(a,z,off)"""
    def __init__(s,F):
        s.F,s.c,s.H=F,F.hc,F.hat; s.J=F.J['Head'][2]; s.hr=F.hr+np.array([.004,.006,0]); s.zt=F.zt+.006; s.zb=s.J+.164; s.w=F.wH; s.H.sign=lambda p:np.array([s.c[0],s.c[1],min(p[2],s.zb)])
        s.zs=np.linspace(s.J-.06,s.zb+.02,14); s.A=circle(48); bv=F.B.base['head_01']['bvh']; R=[]
        for z in s.zs:
            q=[(lambda d,h:np.linalg.norm(np.array(h)-np.array([s.c[0],s.c[1],z])) if h else np.nan)(d,bv.ray_cast(Vector((s.c[0]+d[0]*.3,s.c[1]+d[1]*.3,z)),Vector((-d[0],-d[1],0)),.3)[0]) for d in[(math.sin(a),-math.cos(a)) for a in s.A]]; q=np.array(q); q[np.isnan(q)]=np.nanmedian(q); R.append(smooth(q,2))
        s.R=smooth(np.array(R),2,False)
    def skin(s,a,z,g):
        """the head itself, below the brow"""
        i=np.clip((z-s.zs[0])/(s.zs[-1]-s.zs[0])*13,0,12.999); k=int(i); r=[np.interp(a%(2*pi),s.A,q,period=2*pi) for q in s.R[k:k+2]]; r=r[0]*(1-i+k)+r[1]*(i-k)+g; return np.array([s.c[0]+math.sin(a)*r,s.c[1]-math.cos(a)*r,z])
    def at(s,a,z,g=0.):
        if z<s.zb: k=step((s.zb-z)/.035); return s.over(a,z,g)*(1-k)+s.skin(a,z,g)*k
        return s.over(a,z,g)
    def over(s,a,z,g):
        hz=s.zt-s.zb; t=min(max((z-s.zb)/hz,0),1); r=max(1-t**2.05,0)**(1/2.05); dn=max(s.zb-z,0)/.18; return np.array([s.c[0]+math.sin(a)*(s.hr[0]*(1-.10*dn)*r+g*max(r,.12)),s.c[1]-math.cos(a)*(s.hr[1]*(1-(.16*dn if math.cos(a)<0 else .03*dn))*r+g*max(r,.12)),z+g*t])
    def crop(s,low=.045,g=.009,front=1.28,top=.055):
        """cropped hair from the temples round the back"""
        edge=lambda a:s.J+low+.045*(1-step((min(a,2*pi-a)-front)/.8))+.006*math.sin(a*23)*math.sin(a*7); s.H.plate(lambda u,v:(lambda a:s.at(a,lerp(edge(a),s.zb+top,v),g+.003*math.cos(a*23+2*math.sin(a*3))*(1-.5*v)-.004*(1-v)))(lerp(front,2*pi-front,u)),s.w,60,5,HAIR,HAIR,rim=.006,lift=.001,thick=.004,solid=True)
    def fringe(s,g=.010,z=.052):
        """parted hair showing in front of a kerchief"""
        s.H.plate(lambda u,v:(lambda a:s.at(a,lerp(s.zb+.018-.080*abs(a/1.45)**1.7,s.zb+z+.02,v),g+.002*math.cos(a*15)-.005*bump(a,.05)))(lerp(-1.45,1.45,u)),s.w,24,3,HAIR,HAIR,rim=.005,lift=.001,thick=.004,solid=True)
    def braid(s,side=.0,z1=1.20,n=8):
        F=s.F; P=curve([s.at(pi,s.J+.055,.004),s.at(pi,s.J-.01,.022)]+[F.B.torso(pi+side*t,lerp(F.zsh+.035,z1,t),.034+.018*(1-t)) for t in(0.,.33,.66,1.)],n*4+1); R=[(.0165+.0050*abs(math.sin(pi*i/4+.3)))*(1-.35*(i/(n*4))**2) for i in range(n*4+1)]
        w=lambda p:(lambda k:{'PT_Head':k*.8,'PT_Neck':.2*k+.3*(1-k),'PT_Spine3':.7*(1-k)})(step((p[2]-F.zsh)/.13)); horn(s.H,P,R,HAIR,w,8); s.H.tube([P[-3]+(X*math.cos(t)+Y*math.sin(t))*.015 for t in circle(8)],.004,C1,w,4); horn(s.H,[P[-1]+Z*.01,P[-1]-Z*.015,P[-1]-Z*.040],[.012,.015,.003],HAIR,w,7)
    def bun(s,r=.040): c=s.at(pi,s.J+.105,.022); G=[[c+(X*math.cos(t)+Z*math.sin(t))*r*math.cos(e)*(1+.06*math.cos(5*t))+Y*r*.8*math.sin(e) for t in circle(14)] for e in np.linspace(-.7,1.5,7)]; s.H.grid(G,HAIR,s.w,True); s.H.cap(G[-1],HAIR,s.w)
    def dome(s,col,trim,edge,g=.012,puff=None,seg=40,rows=9,rim=.010):
        """a close cap; edge(a) is the height of its brim"""
        p=puff or (lambda a,v:0.); s.H.plate(lambda u,v:(lambda a:s.at(a,lerp(edge(a),s.zt-.0006,math.sin(v*pi/2)),g+p(a,v)))(u*2*pi),s.w,seg,rows,col,trim,rim=rim,lift=.002,thick=.005,closed=True,only='bottom'); s.H.stud(s.at(0,s.zt-.0006,g)*np.array([0,0,1])+np.array([s.c[0],s.c[1],-.002]),Z,.012+.10*g,col,s.w,.5,9)
    def low(s,front,back): return lambda a:s.zb+lerp(front,back,step((abs(wrap(a))-.7)/1.3))
def kerchief(F,col,braid=False,bun=False,fringe=True):
    h=Head(F); H=h.H
    h.crop(.03)
    if fringe: h.fringe()
    if bun: h.bun()
    if braid: h.braid()
    h.dome(col,col,h.low(.058,-.095),.015,lambda a,v:.0025*math.sin(7*a+3*v)*(1-v)); q=h.at(pi,h.zb-.075,.020)
    slab(H,q,Y,Z,.017,.014,.016,col,h.w); [H.plate(lambda u,v:q+Y*(.010+.016*v)+X*k*(.010+.030*v+(.014+.012*v)*(2*u-1))-Z*(.085*v),h.w,3,4,col,col,rim=.003,lift=.0005,thick=.003,solid=True) for k in(1,-1)]
def straw(F,braid=False):
    """a wide straw hat with a cloth band"""
    h=Head(F); H=h.H; h.crop(-.005 if braid else .045); 
    if braid: h.fringe(z=.03); h.braid(.25)
    c,hr=h.c,h.hr+np.array([.012,.014,0]); z0=h.zb+.030; zt=h.zt+.042; M=48; tt=circle(M); rg=lambda k,z,g=0.:[np.array([c[0]+math.sin(t)*(hr[0]*k+g),c[1]+.004-math.cos(t)*(hr[1]*k+g),z+(-.016*(g/.12)*abs(math.sin(t))**2+.010*math.sin(2*t+.6)*(g/.12)+.005*math.sin(5*t)*(g/.12))]) for t in tt]
    prof=[(.04,zt),(.45,zt-.002),(.74,zt-.012),(.90,zt-.030),(.97,zt-.055),(1.,z0+.012)]; G=[rg(k,z) for k,z in prof]
    for i in range(9): g=.004+.118*i/8; G.append(rg(1.,z0-.022*(i/8)**1.5+(.0022 if i%2 else 0),g))
    G+=[rg(1.,z0-.028,.121),rg(1.,z0-.024,.08),rg(1.,z0-.008,.02),rg(.97,z0+.02)]; H.grid(G,L3,h.w,True); H.cap(G[0],L3,h.w)
    H.sign=lambda p:np.array([c[0],c[1],p[2]]); ribbon(H,rg(1.,z0+.018,.001),H.sign,.026,.004,C1,h.w,True)
def wool_cap(F):
    h=Head(F); h.crop(); h.dome(C1,C1,lambda a:h.zb+.035-.02*F.bk(a),.014,lambda a,v:.016*math.sin(pi*v)*(1+.8*F.bk(a))+.002*math.sin(9*a))
    for z,r in((.036,.013),(.050,.011)): h.H.tube([h.at(a,h.zb+z-.02*F.bk(a),.017) for a in circle(34)],r,C3,h.w,6)
def cook_cap(F,braid=False):
    """a gathered linen cap"""
    h=Head(F); h.crop(.02 if braid else .045)
    if braid: h.fringe(z=.03); h.bun(.036)
    e=lambda a:h.zb+.044-.030*F.bk(a); h.dome(C1,C1,e,.014,lambda a,v:.046*math.sin(pi*v**.7)+.004*math.cos(14*a)*math.sin(pi*v)); ribbon(h.H,[h.at(a,e(a)+.012,.014) for a in circle(34)],h.H.sign,.028,.004,C1,h.w,True)
    if braid: h.H.plate(lambda u,v:(lambda a:h.at(a,e(a)-.022*(1-v)+.004,.018+.016*(1-v)+.005*math.cos(a*22)*(1-v)))(u*2*pi),h.w,88,1,C1,C1,rim=.003,lift=.0005,thick=.003,closed=True,only='bottom')
def beret(F):
    """a soft velvet cap with a badge and a feather"""
    h=Head(F); h.crop(.03); c=h.c; e=lambda a:h.zb+.040-.012*F.bk(a); H=h.H
    tilt=lambda p:p+Z*(.16*(p[0]-c[0]))+X*.010; rg=lambda k,z,f=0.:[tilt(np.array([c[0]+math.sin(t)*h.hr[0]*k*(1+f*math.cos(12*t)),c[1]+.006-math.cos(t)*h.hr[1]*k*(1+f*math.cos(12*t)),z])) for t in circle(48)]
    z0=h.zb+.050; H.grid([rg(k,z,f) for k,z,f in((1.03,z0-.004,0),(1.10,z0+.004,.01),(1.42,z0+.020,.015),(1.50,z0+.034,.012),(1.42,z0+.050,.008),(1.05,z0+.066,.004),(.5,z0+.074,0),(.03,z0+.074,0))],C1,h.w,True); ribbon(H,[h.at(a,e(a)+.004,.008) for a in circle(34)],H.sign,.028,.007,C2,h.w,True)
    p=h.at(.75,z0,.030); star(H,lambda x,y,g:p+unit(np.array([math.cos(.75),math.sin(.75),0]))*x+Z*y+np.array([math.sin(.75),-math.cos(.75),0])*(.004+g),.024,M1,h.w,.008); P=curve([p,p+np.array([.050,.050,.060]),p+np.array([.062,.150,.085]),p+np.array([.030,.240,.050])],12); d=np.gradient(P,axis=0)
    G=[]; [G.append([q+unit(np.cross(t,X))*y*w_+X*x for y,x in((-1,0),(0,.004),(1,0),(0,-.004))]) for q,t,w_ in zip(P,d,[.004,.014,.020,.024,.026,.027,.027,.026,.024,.020,.013,.003])]; H.grid(G,L3,h.w,True)
def goggle_cap(F):
    """the ember-smith's leather cap, goggles pushed up on the brow"""
    h=Head(F); H=h.H; h.crop(.02); h.dome(L2,L1,h.low(.040,-.030),.012); [H.tube([h.at(a,z,.0165) for z in np.linspace(h.zb+.045,h.zt-.002,8)],.0030,L1,h.w,4,False) for a in(0,pi,pi/2,-pi/2)]
    ribbon(H,[h.at(a,h.zb+.060-.03*F.bk(a),.015) for a in circle(36)],H.sign,.024,.004,L1,h.w,True)
    for k in(1,-1):
        p=h.at(k*.36,h.zb+.062,.018); n=unit(np.array([k*.30,-1,.28])); a=unit(np.cross(Z,n)); b=np.cross(n,a); rg=lambda r,o:[p+(a*math.cos(t)+b*math.sin(t))*r+n*o for t in circle(18)]
        H.grid([rg(r,o) for r,o in((.028,-.012),(.030,.010),(.031,.018),(.026,.020),(.024,.013))],M1,h.w,True); H.grid([rg(r,o) for r,o in((.0245,.012),(.016,.016),(.002,.018))],M3,h.w,True); [H.stud(p+(a*math.cos(t)+b*math.sin(t))*.029+n*.017,n,.003,M2,h.w,.6,5) for t in circle(6)]
    H.tube([h.at(k*.10,h.zb+.064,.028) for k in(-1,0,1)],.005,M1,h.w,6,False)
def miner_cap(F):
    """a hard leather cap with a candle burning on it"""
    h=Head(F); H=h.H; h.crop(.035); h.dome(L1,L2,h.low(.040,-.010),.020); c=h.c; H.tube([h.at(a,h.zb+.040-.05*step((abs(wrap(a))-.7)/1.3),.026) for a in circle(36)],.010,L2,h.w,6)
    [H.tube([h.at(a,z,.024) for z in np.linspace(h.zb+.045,h.zt-.002,8)],.0060,L2,h.w,5,False) for a in(pi/2,-pi/2,0,pi)]
    p=h.at(0,h.zb+.070,.030); slab(H,p,-Y,Z,.022,.026,.010,M1,h.w); q=p-Y*.026-Z*.010; rg=lambda r,z:[q+(X*math.cos(t)+Y*math.sin(t))*r+Z*z for t in circle(9)]; H.grid([rg(r,z) for r,z in((.004,-.004),(.020,-.002),(.022,.006),(.012,.006))],M1,h.w,True); H.grid([rg(r,z) for r,z in((.0105,.004),(.0110,.040),(.008,.044),(.002,.044))],C2,h.w,True); H.grid([rg(r,z) for r,z in((.002,.044),(.0075,.054),(.0060,.066),(.001,.084))],M3,h.w,True)
def veil(F):
    """an acolyte's veil over a white band"""
    h=Head(F); H=h.H; e=h.low(.046,-.06); h.dome(C2,C2,lambda a:h.zb+.030-.07*step((abs(wrap(a))-.6)/.8),.010); J=h.J
    def at(u,v):
        a=lerp(.62,2*pi-.62,u); d=1-v
        if v>.45: k=(v-.45)/.55; return h.at(a,lerp(h.zb-.02,h.zt-.0006,math.sin(k*pi/2)),.018)
        k=1-v/.45; p=h.at(a,h.zb-.02,.018); z=lerp(h.zb-.02,F.zsh+.005-.10*F.bk(a),k); q=F.ell(a,.050+.045*F.bk(a),z); m=step(k*1.3); f=.007*math.cos(a*9)*k; o=np.array([math.sin(a),-math.cos(a),0]); return np.array([lerp(p[0],max(min(q[0],.125),-.125),m),lerp(p[1],q[1],m),z])+o*f
    w=lambda p:(lambda k:{'PT_Head':k,'PT_Neck':.4*(1-k),'PT_Spine3':.6*(1-k)})(step((p[2]-F.zsh)/.17)); H.sign=lambda p:np.array([h.c[0],h.c[1],min(p[2],h.zb)]); H.plate(at,w,34,14,C1,M1,rim=.009,lift=.002,thick=.004,solid=True)
# ================================================================ the outfits: cloth1 the main colour, cloth2 linen, cloth3 trousers or skirt
def body(F,col,z0=.93,mail=None): F.shirt(col,z0,mail,40,13)
def smith(F):
    f=F.sex=='Female'; body(F,C2); collar(F,C2,h=.022)
    F.flap(-3.10,3.10,.80,.0,C2,C2,30,4,fold=.010)
    apron(F,F.coat,F.kz-.04,L1,L2,1.02,1.0,F.zsh-.085,.020); leather_belt(F,1.0,.050,L2,M2,.012)
    sh=F.suit; sh.sign=F.axis; sh.plate(lambda u,v:F.coat(lerp(-.42,.42,u),lerp(.76,.86,v),.026),F.wS,8,3,L2,L1,rim=.008,lift=.002,thick=.004)   # a pocket, with a punch and a rag in it
    q=F.coat(.24,.86,.030); sh.tube([q-Z*.03,q+Z*.045],.006,M2,F.wS,6,False); q=F.coat(-.22,.86,.030); sh.plate(lambda u,v:q+X*(.036*(2*u-1)*(1-.3*v))+Z*(.035-.085*v)-Y*(.004+.012*v),F.wS,4,4,C1,C1,rim=.004,lift=.001,thick=.004,solid=True)
    hammer(F,-1.40); tongs(F,1.45); arms(F,C2,'rolled',glove=L2); feet(F,C3,L2,'boot',L1); legs(F,C3,L2); kerchief(F,C1,braid=f)
def embersmith(F):
    """Old Ansgar: scorched leather, brass, and embers in the seams"""
    sh=F.suit; body(F,C2); collar(F,L2,M1,.040,.022,.010)
    for k in(1,-1): x=sorted((k*.62,k*3.08)); F.flap(*x,F.kz-.02,.004,C1,M1,18,6,flare=.15,fold=.016)
    vest(F,C1,M1,.99,.013); apron(F,F.coat,F.kz-.09,L1,M1,.80,1.0,F.zsh-.080,.026,point=.05); leather_belt(F,1.0,.062,L2,M1,.018); sh.sign=F.axis
    for z,h in((.70,.030),(.86,.030)): sh.plate(lambda u,v:F.coat(lerp(-.70,.70,u),z+h*(v-.5),.034),F.wS,12,1,M2,M2,rim=.004,lift=.002,thick=.004); [sh.stud(F.coat(a,z,.038),F.coat(a,z,.04)-F.axis(F.coat(a,z,0)),.006,M1,F.wS(F.coat(a,z,0)),.6,6) for a in np.linspace(-.6,.6,6)]
    crack=lambda pts,s:sh.tube(curve([s(x,z) for x,z in pts],len(pts)*3),.0042,M3,F.wS,4,False)
    for k in(1,-1):
        crack([(k*.10,.96),(k*.16,.93),(k*.12,.905),(k*.20,.885)],lambda x,z:F.coat(x,z,.030)); crack([(k*.20,.83),(k*.32,.80),(k*.26,.76),(k*.40,.725)],lambda x,z:F.coat(x,z,.030)); crack([(k*.08,.67),(k*.18,.62),(k*.10,.57),(k*.22,.52)],lambda x,z:F.coat(x,z,.030))
    p=F.B.torso(0,1.19,.026)   # an anvil and flame, the forge's sign
    slab(sh,p,-Y,Z,.044,.044,.008,M1,F.wT(p),2.); sh.sign=F.axis; [sh.tube(curve([p-Y*.012+X*x0+Z*z0,p-Y*.014+X*x1+Z*z1,p-Y*.012+X*x2+Z*z2],8),.0050,M3,F.wT(p),5,False) for x0,z0,x1,z1,x2,z2 in((-.004,-.028,-.022,-.002,-.004,.030),(.004,-.028,.020,-.006,.008,.014))]
    [vial(F,a,M3) for a in(-1.05,-1.30,-1.55)]; hammer(F,1.35); arms(F,C2,'long',glove=L2); bracers(F,L1,M1,.10,M3)
    l=next(F.limbs()); sh.sign=l.copax   # one shoulder guarded against sparks
    for u0,u1,g,sp,nv in((.60,1.14,.004,82,1),(.28,.84,.010,88,1),(-.50,.50,.016,98,4)): sh.plate(lambda u,v:l.cop(lerp(u0,u1,v),math.radians(lerp(-sp,sp,u)),g+.004*v,.112,.006),l.wSh,12,nv,L1,M1,rim=.010,lift=.0035,solid=True)
    feet(F,C3,L2,'boot',M1); knees(F,L1,M1); legs(F,C3,L2); goggle_cap(F)
def clergy(F):
    """a long pale robe, a stole with the fort's star, a rope belt"""
    sh=F.suit; at=gown(F,.07,.150,.020,10); w=wGown(F); body(F,C1,.98); skirt(F,at,.075,C1,M1,band=.022); F.mantle(lambda a:lerp(-10,14,math.sin(a)**2),C2,M1,seg=56,n=7,off=.030,side=.014); collar(F,C2,M1,.030,.020)
    rope_belt(F,.995,L3); sh.sign=F.axis; O=.034
    for k in(1,-1):
        f=lambda u,v:(lambda z,x:(lambda a:at(a,z,.012) if z<1.0 else F.B.torso(a,z,.023+.014*step((z-1.18)/.08)))(k*(x/(.17+.30*max(.9-z,0)*.6))))(lerp(.34,F.zsh-.02,v),.030+.066*u+.012*max(.9-lerp(.34,F.zsh-.02,v),0))
        sh.plate(f,w,4,20,C3,M1,rim=.009,lift=.002,thick=.004,solid=True)
        p=f(.5,.09); star(sh,lambda x,y,g:p+X*x+Z*y-Y*(.005+g),.028,M1,w(p),.006); [sh.tube([f(x,0)+Z*.004,f(x,0)-Z*.030-Y*.002],.0028,M1,w,4,False) for x in(.1,.3,.5,.7,.9)]
    p=F.B.torso(0,F.zsh-.150,.046); star(sh,lambda x,y,g:p+X*x+Z*y-Y*g,.036,M1,F.wT(p),.010)
    for k in(1,-1): sh.tube(curve([p+Z*.030,F.B.torso(k*.28,F.zsh-.06,.046),F.ell(k*.8,.052,F.zc+.002),F.ell(k*2.,.040,F.zc+.02)],14),.0030,M1,F.wT,4,False)
    book(F,-1.35,L1,C2); arms(F,C1,'wide',M1); feet(F,C1,L1); legs(F,C1,L1,.5)
    if F.sex=='Female': veil(F)
def dress(F,bib=False,puff=.012,lace=True,sleeves='rolled',tools=(),z0=.115,ap=C2,cross=None,hem=None):
    """a laced bodice and a full skirt under an apron"""
    at=gown(F,z0); w=wGown(F); body(F,C2,.98); skirt(F,at,z0,C3,hem or C1); vest(F,C1,L2,1.0,.012,False,'lace' if lace and not bib else None)
    F.suit.tube([F.ell(a,.016,F.zc+.012+.003*math.cos(a*12)) for a in circle(48)],.0065,C2,F.wN,5)
    apron(F,at,z0+.17,ap,cross or ap,.86,1.0,F.zsh-.085 if bib else None,.014,w); sash(F,1.0,.036,cross or ap,True,.010); [t(F) for t in tools]; arms(F,C2,sleeves,puff=puff); feet(F,C2,L1); legs(F,C2,L1,.5)
def farmer(F):
    if F.sex=='Female': dress(F,tools=(lambda F:F.pouch(-1.30,.945,.040,.044,.030,L1,L2,M1),)); scarf(F,C1,big=.85); straw(F,True); return
    body(F,C2); F.flap(-3.10,3.10,.80,0.,C2,C2,30,4,fold=.012); vest(F,C1,L2,.985,.014,True,'button'); scarf(F,L1 if 0 else C3); leather_belt(F,.995,.040,L1,M2,.006); F.pouch(-1.25,.945,.042,.048,.034,L1,L2,M1)
    q,n,b,w=at_hip(F,1.35); sh=F.suit; sh.tube([q+Z*.02+n*.006,q-Z*.085+n*.006],.0095,L3,w,7,False)   # a sickle
    P=curve([q-Z*.085,q-Z*.12+b*.035,q-Z*.175+b*.050,q-Z*.235+b*.012,q-Z*.255-b*.060],14)+n*.006; T=np.gradient(P,axis=0); sh.grid([[p+unit(np.cross(n,t))*y*s_+n*x for y,x in((-.011,0),(0,.0028),(.011,0),(0,-.0028))] for p,t,s_ in zip(P,T,[.6,.7,.8,.9,1,1,1,1,1,.95,.85,.65,.4,.08])],M2,w,True)
    arms(F,C2,'rolled'); feet(F,C3,L1,'wrap',L2,C2); knees(F,L1,L2); legs(F,C3,L1); straw(F)
def groom(F):
    body(F,C2); vest(F,L1,L2,.985,.015,True,'lace'); [F.flap(*sorted((k*.12,k*3.06)),.80,.008,L1,L2,16,3,fold=.006,flare=.12) for k in(1,-1)]; scarf(F,C1); leather_belt(F,.995,.044,L2,M1,.010); coil(F,-1.35); F.pouch(1.25,.945,.040,.044,.032,L2,L1,M1)
    q,n,b,w=at_hip(F,2.05); slab(F.suit,q-Z*.06,n,Z,.022,.045,.020,L3,w,4.); slab(F.suit,q-Z*.06+n*.020,n,Z,.019,.041,.014,C2,w,4.)   # a brush
    arms(F,C2,'long',L2,.006); bracers(F,L2,L1,.34); feet(F,C3,L2,'boot',L1,top=F.kz-.055); legs(F,C3,L2)
def kitchen(F):
    if F.sex=='Female': dress(F,True,tools=(lambda F:ladle(F,1.35),lambda F:keys(F,-1.35,3)),ap=C1); cook_cap(F,True); return
    body(F,C2); F.flap(-3.10,3.10,.80,0.,C2,C2,30,4,fold=.012); collar(F,C2,h=.020); scarf(F,C3,big=.8); apron(F,F.coat,F.kz-.06,C1,C1,1.10,1.0,F.zsh-.080,.018,rim=.006); sash(F,1.0,.030,C1,True,.014); ladle(F,1.35)
    q=F.coat(-.75,.96,.036); F.suit.sign=F.axis; F.suit.plate(lambda u,v:F.coat(-.75+.20*(2*u-1),lerp(.76,.99,v),.030),F.wS,5,5,C3,C2,rim=.012,lift=.001,thick=.004,solid=True)   # a cloth over the string
    arms(F,C2,'rolled'); feet(F,L2,L1); legs(F,L2,L1); cook_cap(F)
def innkeeper(F):
    dress(F,puff=.030,tools=(lambda F:keys(F,-1.20,5),lambda F:F.pouch(1.30,.945,.042,.046,.032,L1,L2,M1)),cross=C3,hem=M1); kerchief(F,C1,bun=True)
def steward(F):
    """a long coat with a fur collar over a buttoned doublet, and a chain of office"""
    sh=F.suit; body(F,C2); sh.sign=F.axis; collar(F,C2,M1,.034,.018,.006); s=lambda a,z,o=0.:F.B.torso(a,z,.016+o-.005*F.bk(a))
    F.flap(-.95,.95,.80,.004,C2,M1,12,3,fold=.006)
    for k in(1,-1):
        sh.sign=F.axis; x=sorted((k*.42,k*3.13)); F.flap(*x,F.kz+.02,.014,C1,M1,18,7,flare=.13,fold=.012); z1=lambda a:F.zsh-.02-.09/(1+math.exp(-(min(abs(a),pi-abs(a))-1.06)/.10)); x2=sorted((k*.42,k*1.54)); sh.plate(lambda u,v:(lambda a:s(a,lerp(.98,z1(a),v),.004))(lerp(*x2,u)),F.wT,10,7,C1,M1,rim=.010,lift=.002)
    sh.plate(lambda u,v:(lambda a:s(a,lerp(.98,F.zsh+.005-.09*step((abs(a-pi)-1.0)/.3),v),.004))(lerp(pi-1.54,pi+1.54,u)),F.wT,18,7,C1,C1,rim=.008,lift=.001)
    [sh.stud(s(0,z,.0),-Y,.0075,M1,F.wT(s(0,z)),.6,8) for z in np.linspace(1.05,F.zsh-.07,7)]; leather_belt(F,.995,.034,L2,M1,.010)
    at=F.mantle(lambda a:lerp(2,30,math.sin(a)**2)-14*peak(a,.75),L3,L3,seg=52,n=6,off=.026)   # the fur collar
    G=[]; [G.append((at(a/(2*pi),v),at(a/(2*pi),v)-np.array([0,F.B.C(F.zsh),F.zsh-.06]))) for r,v in enumerate((.06,.28,.50,.74)) for a in circle(46)+r*.07]; fur(F,G,L3,F.wT)
    P=curve([F.ell(2.4,.052,F.zc+.012),F.ell(1.5,.062,F.zc-.012),F.B.torso(.75,F.zsh-.03,.060),F.B.torso(.30,F.zsh-.135,.050),F.B.torso(0,F.zsh-.175,.040),F.B.torso(-.30,F.zsh-.135,.050),F.B.torso(-.75,F.zsh-.03,.060),F.ell(-1.5,.062,F.zc-.012),F.ell(-2.4,.052,F.zc+.012)],56)
    for i,p in enumerate(P): n=unit(p-np.array([0,F.B.C(1.3),F.zsh-.10])); slab(sh,p,n,Z,.0115 if i%2 else .0070,.0085,.006,M1,F.wT(p),2.,8)
    p=F.B.torso(0,F.zsh-.215,.036); slab(sh,p,-Y,Z,.030,.030,.006,M1,F.wT(p),2.,18); star(sh,lambda x,y,g:p+X*x+Z*y-Y*(.006+g),.022,M2,F.wT(p),.006)
    keys(F,-1.15,4); F.pouch(1.10,.945,.040,.046,.034,L1,L2,M1); arms(F,C1,'long',M1,.014); feet(F,C3,L2,'boot',L1,top=.34); legs(F,C3,L2); beret(F)
def garrison(F):
    """the fort's soldiers out of armour: a quilted coat in the fort's colours. The quartermaster adds a satchel, ledger and keys"""
    f=F.sex=='Female'; sh=F.suit; F.shirt(C2,.95,(18,18,QUILT),40,13); z0=.79
    for a0,a1 in((.05,1.50),(1.60,pi-.04)):
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),z0,.006 if a0<1 else .001,C2,L2,10,3,fold=.008,flare=.10,mail=(6,18*(.985-z0),QUILT))
    for z in np.linspace(1.07,F.zsh-.075,5): p=F.coat(0,z,.004); [sh.tube([p+X*k*.034,p+X*k*.012-Y*.005,p-Y*.006],.0036,L2,F.wT(p),5,False) for k in(1,-1)]; sh.stud(p-Y*.004,-Y,.0085,M1,F.wT(p),.6,7)
    collar(F,C1,M1,.036,.020,.006)
    for l in F.limbs(): sh.sign=l.copax; sh.plate(lambda u,v:l.cop(lerp(-.50,.66+.10*(max(0,1-abs(2*u-1))-.5),v),math.radians(lerp(-80,80,u)),.012,.100),l.wSh,12,4,C1,M1,rim=.009,lift=.002,solid=True)   # blue shoulder caps
    leather_belt(F,1.0,.048,L1,M1,.006); ribbon(sh,[F.coat(.34,z,.030) for z in np.linspace(.99,.83,6)],F.axis,.034,.005,L1,F.wS)
    if f: satchel(F,-1.45); book(F,1.40,C1,C2); keys(F,.85,4); F.mantle(lambda a:lerp(4,26,math.sin(a)**2),C1,M1,seg=48,n=5,off=.018)
    else: F.pouch(-1.25,.955,.042,.046,.032,L1,L2,M1)
    arms(F,C2,'long',L2); feet(F,C3,L1,'boot',L2); legs(F,C3,L1)
    if f: beret(F)
def worker(F,kind):
    """a rough belted tunic and bound shins, and what the trade adds"""
    sh=F.suit; body(F,C2); F.flap(-3.12,3.12,.76,.004,C2,C3,34,5,fold=.014,flare=.16)
    if kind=='carter': cape_hood(F,C1,L2); rope_belt(F,.995); F.pouch(-1.25,.945,.044,.050,.036,L1,L2,M1); arms(F,C2,'long',C3); bracers(F,L1,L2,.40); feet(F,C3,L1,'wrap',L2,L3); wool_cap(F)
    if kind=='mason':
        vest(F,L1,L2,.985,.015,True,'lace'); apron(F,F.coat,.62,L1,L2,.95,1.0,None,.020); leather_belt(F,1.0,.050,L2,M2,.012); hammer(F,-1.40); scarf(F,C1,big=.85); q,n,b,w=at_hip(F,1.35); sh.tube([q+Z*.03+n*.006,q-Z*.055+n*.006],.0095,L3,w,7,False); sh.plate(lambda u,v:q+n*.010-Z*(.075+.115*v)+b*(2*u-1)*(.040*(1-v)+.002),w,4,4,M2,M2,rim=.003,lift=.0005,thick=.003,solid=True)
        arms(F,C2,'rolled',glove=L2); feet(F,C3,L2,'boot',L1); knees(F,L1,L2); wool_cap(F)
    if kind=='woodcutter':
        vest(F,L1,L2,.985,.016,False,'lace'); F.mantle(lambda a:lerp(6,30,math.sin(a)**2),L3,L3,seg=48,n=5,off=.026); O=lambda p:p-np.array([0,F.B.C(1.25),1.25])
        G,_=F.drape(lambda a:lerp(6,30,math.sin(a)**2),n=5,seg=46,off=.030); fur(F,[(p,O(p)) for i in(1,2,3,4) for p in G[i]],L3,F.wT,r=.016,L=.042)
        leather_belt(F,.995,.054,L2,M2,.012); F.pouch(-1.2,.945,.044,.048,.036,L1,L2,M1); coil(F,1.45,z=.95); arms(F,C2,'long',C2); bracers(F,L1,L2,.22); feet(F,C3,L2,'boot',L3); [fur(F,[(l.shin(t,F.kz-.090,.022),l.shin(t,F.kz-.090,.03)-l.shinax(l.shin(t,F.kz-.09,0))) for t in circle(18)],L3,l.wLo,r=.014,L=.034) for l in F.limbs()]; wool_cap(F)
    if kind=='miner':
        vest(F,L1,L2,.985,.015,True,'button'); leather_belt(F,1.0,.056,L2,M2,.010); coil(F,-1.45,z=.96); hammer(F,1.40); satchel(F,2.2,L1,L2); scarf(F,C1); arms(F,C2,'rolled',glove=L2); feet(F,C3,L2,'boot',L1); knees(F,L1,M2); miner_cap(F)
    legs(F,C3,L1 if kind=='carter' else L2)
def shade(F,offering):
    """rags: a prisoner's torn shift with a broken shackle. offering: a white gown with flowers"""
    sh=F.suit; at=gown(F,.10,.120 if not offering else .170,.018,9); body(F,C1,.98)
    if offering:
        skirt(F,at,.06,C1,M1,band=.020); F.mantle(lambda a:lerp(8,16,math.sin(a)**2),C2,M1,seg=48,n=5,off=.014); P=F.belt(1.02,.030,M1,.002); [ribbon(sh,[at(k*.10+.03*math.sin(z*9),z,.016) for z in np.linspace(1.02,.42,12)],F.axis,.022,.004,M1,wGown(F)) for k in(1,-1)]; arms(F,C1,'wide',M1)
        h=Head(F); c=h.c; R=lambda a:h.at(a,h.zb+.034,.021); sh.tube([R(a) for a in circle(40)],.0055,C3,F.wH,5); sh.tube([R(a)+Z*.006*math.sin(9*a) for a in circle(40)],.0042,C3,F.wH,4)
        for i,a in enumerate(circle(13)):   # a wreath
            p=R(a); n=unit((p-c)*np.array([1,1,.4])); u=unit(np.cross(Z,n)); v=np.cross(n,u); [slab(sh,p+n*.006+(u*math.cos(t)+v*math.sin(t))*.0095,unit(n+(u*math.cos(t)+v*math.sin(t))*.5),Z,.0085,.0085,.003,(C2,L3)[i%2],F.wH,2.,7) for t in circle(5)]; sh.stud(p+n*.008,n,.0052,M1,F.wH,.7,6)
    else:
        rag=lambda a:.10*abs(math.sin(a*3.5+.4))**1.3+.05*abs(math.sin(a*8+1)); skirt(F,at,.16,C1,C2,rag=rag,seg=90); sh.sign=F.axis
        F.mantle(lambda a:lerp(-6,20,math.sin(a)**2)+12*abs(math.sin(a*4.5+.6))**1.5,C2,C2,seg=60,n=6,off=.018); rope_belt(F,1.0,L3); [sh.plate(lambda u,v:at(a0+.17*(2*u-1),z+.055*(2*v-1)+.008*math.sin(u*9),.006),wGown(F),4,3,C3,C2,rim=.005,lift=.001,thick=.003) for a0,z in((.5,.62),(-.7,.45),(2.5,.60))]; arms(F,C1,'rolled')
        for l in F.limbs(): sh.sign=l.armax(l.f,l.h); sh.plate(lambda u,v:l.fore(u*2*pi,lerp(.74,.90,v),.012),l.wFo,18,1,M2,M2,rim=.008,lift=.003,closed=True)
        l=next(F.limbs()); p=l.fore(pi,.82,.022); sh.chain([p+X*0-Z*x*.17+Y*.01*x for x in np.linspace(0,1,8)],[Y]*8,.022,.030,.018,.0036,M2,l.wFo)
    legs(F,C2,L1,.5)
def trader(F):
    """the Hooded Trader: a layered travelling coat, crossed belts of vials, and a pack with a bedroll. Wears the rangers' hood"""
    sh=F.suit; body(F,C2); rag=lambda k:(lambda u:.022*abs(math.sin(u*9+k))**1.4)
    for a0,a1,z0,g,k in((.30,1.50,F.kz-.10,.010,0.),(-1.50,-.30,F.kz-.08,.010,1.3),(1.36,3.08,F.kz-.16,.002,2.1),(-3.08,-1.36,F.kz-.15,.002,3.4)): F.flap(a0,a1,z0,g,C3,M1,14,6,rag=rag(k),flare=.18)
    vest(F,C3,M1,.985,.013,True,'button'); F.mantle(lambda a:lerp(-26,8,math.sin(a)**2)+4*abs(math.sin(6*a)),C1,M1,seg=60,n=7,off=.034); leather_belt(F,1.0,.050,L1,M1,.008)
    P2=[F.coat(a,.945+.035*math.sin(a-.5),.026-.012*F.bk(a)) for a in F.B.A[::2]]; ribbon(sh,P2,F.axis,.032,.006,L2,F.wS,True); [vial(F,a,M3,.955) for a in(-.55,-.82,-1.09)]; F.pouch(1.15,.945,.044,.050,.036,L1,L2,M1); book(F,-1.75,L1,C2); keys(F,.72,3)
    # the pack
    S3={'PT_Spine3':.75,'PT_Spine2':.25}; y0=F.B.torso(pi,1.22,0)[1]+.022; c=np.array([0,y0,1.20]); pillow(sh,c,Y,Z,.145,.165,.115,L1,S3,4.5,28); pillow(sh,c+Z*.070+Y*.008,Y,Z,.150,.100,.118,L2,S3,4.5,28); [ribbon(sh,[c+X*x+Z*.15+Y*.110,c+X*x+Z*.07+Y*.143,c+X*x-Z*.04+Y*.134,c+X*x-Z*.150+Y*.092],lambda p:c,.020,.005,L3,S3) for x in(-.07,.07)]; [sh.stud(c+X*x-Z*.045+Y*.138,Y,.010,M1,S3,.6,8) for x in(-.07,.07)]
    r0=c+Z*.225+Y*.060; G=[[r0+X*x+(Y*math.cos(t)+Z*math.sin(t))*r for t in circle(16)] for x,r in((-.190,.010),(-.190,.040),(-.184,.052),(-.06,.054),(.06,.054),(.184,.052),(.190,.040),(.190,.010))]; sh.grid(G,lambda i,j:C2 if i in(0,1,5,6) else C1,S3,True); [sh.tube([r0+X*x+(Y*math.cos(t)+Z*math.sin(t))*.056 for t in circle(16)],.006,L2,S3,5) for x in(-.11,.11)]
    for k in(1,-1): pillow(sh,c+X*k*.150-Z*.05+Y*.055,X*k,Z,.050,.075,.040,L2,S3,4.,16)
    arms(F,C2,'long',M1); bracers(F,L1,M1,.24); feet(F,C2,L1,'boot',L2); legs(F,C2,L1)
ALL=dict(smith=smith,embersmith=embersmith,clergy=clergy,farmer=farmer,groom=groom,kitchen=kitchen,innkeeper=innkeeper,steward=steward,garrison=garrison,
    carter=lambda F:worker(F,'carter'),mason=lambda F:worker(F,'mason'),woodcutter=lambda F:worker(F,'woodcutter'),miner=lambda F:worker(F,'miner'),prisoner=lambda F:shade(F,False),offering=lambda F:shade(F,True),trader=trader)
ONLY=dict(embersmith='Male',innkeeper='Female',steward='Male',carter='Male',mason='Male',woodcutter='Male',miner='Male',prisoner='Female',offering='Female',trader='Male')
GLOW=('embersmith','miner','trader')   # whose metal3 is an ember, a flame or a potion
if __name__=='__main__':
    os.makedirs(OUT,exist_ok=True); pick=sys.argv[4:]
    for n in[x for x in pick if x in ALL] or ALL:
        for x in[ONLY[n]] if n in ONLY else [x for x in pick if x in('Male','Female')] or['Male','Female']:
            F=Figure(x); ALL[n](F); [F.B.lend(F.suit,*a) for a in F.lent]; s={'suit':F.suit,**({'hat':F.hat} if F.hat.f else {})}; F.B.write(s,UV,f'{OUT}/{n}_{x.lower()}_{{}}.glb',alone=('hat',),glow=(M3,) if n in GLOW else ())
