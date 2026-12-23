"""Models the uniforms people of the world wear, after Nick's concept sheets (2026-12-23): the fort's Watch (quilted coat, blue
mantle, kettle hat, an ember lantern at the belt), its Veterans (brigandine over a blue and red surcoat, combed helmet) and the
Rangers (dark hood and face wrap, layered worn cloth, engraved bracers, bow and quiver on the back).
Unlike the players' armour a uniform is one mesh plus its headgear, so a guard costs fewer draws than the old loose parts did.
data/art.json characters.modular.uniforms names the files and colours; an NPC wears one with look.uniform in data/npcs.json.
First fill /tmp/smooth (see refine_parts.py), then:
  python3 assets/characters/authoring/build_uniforms.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/uniforms [watch|veteran|ranger] [Male|Female]"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF)); RING=.0085
C1,C2,C3,L1,L2,L3,M1,M2,M3='cloth1','cloth2','cloth3','leather1','leather2','leather3','metal1','metal2','metal3'
circle=lambda n: np.linspace(0,2*np.pi,n,endpoint=False)
peak=lambda a,w: max(0.,1-abs(wrap(a))/w)
def slab(sh,c,n,up,w,h,d,col,wt,p=2.6,seg=14):
    """a flat rounded piece"""
    n=unit(n); a=unit(np.cross(up,n)); b=np.cross(n,a); sg=lambda x:math.copysign(abs(x)**(2/p),x)
    sh.grid([[c+a*sg(math.cos(t))*w*k+b*sg(math.sin(t))*h*k+n*o for t in circle(seg)] for k,o in((1.,-.004),(1.,d*.6),(.86,d),(.02,d))],col,wt,True)
def star(sh,at,r,col,wt,h=.007,points=4,inner=.30):
    """the fort's star, raised in the middle: at(x,y,g) is a point of the surface under it"""
    P=[((r if i%2==0 else r*inner)*math.sin(math.pi*i/points),(r if i%2==0 else r*inner)*math.cos(math.pi*i/points)) for i in range(2*points)]
    sh.grid([[at(x*k,y*k,g) for x,y in P] for k,g in((1.,-.003),(1.,.0025),(.04,h))],col,wt,True)
class Figure:
    """One body with the measured shapes every uniform is built on, and the two meshes it fills."""
    def __init__(s,sex):
        s.B=B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','naked_gauntlets_s_01','naked_body_01','head_01']); s.J=J=B.J; s.sex=sex
        s.suit,s.hat=Shape(),Shape(); s.suit.rows=s.hat.rows=2; s.still=0.   # how little the middle of the back skirt follows the legs
        s.zsh=J['LeftArm'][2]; s.xsh=abs(J['LeftArm'][0]); s.kz=J['LeftLeg'][2]; s.axis=lambda p: np.array([0,B.C(p[2]),p[2]]); s.wT=B.near('cloth_00_body')
        h=B.base['head_01']['co']; n=h[h[:,2]<h[:,2].min()+.07]; s.nc=(n.min(0)+n.max(0))/2; s.nr=(n.max(0)-n.min(0))/2; s.zc=max(s.zsh+.075,n[:,2].min()+.03)
        up=h[h[:,2]>h[:,2].max()-.15]; s.hc=(up.min(0)+up.max(0))/2; s.hr=(up.max(0)-up.min(0))/2; s.zt=h[:,2].max(); s.head=h; s.wH={'PT_Head':1.}
        s.ell=lambda a,g,z: np.array([s.nc[0]+math.sin(a)*(s.nr[0]+g),s.nc[1]-math.cos(a)*(s.nr[1]+g),z])
        s.bk=lambda a: .5-.5*math.tanh((math.cos(a)+.35)/.18)   # 1 on the back
        s.wB=B.ring('cloth_00_body',1.0); s.wC=B.ring('cloth_00_body',1.27); s.wN=lambda p:{'PT_Neck':.55,'PT_Spine3':.45}
    def coat(s,a,z,g=0,flare=.17,fold=.022,folds=9):
        """the body with cloth over it; below the hips it flares into a skirt"""
        B=s.B; b=s.bk(a)
        if z>=.80: return B.torso(a,z,.007+g-.005*b*step((z-1.0)/.1)+.016*step((.98-z)/.18)*(1-.7*b),False)
        q=B.torso(a,.80,0,False); d=q-np.array([0,B.C(.80),.80]); r=np.linalg.norm(d); h=.80-z; r2=r+.007+g+.016*(1-.7*b)+flare*h*(1-.55*b)+fold*h*math.cos(folds*a+.7*math.sin(3*a)); d=d/r
        return np.array([d[0]*r2,B.C(.80)+d[1]*r2,z])
    def wS(s,p):
        """skirt weights: each side follows its own leg"""
        if p[2]>1.06: return s.wT(p)
        m=.96*np.clip((1.0-p[2])/.18,0,1)**.85; m*=1-s.still*(p[1]>s.B.C(.85)+.05)*bump(p[0],.10); q=.5+.5*math.tanh(p[0]/.05); w={'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q),'PT_Hips':1-m}
        if p[2]>1.0: k=(p[2]-1.0)/.06; a=s.wT(p); w={b:a.get(b,0)*k+w.get(b,0)*(1-k) for b in{**a,**w}}
        w=dict(sorted(w.items(),key=lambda t:-t[1])[:4]); q=sum(w.values()); return{b:x/q for b,x in w.items()}
    def shirt(s,col,z0=.93,mail=None,seg=48,rows=15,g=0.):
        """the cloth or mail round the whole trunk, up to the neck"""
        AA=circle(seg); G=[[s.coat(a,z,g) for a in AA] for z in np.linspace(z0,s.zsh+.02,rows)]; last=np.array(G[-1]); ct=np.array([s.ell(a,.012,s.zc+.012) for a in AA])
        for f in(.33,.66,1.): q=last*(1-f)+ct*f; q[:,2]=last[:,2]+(ct[:,2]-last[:,2])*f**1.4; G.append(q)
        s.suit.grid(G,col,s.wT if z0>1.05 else s.wS,True,mail)
    def flap(s,a0,a1,z0,g,col,trim,nu=12,nv=6,rag=None,top=.985,rim=.012,mail=None,**k):
        """one split tail of a skirt; rag(u) lifts its hem"""
        s.suit.sign=s.axis; r=rag or (lambda u:0.)
        s.suit.plate(lambda u,v:(lambda a:s.coat(a,lerp(z0+r(u),top,v),g,**k))(lerp(a0,a1,u)),s.wS,nu,nv,col,trim,rim=rim,lift=.002,thick=.004,solid=True,mail=mail)
    def drape(s,end,n=9,seg=56,off=.012,start=.012,soft=5,side=0.):
        """rows of points for a mantle that lies over the shoulders: end(a) is how far down it comes, in degrees above level"""
        O=np.array([0,s.B.C(s.zsh-.03),s.zsh-.03]); bv=s.B.base['cloth_00_body']['bvh']; G=np.zeros((n,seg,3)); G[0]=[s.ell(a,start,s.zc+.006) for a in circle(seg)]
        for j,a in enumerate(circle(seg)):
            for i in range(1,n):
                e=math.radians(lerp(66,end(a),(i-1)/(n-2))); d=np.array([math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)]); h=bv.ray_cast(Vector(O+d*.36),Vector(-d),.34)[0]
                G[i,j]=np.array(h)+d*(off+side*math.sin(a)**2*(i/(n-1))) if h else O+d*.12
        for _ in range(soft): q=(np.roll(G,1,1)+2*G+np.roll(G,-1,1))/4; q[1:-1]=(q[:-2]+2*q[1:-1]+q[2:])/4; G[1:]=np.where((np.linalg.norm(q-O,axis=2)>np.linalg.norm(G-O,axis=2)-.004)[...,None],q,G)[1:]
        return G,O
    def mantle(s,end,col,trim,mail=None,tail=0.,**k):
        """a closed plate through the rows of drape"""
        G,O=s.drape(end,**k); n,m=G.shape[:2]
        def at(u,v):
            i=np.clip((1-v)*(n-1),0,n-1.001); a=int(i); f=i-a; j=(u%1)*m; b=int(j)%m; q=j-int(j); c=(b+1)%m; return(G[a,b]*(1-q)+G[a,c]*q)*(1-f)+(G[a+1,b]*(1-q)+G[a+1,c]*q)*f
        s.suit.sign=lambda p:O; s.suit.plate(at,s.wT,m,n-1,col,trim,rim=.012,lift=.003,thick=.006,closed=True,only='bottom',mail=mail); return at
    def belt(s,z,w,col,g=0.,tilt=0.,ph=0.,t=.007,wt=None):
        P=[s.B.torso(a,z+tilt*math.sin(a-ph),.022+g-.012*s.bk(a)) for a in s.B.A[::2]]; ribbon(s.suit,P,s.axis,w,t,col,wt or s.wB,True); return P
    def pouch(s,a,z,w,h,d,col,flap,stud):
        sh=s.suit; p=s.B.torso(a,z,.026); n=unit(p-s.axis(p)); wt=s.wS(p-Z*.03); slab(sh,p-Z*.012,n,Z,w,h,d,col,wt,4.,18); slab(sh,p+Z*(h*.38-.012)+n*.004,n,Z,w*1.08,h*.62,d+.001,flap,wt,4.,18); sh.stud(p-Z*(.012+h*.05)+n*(d+.003),n,.0065,stud,wt,seg=6)
    def limbs(s):
        for k,Sd in((1,'Left'),(-1,'Right')): yield Limb(s,k,Sd)
    def write(s,name): s.B.write({'suit':s.suit,'hat':s.hat},UV,f'{OUT}/{name}_{s.sex.lower()}_{{}}.glb',alone=('hat',),glow=(M3,) if name=='watch' else ())
class Limb:
    """An arm and a leg of one side: surfaces to lay things on, given as (angle, how far along, how far off)."""
    def __init__(l,F,k,Sd):
        B,J=F.B,F.J; l.F,l.k,l.Sd=F,k,Sd; l.A=A=J[Sd+'Arm']; l.f=f=J[Sd+'ForeArm']; l.h=h=J[Sd+'Hand']
        l.wSh={f'PT_{Sd}Shoulder':.45,f'PT_{Sd}Arm':.55}; l.wFo={f'PT_{Sd}ForeArm':1.}; l.wHa={f'PT_{Sd}Hand':1.}; l.wCu={f'PT_{Sd}ForeArm':.35,f'PT_{Sd}Hand':.65}; l.wEl={f'PT_{Sd}Arm':.5,f'PT_{Sd}ForeArm':.5}
        l.wUp={f'PT_{Sd}UpLeg':1.}; l.wLo={f'PT_{Sd}Leg':1.}; l.wKn={f'PT_{Sd}UpLeg':.5,f'PT_{Sd}Leg':.5}; l.wBo=B.near('cloth_00_boots')
        l.upper=B.limb('cloth_00_body',A,f-A,-.05,1.12,14,24,Z,-Y); l.fore=B.limb('cloth_00_body',f,h-f,-.02,.95,13,28,Z,-Y); l.hand=B.limb('cloth_00_gauntlets',h,X*k,-.05,.085,10,24,Z,-Y)
        l.cx=A+np.array([k*.022,0,-.018])
        LG=B.base['cloth_00_legs']['co']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*k>0]
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*k>0)]; return(m.min(0)+m.max(0))/2
        ca,cb=cen(.87),cen(.24); o=np.array([ca[0],ca[1],.87]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],.24-.87]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*k,3,.13)
        l.leg=lambda t,z,g: lf(t,(z-.87)/ax[2],g); l.legax=lambda p: o+ax*((p-o)@ax/(ax@ax)); ztop=BC[:,2].max()
        cc=lambda z:cen(max(z,.0),BC,.02) if z<ztop-.02 else cen(z); c1,c2=cc(.40),cc(.14); o2=np.array([c1[0],c1[1],.40]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.26]); gl=B.limb('cloth_00_legs',o2,ax2,0.,1.,12,32,-Y,X*k,4,.11); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,12,32,-Y,X*k,4,.11); q2=lambda z:(.40-z)/.26
        def shin(t,z,g):
            p,q=gl(t,q2(z),g),gb(t,q2(z),g); c=o2+ax2*q2(z); w=np.clip((ztop+.02-z)/.05,0,1); r=max(np.linalg.norm(p-c),np.linalg.norm(q-c) if z<ztop else 0); r=lerp(np.linalg.norm(p-c),r,w); return c+unit(p-c)*r
        l.shin=shin; l.shinax=lambda p:o2+ax2*q2(p[2])
        fy0,fy1=BC[:,1].min(),J[Sd+'Foot'][1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); l.L=Lf=fy1-fy0-.012; fl=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*k,2,.16)
        l.foot=lambda t,q,g:(lambda p:np.array([p[0],p[1],max(p[2],.012)]))(fl(t,q*Lf,g)); l.footax=lambda p:np.array([ot[0],p[1],.02])
    def armax(l,a,b): d=b-a; return lambda p: a+d*((p-a)@d/(d@d))
    def sleeve(l,col,q0,q1,g=.007,mail=None,wave=.003,rows=9,seg=24):
        l.F.suit.grid([[l.upper(t,q,g+wave*math.sin(q*22+t)) for t in circle(seg)] for q in np.linspace(q0,q1,rows)],col,l.F.wT,True,mail)
    def cop(l,u,ph,g,r=.114,keel=0.):
        """a shoulder plate: u outwards, ph round the arm"""
        q=r*math.sqrt(max(1-(max(u,0)*.72)**2-(min(u,0)*.58)**2,.05))+g+keel*max(0,1-abs(ph)/.5); return l.cx+np.array([l.k*u*.144,math.sin(ph)*q*1.02,math.cos(ph)*q*1.05+.006])
    def copax(l,p): return l.cx+np.array([l.k*np.clip((p[0]-l.cx[0])*l.k,-.03,.07),0,0])
    def cuff(l,col,trim,flare=.010,x0=-.055):
        sh=l.F.suit; h,X_=l.h,X*l.k; sh.sign=lambda p:np.array([p[0],h[1],h[2]]); c=h-X_*.02
        sh.plate(lambda u,v:(lambda q:h+X_*lerp(x0,.010,v)+(q-c)+unit(q-c)*(.007+flare*(1-v)**1.6))(l.hand(u*2*math.pi,-.02,0)),l.wCu,20,3,col,trim,rim=.009,closed=True)
    def boot(l,col,cuff,trim,z1,g=.006,turn=.062):
        """a tall boot with a turned-down cuff"""
        sh=l.F.suit; sh.sign=l.shinax
        sh.plate(lambda u,v:(lambda t,z:l.shin(t,z,g+.0035*math.sin(z*95+1.5*math.cos(t))*step((.30-z)/.06)))(u*2*math.pi,lerp(.120,z1,v)),l.wLo,20,6,col,col,rim=.008,closed=True)
        if turn: sh.plate(lambda u,v:(lambda t:l.shin(t,lerp(z1-turn-.016*math.cos(t),z1+.004,v),g+.007+.014*(1-v)**1.3))(u*2*math.pi),l.wLo,20,2,cuff,trim,rim=.009,lift=.002,closed=True)
        sh.sign=l.footax; sh.plate(lambda u,v:l.foot(math.radians(lerp(-80,80,u)),lerp(.55+.18*abs(2*u-1),.95,v),.004),l.wBo,8,2,cuff,col,rim=.007,lift=.002,thick=.004,solid=True)
def lend(F,arm,hose,boots,glove,hands='cloth_00_gauntlets',arm_from=.72,knee=False):
    """What the game's own body lends: lower sleeves, trousers, feet and hands. Must come last."""
    B,J=F.B,F.J; LJ=J['LeftLeg'][2]; LG=B.base['cloth_00_legs']['co']; mid=lambda p:(lambda m:(m.min()+m.max())/2)(LG[(abs(LG[:,2]-p[2])<.03)&(LG[:,0]*p[0]>0)][:,1])
    B.lend(F.suit,'cloth_00_legs',hose,None,lambda p:LJ-.11<=p[2]<.90 and not(knee and abs(p[2]-LJ)<.040 and p[1]<mid(p)-.036)); B.lend(F.suit,'cloth_00_boots',boots,None,lambda p:p[2]<.165)
    x0=abs(J['LeftHand'][0])-(.012 if hands[0]=='c' else .004); B.lend(F.suit,hands,glove,None,lambda p:abs(p[0])>x0); B.lend(F.suit,'cloth_00_body',arm,None,lambda p:abs(p[0])>lerp(F.xsh,abs(J['LeftForeArm'][0]),arm_from))
def hood(F,sh,col,trim,open_=1.,deep=0.,g=.0,nu=36,nv=10,stitch=None,peakz=.018,fold=.0075):
    """an open hood: rings round the face opening, closing behind the head"""
    J=F.J; c,hr,head=F.hc,F.hr,F.head; ze=J['Head'][2]+.098; zlo=J['Head'][2]-.022; yf=head[(abs(head[:,2]-ze)<.05)&(abs(head[:,0]-c[0])<.03)][:,1].min()-deep; yb=c[1]+hr[1]+.030+g; cz=ze+.004; hc=np.array([c[0],c[1]+.02,cz]); sh.sign=lambda p:hc
    def at(u,v):
        q=u*2*math.pi; x,z=math.sin(q),math.cos(q); e=(abs(x)**2.25+abs(z)**2.25)**(-1/2.25); w=v**.9; k=max((1-(max(w-.16,0)/.84)**2)**.5 if w<1 else 0.,.02); o=open_-(.07+.36*max(z,0)**2)*(1-step(w/.30))
        rx=(hr[0]+.014+g)*(1+.05*math.sin(math.pi*min(w*1.4,1))); rz=(F.zt+.014+g-cz) if z>0 else (cz-zlo+.030); fo=fold*math.cos(q*7+1.2)*step(w/.3)*(1 if z<.2 else .25); up=peakz*bump(wrap(q),.50)*(1-.55*w)*step(k*2); dn=.026*bump(wrap(q-math.pi),.45)*(1-w)
        return np.array([c[0]+x*e*(rx*o+fo)*k,yf+.004-.024*max(z,0)*(1-w)+(yb-yf-.004)*w+.018*w*max(z,0),cz+z*e*(rz*o+fo)*k+up-dn+.012*w])
    sh.plate(at,F.wH,nu,nv,col,trim,rim=.013,lift=.004,thick=.006,closed=True,only='bottom',solid=True); return at,hc

# ================================================================ the Watch
def watch(sex):
    """cloth1 the fort's blue, cloth2 quilted linen, cloth3 trousers; metal1 gold, metal2 steel, metal3 the lantern's ember"""
    F=Figure(sex); B,J,sh,H=F.B,F.J,F.suit,F.hat; wP=F.wT; zs=F.zsh; q18=lambda h:(18,18*h,QUILT)
    F.shirt(C2,.95,(18,18,QUILT))
    # quilted skirt, split in front, behind and at the sides
    z0=F.kz+.120
    for a0,a1 in((.05,1.50),(1.60,math.pi-.04)):
        for k in(1,-1): x=sorted((k*a0,k*a1)); F.flap(*x,z0,.006 if a0<1 else .001,C2,L2,10,5,fold=.012,mail=(6,18*(.985-z0),QUILT))
    # gold-looped toggles down the front
    for z in np.linspace(1.07,zs-.140,3):
        p=F.coat(0,z,.004); w=wP(p)
        for k in(1,-1): sh.tube([p+X*k*x-Y*(.004+.003*math.sin(x*60))+Z*y for x,y in((.036,.004),(.020,.006),(.004,.003),(.020,-.006),(.036,-.004))],.0032,L2,w,5,False)
        sh.tube([p-Y*.009+X*x for x in(-.017,0,.017)],.0050,M1,w,6,False)
    # baldric from the right shoulder to the left hip, front and back
    zg=lambda t:lerp(zs+.01,1.02,t); sh.sign=F.axis
    for a0,a1 in((-1.0,1.52),(math.pi+.95,math.pi-1.58)): ribbon(sh,[B.torso(lerp(a0,a1,t),zg(t),.0175-.004*F.bk(lerp(a0,a1,t))) for t in np.linspace(0,1,16)],F.axis,.044,.006,L1,wP)
    p=B.torso(.02,zg(.5),.026); e=unit(B.torso(.2,zg(.59),.026)-B.torso(-.2,zg(.41),.026)); sh.buckle(p,e,np.cross(-Y,e),-Y,.050,.056,.0042,M2,wP(p))
    # belt, pouch, and the watchman's horn on his left hip
    P=F.belt(1.0,.048,L1); c=P[0]-Y*.009; sh.buckle(c,X,Z,-Y,.056,.058,.0048,M2,F.wB); sh.sign=F.axis
    F.flap(.10,.24,.80,.024,L1,L2,3,4,top=.995,rim=.005,fold=0.); F.pouch(-1.25,.958,.040,.046,.032,L1,L2,M1)
    q=B.torso(1.38,.955,.040); n=unit((q-F.axis(q))*np.array([1,1,0])); sd=np.cross(Z,n); w=F.wS(q-Z*.05); T=np.linspace(0,1,9)
    arc=[q+n*.012+sd*lerp(-.085,.075,t)+Z*(-.050*math.sin(math.pi*t)+.035*t-.02) for t in T]; R=[lerp(.009,.027,t**1.3) for t in T]; horn(sh,arc,R,L3,w,10)
    for i in(1,5,8): d=unit(np.gradient(np.array(arc),axis=0)[i]); u=unit(np.cross(d,n)); m=np.cross(d,u); sh.tube([arc[i]+(u*math.cos(t)+m*math.sin(t))*(R[i]+.0005) for t in circle(10)],.0038,M1,w,5)
    for i in(1,7): sh.tube([arc[i]+Z*R[i],arc[i]*.6+q*.4+Z*.030,q+Z*.040-n*.012],.0026,L2,w,4,False)
    # the ember lantern behind the right hip
    q=B.torso(-2.05,.952,.052); n=unit((q-F.axis(q))*np.array([1,1,0])); w=F.wS(q-Z*.06); q=q-Z*.075; b=np.cross(Z,n); rg=lambda r,z,s_=8:[q+(n*math.cos(t)+b*math.sin(t))*r+Z*z for t in circle(s_)+math.pi/8]
    sh.grid([rg(r,z) for r,z in((.004,-.048),(.034,-.046),(.034,-.036),(.026,-.034))],M2,w,True); sh.grid([rg(r,z) for r,z in((.026,.034),(.036,.036),(.030,.048),(.010,.060),(.003,.062))],M2,w,True)
    sh.grid([rg(r,z) for r,z in((.021,-.036),(.024,-.012),(.024,.012),(.021,.036))],M3,w,True)
    for t in circle(4)+math.pi/8: sh.tube([q+(n*math.cos(t)+b*math.sin(t))*.029+Z*z for z in(-.040,.0,.040)],.0032,M2,w,4,False)
    sh.tube([q+b*x+Z*z for x,z in((-.016,.052),(-.012,.078),(0,.088),(.012,.078),(.016,.052))],.0026,M2,w,4,False); sh.tube([q+Z*.086,q+Z*.112-n*.020],.004,L2,w,5,False)
    # the blue mantle with a cut hem, and a standing collar closed by the fort's star
    dag=lambda a:abs(math.sin(a*7))**.7; end=lambda a: lerp(-24,13,math.sin(a)**2)+7*(1-dag(a))-6*max(0,math.cos(a))
    at=F.mantle(end,C1,M1,seg=64,n=8,off=.017,side=.016)
    sh.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]])
    sh.plate(lambda u,v:(lambda a:F.ell(a,lerp(.026,.020+.004*math.cos(a),v),lerp(F.zc-.014,F.zc+.040-.014*peak(a,.6),v)))(u*2*math.pi),F.wN,28,3,C2,L2,rim=.008,closed=True,mail=(12,1.2,QUILT))
    p=at(0,.62); n=unit(p-np.array([0,B.C(zs-.05),zs-.06])); star(sh,lambda x,y,g:at(x/.80,.62+y/.17)+n*(.004+g),.040,M1,wP(p),.010)
    for l in F.limbs():
        # quilted half sleeves with a leather edge, laced leather bracers
        l.sleeve(C2,.10,.66,.011,(7,18*.30,QUILT),.002); ribbon(sh,[l.upper(t,.655,.012) for t in circle(20)],l.armax(l.A,l.f),.020,.005,L2,F.wT,True)
        sh.sign=ax=l.armax(l.f,l.h); sh.plate(lambda u,v:(lambda t:l.fore(t,lerp(.16-.05*peak(t,.9),.86,v),.010+.006*(1-v)))(lerp(-2.75,2.75,u)),l.wFo,18,5,L1,L2,rim=.012,lift=.003,solid=True)
        for q in(.30,.50,.70): ribbon(sh,[l.fore(t,q,.013+.004*(1-q)) for t in circle(13)],ax,.018,.004,L2,l.wFo,True); p=l.fore(-.9,q,.023); sh.stud(p,p-ax(p),.007,M2,l.wFo,seg=6)
        l.cuff(L1,L2)
        # leather knees and wrapped boots
        sh.sign=l.legax; sh.plate(lambda u,v:(lambda x,y:l.leg(x*1.05,F.kz+.005+y*(.060-.012*x*x),.013+.012*(1-y*y)*(1-.4*x*x)))(2*u-1,2*v-1),l.wKn,8,5,L1,L2,rim=.010,lift=.003,thick=.005,solid=True)
        l.boot(L1,L1,L2,F.kz-.095)
        for ph in(0,math.pi): ribbon(sh,[l.shin(t+ph,lerp(.135,F.kz-.175,t/(4*math.pi)),.0095) for t in np.linspace(0,4*math.pi,27)],l.shinax,.020,.004,L2,l.wLo)
    # ---- a quilted arming cap under a kettle hat with a blue band and gold studs
    c=F.hc; zlo=J['Head'][2]-.030; coif=lambda a,z,g:np.array([c[0]+math.sin(a)*(F.hr[0]+g),c[1]+.004-math.cos(a)*(F.hr[1]+g),z]); H.sign=lambda p:np.array([c[0],c[1],p[2]])
    H.plate(lambda u,v:(lambda a:coif(a,lerp(zlo+.012*math.cos(a),F.zt-.030,v),.010-.020*(1-v)**2*(.4+.6*F.bk(a))))(lerp(1.18,2*math.pi-1.18,u)),F.wH,18,5,C2,L2,rim=.009,lift=.002,thick=.005,mail=(9,4,QUILT),solid=True)
    hr=F.hr+np.array([.024,.026,0]); zt=F.zt+.054; zr=zt-.082; hg=zt-zr; M=36; tt=circle(M); dome=lambda t,k,z:np.array([c[0]+math.sin(t)*hr[0]*k,c[1]+.008-math.cos(t)*hr[1]*k,z]); ridge=lambda t:1+.018*abs(math.cos(t))**8
    G=[[dome(t,max(math.cos(e),.02)**.82*ridge(t),zr+hg*math.sin(e)) for t in tt] for e in np.radians([90,78,64,50,36,22,8,0])]
    brim=lambda t,g,z:np.array([c[0]+math.sin(t)*(hr[0]+g),c[1]+.008-math.cos(t)*(hr[1]+g*1.12),z-.016*(g/.065)**2*abs(math.sin(t))-.004*(g/.065)])
    G+=[[brim(t,g,z) for t in tt] for g,z in((.001,zr-.012),(.012,zr-.020),(.036,zr-.030),(.060,zr-.040),(.066,zr-.039),(.068,zr-.044),(.062,zr-.047),(.034,zr-.036),(.004,zr-.024),(-.010,zr-.018),(-.012,zr+.03))]; H.grid(G,M2,F.wH,True)
    H.sign=lambda p:np.array([c[0],c[1],zr]); ribbon(H,[dome(t,1.0*ridge(t),zr+.004)+0 for t in tt],H.sign,.024,.005,C1,F.wH,True)
    for i in range(12): t=tt[i*3]; p=dome(t,1.,zr+.004); n=unit(p-H.sign(p)); H.stud(p+n*.004,n,.0055,M1,F.wH,seg=6)
    P=[dome(0 if e<90 else math.pi,max(abs(math.cos(math.radians(e))),.0)**.82*1.018,zr+hg*math.sin(math.radians(e))) for e in np.linspace(12,168,21)]; H.sweep(P,[X]*21,[unit(p-np.array([c[0],c[1],zr])) for p in P],[(-.012,-.003),(-.008,.004),(0,.011),(.008,.004),(.012,-.003)],M2,F.wH)
    for k in(1,-1): H.tube([brim(k*1.42,-.012,zr-.026),coif(k*1.22,J['Head'][2]+.075,.016),coif(k*1.12,J['Head'][2]+.020,.010),np.array([c[0]+k*.030,F.head[:,1].min()+.050,J['Head'][2]-.020]),np.array([c[0],F.head[:,1].min()+.046,J['Head'][2]-.026])],.0042,L2,F.wH,5,False)
    lend(F,C2,C3,L1,L1); F.write('watch')

# ================================================================ the Veterans
def veteran(sex):
    """cloth1 blue, cloth2 red, cloth3 hose; leather1 brigandine, leather2 straps; metal1 gold, metal2 steel, metal3 mail"""
    F=Figure(sex); B,J,sh,H=F.B,F.J,F.suit,F.hat; wP=F.wT; zs=F.zsh
    F.still=.55; F.shirt(M3,zs-.22,(96,1/RING),seg=40,rows=5)   # the rest is hidden
    # mail skirt, and over it the surcoat: blue on one side, red on the other, changed over behind
    z0=F.kz+.055
    F.flap(-.55,.55,F.kz+.130,-.002,M3,M3,10,4,mail=(34,(.855-F.kz)/RING),fold=0.,rim=.006)
    side=lambda a:C1 if (math.sin(a)<0)==(math.cos(a)>0) else C2
    for a0,a1 in((.20,1.50),(1.60,math.pi-.05)):
        for k in(1,-1): x=sorted((k*a0,k*a1)); F.flap(*x,z0-(.02 if a0>1 else 0),.012 if a0<1 else .005,side(sum(x)/2),M1,9,4,rag=lambda u,k=k,f=a0<1:.030*(1-u if (k>0)==f else u)**2,flare=.20 if a0<1 else -.02,fold=.004)   # flat behind, under the Captain's cape
    sh.sign=F.axis; arm=lambda a: zs+(.012 if abs(wrap(a))>math.pi/2 else 0)-.112/(1+math.exp(-(min(abs(wrap(a)),math.pi-abs(wrap(a)))-1.02)/.10))
    for k in(1,-1): x=sorted((k*1.56,k*(math.pi-.004))); sh.plate(lambda u,v:(lambda a:B.torso(a,lerp(.985,arm(a),v),.009))(lerp(*x,u)),wP,11,6,side(sum(x)/2),M1,rim=.010,lift=.002,only='top')
    # the brigandine: rows of lapped leather lames, studded with gold
    chest=lambda a,z,g=0.:B.torso(a,z,.019+g+.012*peak(a,.55)*step((z-1.02)/.12)+.006*bump(z-1.27,.08))
    zz=np.linspace(1.015,zs-.105,6); hh=zz[1]-zz[0]
    for i in range(6)[::-1]: sh.plate(lambda u,v:(lambda a:chest(a,min(lerp(zz[i]-.004,zz[i]+hh+.010,v),arm(a)),.006*(1-v)))(lerp(-1.60,1.60,u)),wP,18,1,L1,L2,rim=.007,lift=.0015,thick=.005,only='bottom')
    sh.plate(lambda u,v:(lambda a:chest(a,lerp(min(zz[5]+hh-.012,arm(a)-.012),max(arm(a),zz[5]+hh),v),.003))(lerp(-1.05,1.05,u)),wP,14,2,L1,L2,rim=.009,lift=.002)
    for i,z in enumerate(zz):
        for a in np.linspace(-1.32,1.32,11)+(.066*(1 if i%2 else -1)):
            if z+hh*.55<arm(a): p=chest(a,z+hh*.45,.0045); sh.stud(p,p-F.axis(p),.0056,M1,wP(p),.6,5)
    # gorget with the star, neck of mail
    sh.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]])
    sh.grid([[F.ell(a,g,z) for a in B.A[::3]] for z,g in((F.zc-.01,.020),(F.zc+.045,.014),(F.zc+.050,.004))],M3,F.wN,True,(40,1/RING))
    vee=lambda a:peak(a,.95); plate=lambda a,v:F.ell(a,lerp(.074,.026,v**.7)+.014*vee(a)*(1-v),lerp(F.zc-.034-.062*vee(a)-.012*F.bk(a),F.zc+.014,v)); sh.plate(lambda u,v:plate(u*2*math.pi,v),lambda p:{'PT_Spine3':1.},32,4,M2,M1,rim=.010,lift=.004,closed=True)
    p=plate(0,.40); n=unit(np.array([0,-.8,.45])); up=unit(Z-n*(Z@n)); star(sh,lambda x,y,g:p+X*x+up*y+n*(.003+g),.034,M1,{'PT_Spine3':1.},.011)
    # two belts and an empty scabbard's strap
    P=F.belt(1.0,.044,L2,.004); c=P[0]-Y*.012; sh.buckle(c,X,Z,-Y,.054,.056,.0048,M1,F.wB)
    P2=[F.coat(a,.950+.032*math.sin(a+.4),.022-.012*F.bk(a)) for a in B.A[::2]]; ribbon(sh,P2,F.axis,.030,.006,L2,F.wS,True); F.pouch(-1.35,.950,.036,.042,.030,L1,L2,M1)
    for l in F.limbs():
        # mail sleeve; three lames over the shoulder; elbow cop
        l.sleeve(M3,-.02,1.0,.006,(38,.27/RING),0.,rows=7)
        sh.sign=l.copax
        for u0,u1,g,sp,nv in((.66,1.16,.0,82,1),(.34,.84,.006,88,1),(-.56,.52,.012,98,4)): sh.plate(lambda u,v:l.cop(lerp(u0,u1+.05*(max(0,1-abs(2*u-1)/.8)-.5),v),math.radians(lerp(-sp,sp,u)),g+.004*v,.114,.007),l.wSh,12,nv,M2,M1 if nv==4 else M2,rim=.011,lift=.0035,solid=True)
        for ph in(-62,62): p=l.cop(.30,math.radians(ph),.018); sh.stud(p,p-l.cx,.008,M1,l.wSh,seg=6)
        ax=l.armax(l.f,l.h); eb=l.f; r_=np.linalg.norm(l.fore(-math.pi/2,0,0)-l.f); sh.sign=lambda p:eb-Y*.05
        sh.plate(lambda u,v:(lambda t,q:eb+X*math.cos(t)*.060*q+Z*math.sin(t)*.056*q+Y*(r_-.022+.036*(1-(1-v)**2.2)))(u*2*math.pi,1-.98*v),l.wEl,16,4,M2,M1,rim=.009,closed=True,only='bottom')
        # vambrace, gauntlet
        sh.sign=ax; sh.plate(lambda u,v:(lambda t:l.fore(t,lerp(.20-.07*peak(t,.9),.88,v),.012+.014*(1-v)**1.6+.005*peak(t,.35)))(u*2*math.pi),l.wFo,18,3,M2,M1,rim=.012,lift=.004,closed=True)
        for q in(.44,.68): ribbon(sh,[l.fore(t,q,.0135+.014*(1-(q-.14)/.75)**1.6+.005*peak(t,.35)) for t in circle(20)],ax,.018,.004,L2,l.wFo,True)
        l.cuff(M2,M1,.014,-.050); sh.sign=lambda p:np.array([p[0],l.h[1],l.h[2]])
        for x0,x1,o in((.044,.084,.005),(.004,.058,.008)): sh.plate(lambda u,v:l.hand(math.radians(lerp(-70,70,u)),lerp(x0,x1,v),o+.003*v),l.wHa,8,1,M2,M2,rim=.007,lift=.002,thick=.004)
        # knee cop with a side wing, greave, plated foot
        sh.sign=l.legax; kz=F.kz+.005
        for za,zb,w in((kz+.045,kz+.100,{f'PT_{l.Sd}UpLeg':.8,f'PT_{l.Sd}Leg':.2}),(kz-.100,kz-.045,{f'PT_{l.Sd}UpLeg':.2,f'PT_{l.Sd}Leg':.8})): sh.plate(lambda u,v:(lambda t:l.leg(t,lerp(za,zb,v),.014+.007*peak(t,.4)))(lerp(-1.25,1.25,u)),w,10,1,M2,M2,rim=.008,lift=.003)
        sh.plate(lambda u,v:(lambda x,y:l.leg(x*1.35,kz+y*(.066-.020*x*x),.019+.022*(1-y*y)*(1-.5*x*x)+.008*peak(x*1.35,.4)))(2*u-1,2*v-1),l.wKn,10,5,M2,M1,rim=.011,lift=.004,thick=.006,solid=True)
        l.boot(L2,L2,L2,F.kz-.085,.004,0.); sh.sign=l.shinax
        sh.plate(lambda u,v:(lambda t:l.shin(t,lerp(.128+.030*peak(t,.9),F.kz-.078,v),.011+.009*peak(t,.4)+.006*(1-v)**4))(lerp(-1.75,1.75,u)),l.wLo,12,4,M2,M1,rim=.012,lift=.004,thick=.006,solid=True)
        for z in(.21,.33): ribbon(sh,[l.shin(t,z,.012) for t in np.linspace(1.65,2*math.pi-1.65,10)],l.shinax,.022,.005,L1,l.wLo)
        sh.sign=l.footax
        for i in range(3)[::-1]: sh.plate(lambda u,v:l.foot(math.radians(lerp(-82,82,u)),min(lerp((.31*i-.03),.31*(i+1)+.03,v),1.),.009+.003*v+.004*max(0,1-abs(2*u-1)/.3)),l.wBo,8,1,M2,M2,rim=.007,lift=.002,thick=.004,only='top')
    # ---- a combed helmet: tall crest, peak over the brow, hinged cheek plates, blue lining and a mail curtain
    c=F.hc; hr=F.hr+np.array([.023,.026,0]); zt=F.zt+.034; zb=J['Head'][2]+.164; hz=zt-zb; zlo=J['Head'][2]-.018; H.sign=lambda p:np.array([c[0],c[1],min(p[2],zb)])
    def skin(a,z,g):
        t=min(max((z-zb)/hz,0),1); r=(1-t**2.05)**(1/2.05); dn=max(zb-z,0)/(zb-zlo); fl=.030*step((abs(wrap(a))-1.3)/1.1)*max(dn-.35,0)**1.5; return np.array([c[0]+math.sin(a)*(hr[0]*(1-.07*dn)*r+g*max(r,.15)+fl),c[1]-math.cos(a)*(hr[1]*(1-.03*dn)*r+g*max(r,.15)+fl),z+g*t])
    H.grid([[skin(a,zb-.006+(hz+.006)*math.sin(q),0) for a in circle(36)] for q in np.linspace(0,1.555,9)],M2,F.wH,True)
    H.plate(lambda u,v:skin(lerp(1.32,2*math.pi-1.32,u),lerp(zlo-.004,zb+.004,v),.001),F.wH,20,4,M2,M1,rim=.010,lift=.003,thick=.006,solid=True)
    for k in(1,-1): H.plate(lambda u,v:(lambda a:skin(k*a,lerp(zlo-.012+.030*(1-u)**2,zb+.002,v),.006))(lerp(.86,1.62,u)+.10*math.sin(math.pi*v)*(1-u)),F.wH,7,6,M2,M1,rim=.009,lift=.003,thick=.006,solid=True); p=skin(k*1.42,zb-.016,.013); H.stud(p,p-H.sign(p),.010,M1,F.wH,.5,8)
    H.grid([[skin(a,z,g) for a in circle(36)] for z,g in((zb-.010,.004),(zb-.006,.010),(zb+.012,.010),(zb+.016,.003))],M1,F.wH,True)
    H.plate(lambda u,v:(lambda a:skin(a,zb+.004,.006)+np.array([math.sin(a)*.3,-math.cos(a),0])*(1-v)*.052*math.cos(a*.98)-Z*(.006*(1-v)))(lerp(-1.25,1.25,u)),F.wH,16,3,M2,M1,rim=.008,lift=.002,thick=.005,solid=True)
    def comb(q,o): e=math.radians(lerp(8,172,q)); f=math.cos(e); p=skin(0 if f>0 else math.pi,zb+hz*math.sin(e),0.); n=unit(p-np.array([c[0],c[1],zb-.02])); return p+n*o,n
    T=np.linspace(0,1,23); G=[]
    for q in T: p,n=comb(q,0); hi=.050*math.sin(math.pi*q)**.7+.004; G.append([p+X*x+n*y for x,y in((-.011,-.004),(-.006,.010+hi*.25),(-.0035,hi),(0,hi+.004),(.0035,hi),(.006,.010+hi*.25),(.011,-.004))])
    H.grid(G,lambda i,j:M1 if j in(2,3) else M2,F.wH,True); H.cap(G[0],M2,F.wH); H.cap(G[-1],M2,F.wH)
    H.grid([[F.ell(a,g,z)+np.array([0,.004,0]) for a in circle(28)] for z,g in((F.zc+.008,.040),(F.zc+.04,.030),(zlo+.03,.020))],M3,lambda p:{'PT_Neck':.6,'PT_Head':.4},True,(44,1/RING))
    lend(F,M3,C3,L2,L2,arm_from=.95,knee=True); F.write('veteran')

# ================================================================ the Rangers
def ranger(sex):
    """cloth1 hood and cowl, cloth2 the dark coat, cloth3 the green band; leather1 brown, leather2 dark, leather3 boots; metal1 engraved
    silver, metal2 dark iron, metal3 bone and horn"""
    F=Figure(sex); B,J,sh,H=F.B,F.J,F.suit,F.hat; wP=F.wT; zs=F.zsh; KZ=F.kz; rs=np.random.RandomState(5)
    F.shirt(C2,.93); rag=lambda k,d=.030:(lambda u:d*abs(math.sin(u*9+k))**1.4+.4*d*math.sin(u*5+2*k))
    # long split tails, ragged at the hem
    for a0,a1,z0,g,k in((.42,1.50,KZ-.045,.010,0.),(-1.50,-.42,KZ-.030,.010,1.3),(1.36,3.08,KZ-.110,.002,2.1),(-3.08,-1.36,KZ-.095,.002,3.4)): F.flap(a0,a1,z0,g,C2,C1,14,5,rag=rag(k),flare=.19)
    # a tunic under a split collar of worn leather, with a braid down each side
    chest=lambda a,z,g=0.:B.torso(a,z,.013+g-.006*F.bk(a))
    top=lambda a:zs+(.012 if abs(wrap(a))>math.pi/2 else 0)-.115/(1+math.exp(-(min(abs(wrap(a)),math.pi-abs(wrap(a)))-1.02)/.10))
    sh.sign=F.axis
    for x in((-1.52,1.52),(math.pi-1.52,math.pi+1.52)): sh.plate(lambda u,v:(lambda a:chest(a,lerp(1.015,top(a),v)))(lerp(*x,u)),wP,18,6,C2,L2,rim=.012,lift=.002)
    for k in(1,-1):
        A=[chest(k*(.56+.05*t),lerp(zs-.045,1.045,t),.003) for t in np.linspace(0,1,12)]; ribbon(sh,A,F.axis,.036,.005,L1,wP)
        for i in range(9): t=(i+.7)/9.6; p=chest(k*(.56+.05*t),lerp(zs-.045,1.045,t),.0085); n=unit(p-F.axis(p)); d=unit(np.cross(Z,n)); [sh.tube([p+d*x*.015+Z*(.008-.018*(1-abs(x)))*1. for x in(s_,s_*.5,0)],.0032,M3 if i%3==1 else L2,wP(p),4,False) for s_ in(1,-1)]
    for z,w_ in((1.10,.30),(1.17,.33),(1.24,.36)): p=chest(0,z,.004); [sh.tube([p+X*s_*.020+Z*.010-Y*.002,p-Y*.008,p-X*s_*.020-Z*.010-Y*.002],.0030,L1,wP(p),4,False) for s_ in(1,-1)]; [sh.stud(p+X*s_*.021+Z*o*.010-Y*.001,-Y,.0050,M1,wP(p),.5,6) for s_ in(1,-1) for o in(1,-1)]
    # belt with a six-sided silver clasp: a thorn branch round the watch star
    P=F.belt(1.0,.058,L2,.002); sh.sign=F.axis; 
    for o in(.026,-.026): ribbon(sh,[p+Z*o+unit(p-F.axis(p))*.004 for p in P],F.axis,.007,.0065,L1,F.wB,True)
    c=P[0]-Y*.010; hx=lambda t:.047/max(math.cos((t+math.pi/6)%(math.pi/3)-math.pi/6),.5)
    sh.grid([[c-Y*d+(X*math.cos(t)*1.12+Z*math.sin(t)*.88)*hx(t)*k for t in circle(24)] for d,k in((-.008,1.),(.004,1.),(.009,.92),(.009,.80),(.004,.76),(.004,.02))],lambda i,j:M2 if i>=4 else M1,F.wB,True)
    star(sh,lambda x,y,g:c+X*x+Z*y-Y*(.004+g),.027,M1,F.wB,.010,4,.26)
    for k in(1,-1): Q=[c-Y*.006+X*k*(.012+.018*math.sin(t*2.6))+Z*lerp(-.026,.026,t) for t in np.linspace(0,1,7)]; sh.tube(Q,.0024,M1,F.wB,4,False); [hook(sh,Q[i],[k,-.4,0],Z,.0026,.009,M1,F.wB,4) for i in(2,4)]
    # hanging cloth in front: a worn grey-brown panel with fringed leather borders and a torn point
    def front(x,z,g): e=B.torso(x/.17,max(z,.90),.030+g); y0=B.torso(x/.17,.90,.030+g)[1]; return np.array([x*(1+.25*max(.95-z,0)),(e[1] if z>.90 else y0-.10*(.90-z)),z])
    sh.sign=F.axis; tear=lambda x:-.055*max(0,1-abs(x)/.4)+.018*abs(math.sin(x*8.5))
    sh.plate(lambda u,v:(lambda x:front(x*.082,lerp(KZ+.085+tear(x),.985,v),.0))(2*u-1),F.wS,14,7,C1,L2,rim=.004,lift=.0005,thick=.004,solid=True)
    for k in(1,-1):
        sh.plate(lambda u,v:front(k*(.066+.030*(u if k>0 else 1-u)),lerp(KZ+.125,.985,v),.007),F.wS,2,7,L2,L1,rim=.005,lift=.002,thick=.004,solid=True)
        for i in range(11): z=lerp(KZ+.150,.950,i/10); p=front(k*.081,z,.0125); w=F.wS(p); [sh.tube([p+X*s_*.010+Z*.010,p-Y*.002-Z*.004],.0026,M3 if i%4==2 else L1,w,4,False) for s_ in(1,-1)]
        for i in range(5): x=k*(.070+.0055*i); L_=.030+.010*rs.rand(); sh.tube([front(x,KZ+.130,.008),front(x,KZ+.130-L_*.5,.010),front(x+.001*rs.rand(),KZ+.130-L_,.008)],.0024,L1,F.wS,4,False)
        # leather leaves lapped over each hip
        for r,(z1,n_) in enumerate(((.905,3),(.950,4),(.990,3))):
            for i in range(n_):
                a=k*lerp(.84,1.66,(i+.5)/n_); leaf=lambda y:.150*(1-y**2.2)**.8*(.78+.5*y)+.004
                sh.sign=F.axis; sh.plate(lambda u,v:(lambda x,y:F.coat(a+x*leaf(y),z1-.100*y,.022+.007*r+.006*(1-abs(x))+.012*y,fold=0.))(2*u-1,1-v),F.wS,4,4,(L3,L1,C3)[(i+r)%3],thick=.003,edges='')
    # quiver strap across the chest
    zg=lambda t:lerp(zs+.012,1.035,t); ribbon(sh,[B.torso(lerp(-.98,1.30,t),zg(t),.022) for t in np.linspace(0,1,18)],F.axis,.034,.006,L1,wP); p=B.torso(.05,zg(.49),.030); e=unit(B.torso(.2,zg(.57),.03)-B.torso(-.2,zg(.40),.03)); sh.buckle(p,e,np.cross(-Y,e),-Y,.036,.044,.0036,M1,wP(p))
    # quiver and bow on the back
    S3={'PT_Spine3':.75,'PT_Spine2':.25} if 'Spine2' in J else {'PT_Spine3':1.}; by=B.torso(math.pi,1.25,0)[1]+.060; q0=np.array([.115,by+.005,1.02]); q1=np.array([-.125,by+.022,zs+.085]); d=unit(q1-q0); n=unit(np.cross(d,X)); n=n if n[1]>0 else -n; m=np.cross(d,n); L_=np.linalg.norm(q1-q0)
    ring=lambda t,r:[q0+d*L_*t+(m*math.cos(x)+n*math.sin(x)*.82)*r for x in circle(14)]
    sh.grid([ring(t,r) for t,r in((-.01,.004),(0.,.034),(.05,.039),(.5,.044),(.93,.049),(1.,.050),(1.,.042),(.80,.038))],lambda i,j:L2 if i in(4,) else L1,S3,True)
    for t in(.10,.52,.90): sh.tube(ring(t,.041+.008*t),.0050,L2 if t!=.90 else M1,S3,5)
    for i,(x,y) in enumerate(((-.022,.006),(-.006,-.016),(.010,.012),(.024,-.006),(.0,.020),(-.016,-.012))):
        b=q0+d*L_*.85+m*x+n*y; u=unit(d+m*x*3+n*y*2.4+m*rs.uniform(-.05,.05)); e=L_*.15+.120+rs.uniform(-.02,.03); sh.tube([b,b+u*e],.0030,M3,S3,4,False)
        for s_ in range(3):   # black feathers
            v_=unit(m*math.cos(s_*2.094+i)+n*math.sin(s_*2.094+i)); v_=unit(v_-u*(v_@u)); w_=np.cross(u,v_)*.0011; o=b+u*(e-.082); Q=[(0,.002),(.018,.0165),(.066,.0175),(.080,.003)]; sh.add([o+u*x_+v_*y_+w_*sg for sg in(1,-1) for x_,y_ in Q],[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],L2,S3)
        sh.stud(b+u*e,u,.0042,M1,S3,.8,5)
    bow=lambda t:(lambda c_: c_)(np.array([lerp(-.27,.30,(t+1)/2),by+.088,lerp(.80,1.60,(t+1)/2)])+unit(np.array([-.80,0,.57]))*(.105*(1-t*t)-.050*max(abs(t)-.72,0)**1.*4*.28)); T=np.linspace(-1,1,25); sh.sign=F.axis
    horn_=[bow(t) for t in T]; R=[lerp(.0135,.0050,abs(t)**1.3) for t in T]; G=[]
    for p,t,r in zip(horn_,np.gradient(np.array(horn_),axis=0),R): t=unit(t); a=unit(np.cross(t,Y)); G.append([p+a*r*math.cos(x)+Y*r*.7*math.sin(x) for x in circle(7)])
    sh.grid(G,lambda i,j:L2 if 10<=i<=13 else M3 if i in(0,1,22,23) else L1,S3,True); sh.cap(G[0],M3,S3); sh.cap(G[-1],M3,S3); sh.tube([horn_[1],(horn_[1]+horn_[-2])/2,horn_[-2]],.0016,M3,S3,4,False)
    # ragged shoulder cape under the cowl
    G=F.mantle(lambda a:lerp(-24,14,math.sin(a)**2)+8*abs(math.sin(a*6.5+.6))**1.5+4*math.sin(a*3+1),C1,C1,seg=60,n=6,off=.027)
    for l in F.limbs():
        # torn over-sleeve on a longer one; silver shoulder plate tied on with the green band
        l.sleeve(C2,0.,.98,.006); sh.sign=l.armax(l.A,l.f); sh.plate(lambda u,v:(lambda t:l.upper(t,lerp(.70-.10*abs(math.sin(t*3.5+l.k))-.04*math.sin(t*2),.05,v),.015+.010*(1-v)))(u*2*math.pi),F.wT,36,4,L2,L1,rim=.008,lift=.001,closed=True,only='bottom')
        sh.sign=l.copax
        for u0,u1,g,sp,nv,c_,t_ in((.42,1.02,.004,88,3,L2,L1),(-.46,.70,.010,84,5,M1,M2)): sh.plate(lambda u,v:l.cop(lerp(u0,u1+.22*(max(0,1-abs(2*u-1))-.5),v),math.radians(lerp(-sp,sp,u)),g+.005*v,.092,.008),l.wSh,12,nv-1,c_,t_,rim=.010,lift=.0035,solid=True)
        for o in(-.10,.02,.13): ribbon(sh,[l.cop(lerp(-.26,.40,t)+o,math.radians(lerp(80,-80,t)),.0225,.092) for t in np.linspace(0,1,12)],l.copax,.018,.0045,C3,l.wSh)
        for k in(1,-1): sh.tube([l.cop(.44-.16*abs(t)+.10*math.sin(t*5)*k*.4,math.radians(52*t),.0255,.092) for t in np.linspace(-1,1,11)],.0022,M2,l.wSh,4,False)
        # bracers: leather, and a silver guard with curling branches cut into it
        sh.sign=ax=l.armax(l.f,l.h); sh.plate(lambda u,v:(lambda t:l.fore(t,lerp(.12,.93,v),.007))(u*2*math.pi),l.wFo,22,4,L2,L2,rim=.010,lift=.002,closed=True)
        gd=lambda t,q,g=0.:l.fore(t,q,.0135+g+.012*(1-q)**2+.004*peak(t,.4)); lo=lambda t:.20-.10*peak(t,.8)+.03*bump(abs(t)-1.0,.25)
        sh.plate(lambda u,v:(lambda t:gd(t,lerp(lo(t),.86+.03*peak(t,.6),v)))(lerp(-1.35,1.35,u)),l.wFo,14,4,M1,M1,rim=.010,lift=.004,thick=.005,solid=True)
        for k in(1,-1):
            sh.tube([gd(k*(.10+.42*math.sin(math.pi*t)**1.2),lerp(.24,.82,t),.0030) for t in np.linspace(0,1,11)],.0030,M2,l.wFo,4,False)
            for q_,r_ in((.36,.30),(.58,.34),(.74,.22)): sh.tube([gd(k*(.66+r_*(1-t*.75)*math.cos(t*5.2+2.6)),q_+.085*(1-t*.75)*math.sin(t*5.2+2.6),.0030) for t in np.linspace(0,1,10)],.0026,M2,l.wFo,4,False)
        for q in(.32,.56,.78): ribbon(sh,[l.fore(t,q,.011) for t in np.linspace(1.32,2*math.pi-1.32,9)],ax,.014,.004,L1,l.wFo)
        l.cuff(L2,L1,.004,-.030)
        # tall green leather boots, folded at the knee, with toggles down the shin
        z1=KZ-.055; l.boot(L3,L3,L1,z1,.007,.085); sh.sign=l.shinax
        ribbon(sh,[l.shin(0,z,.0095) for z in np.linspace(.135,z1-.075,8)],l.shinax,.050,.003,L2,l.wLo)
        for z in(.165,.215,.265,.315):
            for k in(1,-1): p=l.shin(k*.42,z,.012); sh.stud(p,p-l.shinax(p),.0055,M2,l.wLo,.6,6)
            sh.tube([l.shin(t,z+.004*math.cos(t*5),.0165) for t in np.linspace(-.42,.42,6)],.0040,M2,l.wLo,5,False)
        p=l.shin(1.1,z1-.040,.026); sh.stud(p,p-l.shinax(p),.0070,M2,l.wLo,.6,6)
    # ---- deep hood, a wrap over the nose and mouth, and a heavy cowl wound round the neck
    at,hc=hood(F,H,C1,C1,1.0,.020,.018,40,10,peakz=.026); ribbon(H,[at(0,v)+Z*.001 for v in np.linspace(.05,.92,12)],lambda p:hc,.010,.003,L2,F.wH)
    hd=B.base['head_01']['bvh']; c=F.hc; zn=J['Head'][2]+.074; zl=J['Head'][2]-.045   # the wrap follows the face
    def wrapped(u,v):
        a=lerp(-1.75,1.75,u); z=lerp(zl,zn+.012*peak(a,.45)+.010*step((abs(a)-.6)/.8),v); o=np.array([c[0],c[1]+.01,z]); d=np.array([math.sin(a),-math.cos(a),0]); r=[]
        for e in(-.16,0,.16): q=np.array([math.sin(a+e),-math.cos(a+e),0]); h=hd.ray_cast(Vector(o+q*.3),Vector(-q),.3)[0]; r.append(np.linalg.norm(np.array(h)-o)*math.cos(e) if h else .06)
        return o+d*(max(r)+.006+.0025*math.sin(z*150+a*1.5)*(1-v)-.004*step((abs(a)-1.3)/.4))
    H.sign=lambda p:np.array([c[0],c[1]+.01,p[2]]); H.plate(wrapped,F.wH,22,8,L2,L2,rim=.008,lift=.002,thick=.004,solid=True)
    H.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]-.05]); wn=lambda p:(lambda k:{'PT_Head':.35*k,'PT_Neck':.45,'PT_Spine3':.55-.35*k})(step((p[2]-F.zc)/.06)); zc=F.zc
    for z0,z1,g0,g1,ph in((zc-.060,zc+.030,.098,.046,.6),(zc-.030,zc+.052,.084,.034,2.4),(zc-.002,zc+.072,.064,.024,4.),(zc+.022,zc+.086,.044,.016,1.2)):
        H.plate(lambda u,v:(lambda a:F.ell(a,(lerp(g0,g1,v**.8)+.012*math.sin(math.pi*v))*(1-.30*F.bk(a))+.006*math.cos(5*a+ph)+.003*math.sin(11*a+ph),lerp(z0-.030*peak(a-.25,1.)+.010*math.sin(2*a+ph)+.004*math.sin(9*a),z1,v)))(u*2*math.pi),wn,28,3,C1,C1,rim=.010,lift=.002,thick=.005,closed=True,only='bottom')
    lend(F,C2,L2,L3,None,'naked_gauntlets_s_01',arm_from=.94); F.write('ranger')

if __name__=='__main__':
    os.makedirs(OUT,exist_ok=True); ALL=dict(watch=watch,veteran=veteran,ranger=ranger); pick=sys.argv[4:]
    for n in[x for x in pick if x in ALL] or ALL:
        for x in[x for x in pick if x in('Male','Female')] or['Male','Female']: ALL[n](x)
