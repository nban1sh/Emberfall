"""Models what new characters start in: the recruit's padded jerkin (warrior), the novice's robe (arcanist), the acolyte's robe
(cleric), the shadowed jerkin (stalker), and the trousers and boots all four share. Humble, worn things: the first crypt sets
should look like a step up. Built from the townspeople's pieces (build_townsfolk.py), but split by slot like the players' armour.
The stalker's hood is the rangers' (assets/characters/uniforms). data/items.json look.models names the files and the colours;
trousers and boots take the colours of whatever is worn on the chest.
First fill /tmp/smooth (see refine_parts.py), then:
  python3 assets/characters/authoring/build_starters.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/starters [recruit|novice|acolyte|shadow|common] [Male|Female]"""
import sys,os
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from build_townsfolk import *

def sleeves(F,*a,**k):
    """the arms without the hands, which are a slot of their own"""
    arms(F,*a,**k); F.lent=[x for x in F.lent if 'gauntlets' not in x[0]]
def patch(F,a,z,w,h,col,at):
    """a sewn-on patch with stitches round it"""
    sh=F.suit; sh.sign=F.axis; f=lambda u,v:at(a+w*(2*u-1),z+h*(2*v-1)); sh.plate(f,F.wS,4,4,col,col,rim=.005,lift=.0012,thick=.003,solid=True)
    for u,v in[(x,y) for x in(.2,.5,.8) for y in(0,1)]+[(x,y) for x in(0,1) for y in(.25,.75)]: p=f(u,v); n=unit(p-F.axis(p)); d=unit(f(u,.5)-p) if v in(0,1) else unit(f(.5,v)-p); sh.tube([p-d*.006+n*.002,p+n*.004,p+d*.007+n*.002],.0016,L2,F.wS(p),4,False)
# ================================================================ cloth1 the main colour, cloth2 the second, cloth3 the trousers
def recruit(F):
    """a sleeveless padded jerkin over a linen shirt, with one leather shoulder"""
    sh=F.suit; F.shirt(C2,.95,(18,18,QUILT),40,13); z0=.80
    for a0,a1 in((.05,1.50),(1.60,pi-.04)):
        for k in(1,-1): F.flap(*sorted((k*a0,k*a1)),z0,.006 if a0<1 else .001,C2,L2,10,3,fold=.008,flare=.10,mail=(6,18*(.985-z0),QUILT))
    for z in np.linspace(1.08,F.zsh-.075,4): p=F.coat(0,z,.004); [sh.tube([p+X*k*.034,p+X*k*.012-Y*.005,p-Y*.006],.0036,L2,F.wT(p),5,False) for k in(1,-1)]; sh.stud(p-Y*.004,-Y,.0080,L3,F.wT(p),.6,7)
    collar(F,C1,C1,.026,.018,.004); sleeves(F,C1,'long',L2,.010)
    for l in F.limbs():
        sh.sign=l.copax; col,g=(L1,.014) if l.k>0 else (C2,.010); sh.plate(lambda u,v:l.cop(lerp(-.50,.58+.10*(max(0,1-abs(2*u-1))-.5),v),math.radians(lerp(-80,80,u)),g,.100),l.wSh,12,4,col,L2,rim=.009,lift=.002,solid=True)
        if l.k>0: [sh.stud(p,p-l.cx,.006,M2,l.wSh,.6,6) for p in(l.cop(.42,math.radians(x),.020,.100) for x in(-55,0,55))]
    leather_belt(F,1.0,.046,L1,M2,.006); F.pouch(-1.20,.955,.040,.044,.030,L1,L2,M2); patch(F,.62,.875,.20,.030,C1,lambda a,z:F.coat(a,z,.012,flare=.10,fold=.008))
def novice(F):
    """a faded robe with a wide hem, a short cape, a satchel for books and a vial of ink"""
    sh=F.suit; at=gown(F,.17,.135,.020,10); body(F,C1,.98); skirt(F,at,.175,C1,C2,band=.050)
    cape=F.mantle(lambda a:lerp(6,26,math.sin(a)**2)-8*max(0,math.cos(a))**3,C2,C2,seg=52,n=6,off=.022,side=.010); collar(F,C1,C2,.032,.018); p=cape(0,.55); slab(sh,p,-Y+Z*.5,Z,.013,.013,.009,M2,F.wT(p),2.,12)
    rope_belt(F,.995,L3); satchel(F,-1.45,L1,L2,L2); vial(F,.95,M3); sleeves(F,C1,'wide',C2)
    x0=lerp(abs(F.J['LeftForeArm'][0]),abs(F.J['LeftHand'][0]),.55); later(F,'cloth_00_body',C2,None,lambda p:abs(p[0])>x0)   # an undersleeve, so the wide cuff never shows a gap
def acolyte(F):
    """a robe of undyed wool, a plain tabard, the hood lying back on the shoulders, and the fort's star on a cord"""
    sh=F.suit; at=gown(F,.17,.135,.020,10); w=wGown(F); body(F,C1,.98); skirt(F,at,.175,C1,C1,band=.030); sh.sign=F.axis
    f=lambda u,v:(lambda z:(lambda a:at(a,z,.012) if z<1.0 else F.B.torso(a,z,.022))((2*u-1)*.080/(.17+.18*max(.9-z,0))))(lerp(.36,F.zsh-.05,v)); sh.plate(f,w,6,20,C3,L3,rim=.008,lift=.002,thick=.004,solid=True)
    cape_hood(F,C2,C2,(2,24)); p=F.B.torso(0,F.zsh-.150,.036); star(sh,lambda x,y,g:p+X*x+Z*y-Y*g,.028,M1,F.wT(p),.008)
    for k in(1,-1): sh.tube(curve([p+Z*.024,F.B.torso(k*.20,F.zsh-.09,.036),F.B.torso(k*.34,F.zsh-.045,.036)],10),.0026,L2,F.wT,4,False)
    rope_belt(F,.995,L3); book(F,-1.35,L1,C2); sleeves(F,C1,'long',L3,.012)
def shadow(F):
    """a dark layered coat with ragged tails, crossed belts and bound forearms"""
    sh=F.suit; body(F,C2); rag=lambda k:(lambda u:.026*abs(math.sin(u*9+k))**1.4)
    for a0,a1,z0,g,k in((.30,1.50,F.kz-.02,.010,0.),(-1.50,-.30,F.kz+.01,.010,1.3),(1.36,3.08,F.kz-.09,.002,2.1),(-3.08,-1.36,F.kz-.07,.002,3.4)): F.flap(a0,a1,z0,g,C3,C3,14,6,rag=rag(k),flare=.17,rim=.006)
    vest(F,C3,L2,.985,.013,True,'lace'); leather_belt(F,1.0,.046,L1,M2,.008)
    F.mantle(lambda a:lerp(-8,18,math.sin(a)**2)+5*abs(math.sin(4*a+.4)),C1,C1,seg=60,n=6,off=.030)
    P=[F.coat(a,.945+.035*math.sin(a-.5),.026-.012*F.bk(a)) for a in F.B.A[::2]]; ribbon(sh,P,F.axis,.030,.006,L2,F.wS,True); F.pouch(1.15,.945,.040,.046,.032,L1,L2,M2); F.pouch(-1.30,.930,.032,.040,.026,L2,L1,M2)
    sleeves(F,C2,'long',L2)
    for l in F.limbs(): ribbon(sh,[l.fore(t,lerp(.30,.86,t/(6*pi)),.0105) for t in np.linspace(0,6*pi,37)],l.armax(l.f,l.h),.020,.003,L1,l.wFo)
def common(F):
    """patched trousers, and ankle boots with a turned cuff and a strap"""
    boots=Shape(); boots.rows=2; LJ=F.J['LeftLeg'][2]
    for l in F.limbs():
        F.suit.sign=l.legax
        if l.k>0: F.suit.plate(lambda u,v:l.leg(lerp(-.75,.75,u),lerp(LJ-.050,LJ+.055,v),.011),l.wKn,8,5,L3,L3,rim=.006,lift=.0012,thick=.003,solid=True)
    legs_=F.suit; F.suit=boots
    for l in F.limbs():
        l.boot(L1,L2,L2,.265,.005,.044); boots.sign=l.footax; boots.plate(lambda u,v:l.foot(math.radians(lerp(-84,84,u)),lerp(.58+.14*abs(2*u-1),.985,v),.010),l.wBo,10,4,L2,L2,rim=.007,lift=.002,thick=.004,solid=True)   # toe cap
        ribbon(boots,[l.shin(t,.150,.010) for t in circle(20)],l.shinax,.022,.005,L2,l.wLo,True); p=l.shin(l.k*1.2,.150,.018); boots.stud(p,p-l.shinax(p),.008,M2,l.wLo,.5,7)
    F.suit=legs_; F.B.lend(legs_,'cloth_00_legs',C3); F.B.lend(boots,'cloth_00_boots',L1); return {'legs':legs_,'boots':boots}
if __name__=='__main__':
    ALL=dict(recruit=recruit,novice=novice,acolyte=acolyte,shadow=shadow,common=common); os.makedirs(OUT,exist_ok=True); pick=sys.argv[4:]
    for n in[x for x in pick if x in ALL] or ALL:
        for x in[x for x in pick if x in('Male','Female')] or['Male','Female']:
            F=Figure(x); s=ALL[n](F) or {'body':F.suit}; [F.B.lend(F.suit,*a) for a in F.__dict__.get('lent',[])]; F.B.write(s,UV,f'{OUT}/{n}_{x.lower()}_{{}}.glb')
