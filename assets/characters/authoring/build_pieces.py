"""Models the helmets, gloves, legs and boots that belong to no set: what the smith makes in heavy, medium and light, each with a
plain cut (tiers 1 and 2) and a fine one (tiers 3 to 5), and what is found or bought early on. They go with the chest pieces of
build_chests.py and are built from the same parts. Every file holds one piece for one slot.
data/items.json look.fine names the files; the colors come from whatever is worn on the chest. First fill /tmp/smooth (see
refine_parts.py), then:
  python3 assets/characters/authoring/build_pieces.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters/pieces [heavy_helmet|felt_boots|...] [Male|Female]
  python3 assets/characters/authoring/stiff_plates.py assets/characters/pieces/*.glb
Colors as in build_chests.py: metal1 brass, metal2 plate, metal3 mail, cloth3 the trousers, leather1 and leather2 leather."""
import sys,os
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from build_chests import *

RINGS=1/RING
def tiles(sh,at,ax,zz,aa,w,L,cols,wt,edge=.55):
    """lapped scales on the surface at(a,z,off) round ax, the lowest row first; aa: the angles of a row, w half a scale's width"""
    half=(aa[1]-aa[0])/2
    for k,z in enumerate(zz):
        for i,a in enumerate(aa+half*(k%2)):
            p=at(a,z,.003); d=unit(at(a,z-.03,.009)-p); m=unit(p-ax(p)); s=unit(np.cross(d,m)); Q=[(-w,0),(0,0),(w,0),(-w,edge*L),(0,.6*L),(w,edge*L),(0,L)]
            sh.add([p+s*x+d*y+m*(.007-.004*(x/w)**2+.05*y) for x,y in Q],[(0,1,4,3),(1,2,5,4),(3,4,6),(4,5,6)],cols[(i*7+k*3)%len(cols)],wt(p) if callable(wt) else wt)
def strapped(sh,at,ax,a0,a1,z,w,col,wt,buckle=M1,at_=.25):
    """a strap over at(a,z,off) from a0 to a1, with a buckle"""
    P=[at(a,z,.004) for a in np.linspace(a0,a1,13)]; ribbon(sh,P,ax,w,.005,col,wt); i=max(1,int(12*at_)); n=unit(P[i]-ax(P[i])); sh.buckle(P[i]+n*.008,unit(P[i+1]-P[i-1]),Z,n,w+.006,w+.008,.0028,buckle,wt)
# ================================================================ helmets
def head(F): h=Head(F); h.b=h.zb-.020; return h   # b: the brow line, where headgear ends
def around(h): return lambda p:np.array([h.c[0],h.c[1],min(p[2],h.zb)])
def wNeck(F,h):
    """a curtain hangs from the head and lies on the shoulders"""
    def w(p):
        k=step((p[2]-F.zc)/.06); q=step((p[2]-(h.J-.045))/.06); r={'PT_Head':q+(1-q)*.35*k,'PT_Neck':(1-q)*.45,'PT_Spine3':(1-q)*(.55-.35*k)}; return{b:x for b,x in r.items() if x>1e-4}
    return w
def ear(h,a,z): return .010*bump(abs(wrap(a))-1.62,.42)*bump(z-h.J-.085,.055)   # room for the ears
def draped(F,h,g=.016,out=.066):
    """the surface from the head down over the neck to the shoulders: at(a,z,off)"""
    def at(a,z,o=0.):
        k=step((z-(h.J-.060))/.075); f=F.ell(a,o+lerp(.030,out*(1-.25*F.bk(a)),step((h.J-.02-z)/.09)),z); return h.at(a,max(z,h.J-.055),g+o+F_bk(a)*(.004+.013*bump(z-h.J-.095,.070))+ear(h,a,z))*k+f*(1-k)
    return at
def curtain(F,h,col,trim,a0=1.20,mail=(56,.27*RINGS),g=.016,out=.066,n=22,back=.30):
    """hangs from the brow line round the back of the head down to the shoulders"""
    at=draped(F,h,g,out); h.H.sign=lambda p:np.array([h.c[0],h.c[1]-.01,p[2]])
    def f(u,v): a1=a0+back*step((.42-v)/.42); return at(lerp(a1,2*pi-a1,u),lerp(F.zc-.030,h.b+.012,v))
    h.H.plate(f,wNeck(F,h),n,9,col,trim,rim=.008,lift=.0015,thick=.004,solid=True,mail=mail); return at
def low(h,edge): return lambda a:h.b+edge-.022*F_bk(a)
F_bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.30)
def bowl(h,col,trim,edge=.004,g=.020,ridge=None,w=.022,studs_=None):
    """an iron cap that sits just over the brows; ridge: the color of the bands over it"""
    hz=h.zt-h.zb; H=h.H; C=np.array([h.c[0],h.c[1],h.zb]); e=low(h,edge)
    H.plate(lambda u,v:(lambda a:h.over(a,lerp(e(a),h.zt-.0006,math.sin(v*pi/2)),g))(u*2*pi),h.w,40,9,col,trim,rim=.011,lift=.003,thick=.005,closed=True,only='bottom'); H.stud(np.array([h.c[0],h.c[1],h.zt+g-.003]),Z,.012+.10*g,col,h.w,.5,9)
    arc=lambda a:[h.over(a,h.zb+hz*math.sin(q),g+.001) for q in np.linspace(.02,1.50,8)]+[h.over(a+pi,h.zb+hz*math.sin(q),g+.001) for q in np.linspace(1.50,.02,8)]
    for a in ridge[1] if ridge else (): P=arc(a); ribbon(H,P,lambda p:C,w,.005,ridge[0],h.w); [H.stud(p+unit(p-C)*.005,p-C,.0045,studs_,h.w,.6,6) for p in P[1:-1:2] if studs_]
    return arc
def browband(h,z,w,g,col,stud=None,n=14,t=.005):
    at=lambda a:h.over(a,z-.022*F_bk(a),g); ribbon(h.H,[at(a) for a in circle(40)],h.H.sign,w,t,col,h.w,True); [h.H.stud(p+unit(p-h.H.sign(p))*t,p-h.H.sign(p),.0050,stud,h.w,.6,6) for p in(at(a+pi/n) for a in circle(n)) if stud]
def nasal(h,col,trim,g=.022,low=-.050,w=.125):
    ze=h.J+.098; h.H.plate(lambda u,v:(lambda x,z:h.at(x*lerp(w,w*.72,v)*(1+.35*(1-v)**4),z,g+.010*(1-abs(x))*(1-.4*v)))(2*u-1,lerp(ze+low,h.b+.030,v)),h.w,4,6,col,trim,rim=.005,lift=.0015,thick=.005,solid=True)
def cheeks(h,col,trim,a0=.92,a1=1.75,z0=-.030,g=.015,cut=.30,rim=.009,only=(1,-1)):
    """hinged plates before the ears, cut back at the mouth"""
    for k in only:
        h.H.plate(lambda u,v:(lambda a:h.at(k*a,lerp(h.J+z0+.045*u*u,h.b+.012,v),g+ear(h,a,lerp(h.J,h.b,v))))(lerp(a0+cut*bump(v-.42,.26)*(1-u),a1,u)),h.w,8,8,col,trim,rim=rim,lift=.003,thick=.005,solid=True); p=h.at(k*(a1-.30),h.b-.020,g+.007); h.H.stud(p,p-h.H.sign(p),.008,M1,h.w,.5,8)
def cowl(F,H,col,big=1.,layers=3,trim=None):
    """cloth wound or gathered round the neck, under a hood"""
    zc=F.zc; H.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]-.05]); wn=lambda p:(lambda k:{'PT_Head':.35*k,'PT_Neck':.45,'PT_Spine3':.55-.35*k})(step((p[2]-zc)/.06))
    for z0,z1,g0,g1,ph in((zc-.050,zc+.036,.094,.044,.6),(zc-.020,zc+.056,.076,.030,2.4),(zc+.010,zc+.078,.052,.018,4.))[:layers]:
        H.plate(lambda u,v:(lambda a:F.ell(a,big*(lerp(g0,g1,v**.8)+.010*math.sin(pi*v))*(1-.28*F.bk(a))+.005*math.cos(5*a+ph),lerp(z0-.026*peak(a-.2,1.)+.008*math.sin(2*a+ph),z1,v)))(u*2*pi),wn,28,3,col,(trim or col) if ph==.6 else col,rim=.010,lift=.002,thick=.005,closed=True,only='bottom')
def feather(sh,p,d,up,L,w,col,wt):
    """a quill feather from p along d, bending towards up"""
    d=unit(d); up=unit(up-d*(np.asarray(up)@d)); s=np.cross(d,up); G=[]
    for t,k in((0,.12),(.14,.55),(.35,.95),(.6,1.),(.82,.75),(.94,.4),(1.,.05)): c=p+d*L*t+up*L*.35*t*t; G.append([c+s*w*k,c+up*.0035,c-s*w*k,c-up*.0030])
    sh.grid(G,col,wt,True); sh.tube([p-d*.012,p+d*L*.5+up*L*.0875+up*.004,p+d*L*.95+up*L*.316+up*.003],.0022,L3,wt,4,False)

def heavy_helmet(F,h):
    """a riveted iron cap with a nose guard and a curtain of mail"""
    curtain(F,h,M3,L2); h.H.sign=around(h); bowl(h,M2,M2,.002,.020,(M3,(0,pi/2))); browband(h,h.b+.014,.028,.021,M3,M1); nasal(h,M2,M2)
def heavy_fine_helmet(F,h):
    """a keeled helm with a brass brow, long cheek plates and lames down the neck"""
    H=h.H; H.sign=lambda p:np.array([h.c[0],h.c[1],p[2]]); at=draped(F,h,.010,.074); zz=np.linspace(F.zc-.018,h.b-.012,5)
    for i in range(4): H.plate(lambda u,v:at(lerp(1.62+.10*(3-i),2*pi-1.62-.10*(3-i),u),lerp(zz[i]-.010,zz[i+1]+.006,v),.007*(1-v)+.002*(3-i)),wNeck(F,h),20,2,M2,M1 if i==0 else M2,rim=.008,lift=.003,thick=.005,solid=True)
    H.sign=around(h); bowl(h,M2,M2,-.002,.022); cheeks(h,M2,M1,.66,1.78,-.036,.024,.32)
    H.plate(lambda u,v:(lambda a:h.over(a,lerp(h.b-.004+.012*peak(a,.35),h.b+.020+.034*peak(a,.40),v),.029))(lerp(-1.62,1.62,u)),h.w,26,2,M2,M1,rim=.007,lift=.0025,thick=.005,solid=True)
    C=np.array([h.c[0],h.c[1],h.zb]); hz=h.zt-h.zb; G=[]   # the comb runs from the brow to the nape
    for q in np.linspace(.34,pi-.06,19): a=0 if q<pi/2 else pi; p=h.over(a,h.zb+hz*math.sin(q),.022); n=unit(p-C); y=.006+.026*math.sin(pi*(q-.30)/(pi-.40))**.8; G.append([p+X*x+n*o for x,o in((-.012,-.004),(-.007,.006),(-.0028,y),(.0028,y),(.007,.006),(.012,-.004))])
    H.grid(G,lambda i,j:M1 if j==2 else M2,h.w,True); H.cap(G[0],M2,h.w); H.cap(G[-1],M2,h.w)
def chain_coif_helmet(F,h):
    """a hood of mail with a leather band round the brow"""
    H=h.H; H.sign=around(h); a0=.98; hz=h.zt-h.zb
    H.grid([[h.over(a,h.b+(h.zt-h.b-.0003)*math.sin(q),.014) for a in circle(40)] for q in np.linspace(0,1.565,10)],M3,h.w,True,(66,RINGS))
    curtain(F,h,M3,M3,a0,(56,.29*RINGS),.016,.090,26,0.); H.sign=lambda p:np.array([F.nc[0],F.nc[1],p[2]])
    H.plate(lambda u,v:F.ell(u*2*pi,lerp(.092,.020,v**.7)*(1-.22*F.bk(u*2*pi)),lerp(F.zc-.040-.022*peak(u*2*pi,1.),h.J-.030,v)),wNeck(F,h),34,5,M3,M3,rim=.006,lift=.001,thick=.004,closed=True,only='bottom',mail=(62,.13*RINGS))
    H.sign=around(h); browband(h,h.b+.016,.026,.021,L1,M1,10)
    for k in(1,-1): P=[h.at(k*lerp(a0+.02,.98,t),lerp(h.zb,h.J-.030,t),.020) for t in np.linspace(0,1,8)]; ribbon(H,P,H.sign,.012,.004,L2,h.w)
def barrowguard_helmet(F,h):
    """an old helm out of the barrows: brass rings round the eyes and brass ribs"""
    H=h.H; curtain(F,h,M3,M3,1.42); H.sign=around(h); arc=bowl(h,M2,M1,.006,.020,(M1,(0,pi/2)),.018); ze=h.J+.100
    for k in(1,-1):
        H.plate(lambda u,v:h.at(k*(.42+lerp(.46,.25,v)*math.cos(u*2*pi)),ze+lerp(.046,.023,v)*math.sin(u*2*pi)+.003,.021+.006*v*(1-v)*4),h.w,24,2,M2,M2,edges='',closed=True,thick=.005); H.tube([h.at(k*(.42+.25*math.cos(t)),ze+.003+.023*math.sin(t),.026) for t in circle(20)],.0040,M1,h.w,5)
        H.plate(lambda u,v:h.at(k*lerp(.16,1.05,u),lerp(ze+.036,h.b+.012,v),.024),h.w,8,2,M2,M1,rim=.005,lift=.002,thick=.005,solid=True)
    nasal(h,M1,M1,.026,-.056,.110); cheeks(h,M2,M1,1.02,1.72,-.014,.017,.16)
    for i in range(16): a=2*pi*i/16; p=h.over(a,h.b+.012-.022*F_bk(a),.024); H.stud(p,p-H.sign(p),.0042,M1,h.w,.6,6)
def crested_helmet(F,h):
    """a bright helm under a tall crest of horsehair"""
    H=h.H; curtain(F,h,M3,L2,1.30); H.sign=around(h); bowl(h,M2,M1,-.002,.022); browband(h,h.b+.018,.014,.022,M1); cheeks(h,M2,M1,.86,1.74,-.030,.018,.30); C=np.array([h.c[0],h.c[1],h.zb]); hz=h.zt-h.zb; rs=np.random.RandomState(4)
    H.plate(lambda u,v:(lambda a:h.over(a,h.b+.002,.024)+np.array([math.sin(a)*.25,-math.cos(a),0])*(1-v)*.030-Z*.012*(1-v))(lerp(-1.1,1.1,u)),h.w,14,2,M2,M1,rim=.007,lift=.002,thick=.005,solid=True)
    at=lambda q:h.over(0 if q<pi/2 else pi,h.zb+hz*math.sin(q),.022); Q=np.linspace(.42,2.95,15); P=[at(q) for q in Q]; ribbon(H,P,lambda p:C,.024,.016,M1,h.w)
    for i,q in enumerate(np.linspace(.46,2.90,30)):
        p=at(q); n=unit(p-C); L=.074*(.72+.28*math.sin(pi*(q-.4)/2.6))
        for x in(-.0055,.0055): b=p+n*.012+X*x; horn(H,[b,b+n*L*.5+Y*.006,b+n*L*rs.uniform(.92,1.08)+Y*.026+X*x*.7],[.0085,.0105,.0015],C2 if i%6 else C1,h.w,6,.8)
def medium_helmet(F,h):
    """a cap of hardened leather panels with flaps over the ears and neck"""
    H=h.H; H.sign=lambda p:np.array([h.c[0],h.c[1],p[2]]); H.plate(lambda u,v:(lambda a:h.at(a,lerp(h.J-.034+.018*abs(math.cos(a)),h.b+.012,v),.014+.010*(1-v)+ear(h,a,lerp(h.J,h.b,v))))(lerp(1.06,2*pi-1.06,u)),h.w,24,5,L1,L3,rim=.010,lift=.0025,thick=.005,solid=True)
    H.sign=around(h); bowl(h,L1,L2,.002,.015,(L2,(0,pi/3,-pi/3)),.014); browband(h,h.b+.014,.026,.017,L2,M1,12); H.stud(np.array([h.c[0],h.c[1],h.zt+.014]),Z,.012,M1,h.w,.7,9)
    for k in(1,-1): H.tube([h.at(k*1.22,h.J-.012,.014),h.at(k*.95,h.J-.028,.010),h.at(k*.50,h.J-.044,.008)],.0040,L2,h.w,5,False)
def medium_fine_helmet(F,h):
    """a cap of small scales with a trimmed leather brow and cheek flaps"""
    H=h.H; at=curtain(F,h,L1,M1,1.22,None,.017,.072); ax=lambda p:np.array([h.c[0],h.c[1],p[2]]); hz=h.zt-h.zb; C=np.array([h.c[0],h.c[1],h.zb])
    for i,z in enumerate(np.arange(F.zc+.006,h.b+.010,.026)): x=1.40+.26*step((h.J+.02-z)/.10); tiles(H,at,ax,[z],np.linspace(x,2*pi-x,17)+(.05 if i%2 else -.05),.0155,.038,(M2,M2,M3),wNeck(F,h))
    H.sign=around(h); bowl(h,L2,L2,.002,.014); r=.105; over=lambda a,z,o:h.over(a,h.zb+hz*math.sin(min(z/r,1.56)),.015+o)
    for i,q in enumerate(np.linspace(.20,1.46,8)): n=max(int(30*math.cos(q)**.8),6); tiles(H,lambda a,z,o:over(a+.1*i,z,o),lambda p:C,[q*r],circle(n),.0165 if n>6 else .013,.036 if n>6 else .028,(M2,M2,M3),h.w)
    H.stud(np.array([h.c[0],h.c[1],h.zt+.016]),Z,.020,M1,h.w,.9,10); cheeks(h,L1,M1,.95,1.60,-.020,.018,.18)
    H.plate(lambda u,v:(lambda a:h.over(a,lerp(h.b-.004+.006*peak(a,.5),h.b+.026+.018*peak(a,.5),v)-.022*F_bk(a),.027))(u*2*pi),h.w,40,2,L1,M1,rim=.006,lift=.0025,thick=.005,closed=True,edges='v')
def thornwood_helmet(F,h):
    """a hunter's peaked cap with two feathers"""
    H=h.H; h.crop(.030); h.dome(C2,C2,lambda a:h.b+.024-.020*F.bk(a),.014,lambda a,v:.030*math.sin(pi*v)*(1+.5*math.cos(a))+.003*math.sin(7*a)*v)
    H.sign=around(h); e=lambda a:h.b+.016-.022*F.bk(a); H.plate(lambda u,v:(lambda a:h.at(a,e(a)+.044*v*(1-.65*peak(a,.8)),.018+.020*v)+np.array([0,-1,-.15])*.050*peak(a,.95)*v)(u*2*pi),h.w,44,3,C2,L2,rim=.008,lift=.002,thick=.005,closed=True,solid=True)
    p=h.at(1.15,h.b+.034,.034); n=unit(p-H.sign(p)); feather(H,p,Y*.95+Z*.42+n*.12,Z+n*.3,.165,.0150,C1,h.w); feather(H,p-Z*.010+n*.004,Y*.98+Z*.18+n*.18,Z,.125,.0130,L3,h.w); H.stud(p+n*.004,n,.010,M1,h.w,.6,9)
def nightrunner_helmet(F,h):
    """a deep dark hood and a cloth over the mouth"""
    H=h.H; at,hc=hood(F,H,C3,L2,1.0,.018,.016,40,10,peakz=.028); ribbon(H,[at(0,v)+Z*.001 for v in np.linspace(.05,.92,12)],lambda p:hc,.012,.003,L2,h.w)
    H.sign=lambda p:np.array([h.c[0],h.c[1]+.01,p[2]]); H.plate(lambda u,v:(lambda a:h.at(a,lerp(h.J-.048,h.J+.072+.012*peak(a,.45)+.010*step((abs(a)-.6)/.8),v),.011+.010*peak(a,.40)+.0022*math.sin(v*17+a*1.5)*(1-v)))(lerp(-1.75,1.75,u)),h.w,24,8,L3,L3,rim=.007,lift=.0015,thick=.004,solid=True); cowl(F,H,C3,.95,3)
def light_helmet(F,h):
    """a plain cloth hood"""
    at,hc=hood(F,h.H,C3,C1,1.02,.006,.012,40,10,peakz=.022); ribbon(h.H,[at(0,v)+Z*.001 for v in np.linspace(.10,.92,12)],lambda p:hc,.007,.0025,C2,h.w); cowl(F,h.H,C3,.92,3,C1)
def light_fine_helmet(F,h):
    """a hood with a wide sewn border, signs along it, and a long tail"""
    H=h.H; at,hc=hood(F,H,C3,C1,1.03,.014,.016,44,11,peakz=.036); c=H.sign
    H.sign=lambda p:hc; H.plate(lambda u,v:(lambda p:p+unit(p-hc)*.004)(at(u,lerp(.045,.30+.05*peak(u*2*pi,.6),v))),h.w,44,3,C2,C1,rim=.007,lift=.002,thick=.003,closed=True,edges='v')
    for i in range(14):
        u=(i+.5)/14
        if .36<u<.64: continue
        p,q,r=(np.array(at(u+x,y)) for x,y in((0,.16),(.012,.16),(0,.22))); n=unit(p-hc); a=unit(q-p); b=unit(r-p); H.tube([p+n*.009+a*x+b*y for x,y in((0,.012),(.007,0),(0,-.012),(-.007,0))],.0018,M1,h.w,4)
    p=np.array(at(0,.80)); T=curve([p-Y*.020,p+Y*.045+Z*.004,p+Y*.085-Z*.060,p+Y*.082-Z*.150],12); horn(H,T,[.034,.033,.030,.026,.022,.019,.016,.014,.012,.010,.009,.006],C3,h.w,9); H.stud(T[-1],-Z,.010,M1,h.w,1.2,8); cowl(F,H,C2,.95,3,C1); p=F.ell(0,.088,F.zc-.020); slab(H,p,-Y,Z,.016,.016,.010,M1,{'PT_Spine3':1.},2.,12); slab(H,p-Y*.009,-Y,Z,.008,.008,.006,M2,{'PT_Spine3':1.},2.,8)
def wayfarer_helmet(F,h):
    """a traveller's cowl: a worn hood in two cloths, patched and stitched"""
    H=h.H; at,hc=hood(F,H,C2,C2,1.05,.002,.014,38,9,peakz=.014,fold=.011); cowl(F,H,C2,1.08,3)
    H.sign=lambda p:hc; H.plate(lambda u,v:(lambda p:p+unit(p-hc)*.003)(at(lerp(.10,.19,u),lerp(.30,.56,v))),h.w,4,4,C1,C1,rim=.005,lift=.001,thick=.003,solid=True)
    for i in range(26):
        u=(i+.5)/26; p,q=np.array(at(u,.075)),np.array(at(u,.125)); n=unit(p-hc); H.tube([p+n*.002,(p+q)/2+n*.005,q+n*.002],.0019,L3,h.w,4,False)
    for k in(1,-1): H.tube(curve([F.ell(k*.10,.060,F.zc+.004),F.ell(k*.16,.088,F.zc-.050),F.ell(k*.20,.086,F.zc-.110)],8),.0036,L3,{'PT_Spine3':1.},5,False); p=F.ell(k*.20,.086,F.zc-.114); H.stud(p,-Z,.008,L2,{'PT_Spine3':1.},1.2,7)
# ================================================================ gloves
def palmax(l): return lambda p:np.array([p[0],l.h[1],l.h[2]])
def back(l,sh,x0,x1,col,trim,g=.006,span=68,rim=.006,point=0.,keel=0.,nu=10):
    """a plate over the back of the hand"""
    sh.plate(lambda u,v:l.hand(math.radians(lerp(-span,span,u)),lerp(x0,x1-point*abs(2*u-1),v),g+.003*v+keel*max(0,1-abs(2*u-1)/.4)),l.wHa,nu,2,col,trim,rim=rim,lift=.002,thick=.004,solid=True)
def bands(l,sh,xs,col,g,w=.014,t=.004,tilt=.006):
    for i,x in enumerate(xs): ribbon(sh,[l.hand(a,x+tilt*math.sin(a+i*2.1),g+.001*(i%2)) for a in circle(20)],palmax(l),w,t,col,l.wCu if x<0 else l.wHa,True)
def wristbuckle(l,sh,x,col,g=.012,buckle=M1): bands(l,sh,(x,),col,g,.016,.004,0.); p=l.hand(-.35,x,g+.007); n=unit(p-palmax(l)(p)); sh.buckle(p,unit(np.cross(X,n)),X,n,.020,.022,.0026,buckle,l.wCu)
def flare_cuff(l,sh,col,trim,x0=-.080,flare=.024,nv=4,lift=.004,rim=.010):
    """a gauntlet's wide cuff"""
    c=l.h-X*l.k*.02; sh.sign=palmax(l); sh.plate(lambda u,v:(lambda q:l.h+X*l.k*lerp(x0-.014*max(0,math.cos(u*2*pi)),.008,v)+(q-c)+unit(q-c)*(.009+flare*(1-v)**1.5))(l.hand(u*2*pi,-.02,0)),l.wCu,24,nv,col,trim,rim=rim,lift=lift,closed=True,only='bottom')
def glove(col,part='cloth_00_gauntlets',off=.012): return lambda F:F.B.lend(F.suit,part,col,None,lambda p:abs(p[0])>abs(F.J['LeftHand'][0])-off)
def heavy_gloves(F,l,sh): l.cuff(M2,M2,.013,-.060); back(l,sh,.004,.066,M2,M2,.007,66,.006,.012); wristbuckle(l,sh,-.012,L2,.014)
def heavy_fine_gloves(F,l,sh):
    flare_cuff(l,sh,M2,M1); [back(l,sh,x0,x1,M2,t,g,72,.006,p,.004) for x0,x1,t,g,p in((.040,.080,M1,.005,.010),(.020,.054,M2,.008,.006),(-.004,.032,M2,.011,.004))]
    for t in(-.75,-.25,.25,.75): p=l.hand(t,.070,.012); sh.stud(p,p-palmax(l)(p),.0062,M1,l.wHa,.8,7)
def riveted_gloves(F,l,sh):
    l.cuff(M2,M3,.012,-.058)
    for t0 in(-46,0,46): sh.plate(lambda u,v:l.hand(math.radians(t0+lerp(-20,20,u)),lerp(.004,.070-.006*abs(t0)/46,v),.008),l.wHa,3,3,M2,M2,rim=.004,lift=.0015,thick=.004,solid=True); [sh.stud(l.hand(math.radians(t0),x,.012),l.hand(math.radians(t0),x,.03)-l.hand(math.radians(t0),x,0),.0045,M1,l.wHa,.7,6) for x in(.014,.036,.058)]
    for a in circle(9): c=l.h-X*l.k*.02; q=l.hand(a,-.02,0); p=l.h-X*l.k*.040+(q-c)+unit(q-c)*.017; sh.stud(p,q-c,.0045,M1,l.wCu,.7,6)
def gravewarden_gloves(F,l,sh):
    """dark grips with old iron ridges over the knuckles, laced to the wrist"""
    flare_cuff(l,sh,L2,M3,-.066,.012); back(l,sh,-.002,.046,M3,M1,.008,64,.006,.008); sh.sign=palmax(l)
    for t in(-.85,-.30,.25,.80): horn(sh,[l.hand(t,x,g) for x,g in((.034,.008),(.050,.013),(.066,.015),(.080,.010),(.088,.004))],[.004,.0075,.0080,.0062,.001],M2,l.wHa,7)
    for i in range(3): p=[l.hand(a,-.014-.014*i,.016) for a in np.linspace(-.5,.5,5)]; sh.tube(p,.0024,M1,l.wCu,4,False)
def plated_gloves(F,l,sh):
    l.cuff(M2,M1,.016,-.066); [back(l,sh,x0,x1,M2,M2,g,74,.005,0.,.003) for x0,x1,g in((.052,.080,.005),(.034,.060,.007),(.016,.042,.009),(-.004,.024,.011))]; bands(l,sh,(-.036,),L2,.020,.016,.004,0.)
def medium_gloves(F,l,sh): l.cuff(L1,L2,.008,-.056); back(l,sh,.002,.062,L1,L2,.006,62,.006,.014); wristbuckle(l,sh,-.014,L2,.013)
def medium_fine_gloves(F,l,sh):
    flare_cuff(l,sh,L1,M1,-.074,.017); sh.sign=palmax(l); back(l,sh,-.002,.072,L2,L2,.004,66,.005,.006); at=lambda a,z,o:l.hand(a,.080-z,.007+o)   # z runs from the knuckles back
    for i,x in enumerate((.056,.040,.024,.008)):
        for t in np.linspace(-.95,.95,6)+(.16 if i%2 else -.02):
            p=l.hand(t,x-.010,.009); d=unit(l.hand(t,x+.02,.013)-p); m=unit(p-palmax(l)(p)); s=np.cross(d,m); w,L=.0088,.026; Q=[(-w,0),(0,0),(w,0),(-w,.55*L),(0,.6*L),(w,.55*L),(0,L)]; sh.add([p+s*a+d*b+m*(.004-.002*(a/w)**2+.05*b) for a,b in Q],[(0,1,4,3),(1,2,5,4),(3,4,6),(4,5,6)],(M2,M2,M3)[(i+int(t*5))%3],l.wHa)
    wristbuckle(l,sh,-.014,L2,.016)
def boarhide_gloves(F,l,sh):
    """thick hide with the bristles left on the cuff"""
    l.cuff(L1,L2,.012,-.060); rs=np.random.RandomState(3); c=l.h-X*l.k*.02; sh.sign=palmax(l)
    for r in range(2):
        for a in circle(17)+.18*r: q=l.hand(a,-.02,0); n=unit(q-c); lock(sh,l.h+X*l.k*(-.026-.018*r)+(q-c)+n*(.013+.003*r),-X*l.k+n*.40,.036*rs.uniform(.8,1.2),.0085,(L3,L2,L3)[rs.randint(3)],l.wCu)
    back(l,sh,.004,.060,L3,L2,.006,56,.005,.016); [sh.tube([l.hand(t-.10,.012+.014*i,.0115),l.hand(t+.10,.019+.014*i,.0115)],.0018,L2,l.wHa,4,False) for i in range(3) for t in(0,)]
def lampblack_gloves(F,l,sh):
    """thin black gloves strapped at the wrist"""
    l.cuff(L2,L2,.003,-.064); bands(l,sh,(-.040,-.012),L3,.011,.012,.0035,0.); [sh.stud(l.hand(-.5,x,.016),l.hand(-.5,x,.03)-l.hand(-.5,x,0),.0050,M1,l.wCu,.6,7) for x in(-.040,-.012)]
    for t in(-.62,-.2,.22,.62): ribbon(sh,[l.hand(t,x,.0045) for x in(.004,.024,.044,.064)],palmax(l),.005,.0022,L3,l.wHa)
def scribes_gloves(F,l,sh):
    """fine cloth gloves with a buttoned cuff"""
    l.cuff(C2,C1,.007,-.060); [sh.stud(l.hand(-1.2,x,.014),l.hand(-1.2,x,.03)-l.hand(-1.2,x,0),.0048,M1,l.wCu,.6,7) for x in(-.040,-.026,-.012)]; back(l,sh,.010,.058,C1,C1,.0035,24,.004,.018)
def light_gloves(F,l,sh): sh.sign=palmax(l); bands(l,sh,(-.052,-.036,-.020,-.004,.012,.028,.044,.060),C2,.0045,.021,.0035,.007); bands(l,sh,(-.046,),C1,.009,.010,.003,0.)
def light_fine_gloves(F,l,sh):
    """bound hands under a pointed cloth guard with a stone"""
    sh.sign=palmax(l); bands(l,sh,(-.020,-.004,.012,.028,.044,.060),C2,.0045,.021,.0035,.007); l.cuff(C3,C1,.013,-.070); sh.sign=palmax(l); back(l,sh,-.012,.074,C3,C1,.011,40,.005,.050); p=l.hand(0,.014,.016); n=unit(p-palmax(l)(p)); slab(sh,p,n,X,.0095,.0125,.006,M1,l.wHa,2.,10); slab(sh,p+n*.005,n,X,.0055,.008,.005,M2,l.wHa,2.,8)
# ================================================================ legs
def wLeg(l):
    """follows the cloth of this leg, and never the other one"""
    F=l.F; f=F.__dict__.setdefault('wleg',F.B.near('cloth_00_legs')); far='PT_Right' if l.k>0 else 'PT_Left'
    def w(p): r={b:x for b,x in f(p).items() if not b.startswith(far)} or l.wUp; q=sum(r.values()); return{b:x/q for b,x in r.items()}
    return w
def rg(t,w=.4): return max(0,1-abs(wrap(t))/w)
def thigh(F,l,col,trim,z0=.050,z1=.770,g=.012,a0=-1.35,a1=1.75,keel=.006,point=0.,rim=.010,mail=None):
    """a guard on the front and outside of the thigh; leather bends with the leg"""
    F.suit.sign=l.legax; F.suit.plate(lambda u,v:(lambda t:l.leg(t,lerp(F.kz+z0-point*rg(t,.8),z1+.02*math.sin(t),v),g+keel*rg(t)+.010*v*v))(lerp(a0,a1,u)),wLeg(l) if col[0]=='l' else l.wUp,14,5,col,trim,rim=rim,lift=.003,thick=.005,solid=True,mail=mail)
def legat(l): return lambda a,z,o:l.leg(a,z,o)   # 0 in front, growing outwards on either leg
def knee(F,l,col,trim,h=.064,w=1.12,g=.014,dome=.016,keel=0.,rim=.010,taper=.014):
    F.suit.sign=l.legax; F.suit.plate(lambda u,v:(lambda x,y:l.leg(x*w,F.kz+.005+y*(h-taper*abs(x)**1.5),g+dome*(1-y*y)*(1-.45*x*x)+keel*rg(x*w)))(2*u-1,2*v-1),l.wKn,12,6,col,trim,rim=rim,lift=.0035,thick=.005,solid=True)
def kneelames(F,l,col,g=.012,keel=.004,trim=None):
    kz=F.kz+.005; F.suit.sign=l.legax
    for z0,z1,w in((kz+.045,kz+.100,{f'PT_{l.Sd}UpLeg':.8,f'PT_{l.Sd}Leg':.2}),(kz-.100,kz-.045,{f'PT_{l.Sd}UpLeg':.2,f'PT_{l.Sd}Leg':.8})): F.suit.plate(lambda u,v:(lambda t:l.leg(t,lerp(z0,z1,v),g+keel*rg(t)))(lerp(-1.20,1.20,u)),w,10,1,col,trim or col,rim=.008,lift=.003,thick=.005,solid=True)
def kneestrap(F,l,dz=0.,col=L2,g=.004): strapped(F.suit,lambda a,z,o:l.leg(a,z,g+o),l.legax,1.05,2*pi-1.05,F.kz+dz,.017,col,l.wKn,M1,.18)
def thighstrap(F,l,dz,col=L2,g=.006,a0=1.3): strapped(F.suit,lambda a,z,o:legat(l)(a,z,g+o),l.legax,a0+.4,2*pi-1.3,F.kz+dz,.020,col,l.wUp,M1,.18)
def heavy_legs(F,l,sh): thigh(F,l,M2,M2,.090,.745,.011); thighstrap(F,l,.165); knee(F,l,M2,M2); kneestrap(F,l)
def heavy_fine_legs(F,l,sh):
    thigh(F,l,M2,M1,.075,.770,.012,-1.40,1.85,.010); thighstrap(F,l,.150); kneelames(F,l,M2,.015,.007); knee(F,l,M2,M1,.074,1.20,.020,.020,.010,.011,.026); sh.sign=lambda p:p-X*l.k
    q=l.leg(pi/2,F.kz+.005,.020); sh.plate(lambda u,v:(lambda t,r:q+np.array([l.k*.012*(1-v),math.cos(t)*r*.9,math.sin(t)*r]))(math.radians(lerp(-80,80,u)),lerp(.010,.040*(1+.10*math.cos(math.radians(lerp(-80,80,u))*4)),v)),l.wKn,8,2,M2,M1,rim=.008,solid=True); kneestrap(F,l)
def footman_legs(F,l,sh):
    """mail hose under small round knees"""
    kz=F.kz; sh.grid([[l.leg(t,z,.007) for t in circle(24)] for z in np.linspace(.800,kz-.110,14)],M3,wLeg(l),True,(52,RINGS))
    ribbon(sh,[l.leg(t,kz-.108,.007) for t in circle(20)],l.legax,.020,.005,L2,l.wLo,True); knee(F,l,M2,M2,.056,.98,.018,.018); kneestrap(F,l,0.,L2,.010)
def cryptstone_legs(F,l,sh):
    """blocks of grey iron set side by side like masonry"""
    sh.sign=l.legax; at=legat(l); kz=F.kz; thigh(F,l,L2,L2,.075,.765,.006,-1.30,1.75,0.)
    for i,z in enumerate(np.linspace(kz+.088,.700,4)):
        h=(.700-kz-.088)/3; n=4; w=2.92/n
        for j in range(n):
            a=-1.18+w*j+(w*.35 if i%2 else 0)*(1 if j<n-1 else .3); b=min(a+w*.90,1.68)
            if b-a>.2: sh.plate(lambda u,v:at(lerp(a,b,u),lerp(z,z+h*.88,v),.013),l.wUp,3,2,(M2,M3,M2)[(i*2+j)%3],None,rim=.005,lift=-.002,thick=.007,solid=True)
    knee(F,l,M2,M3,.066,1.10,.016,.013,0.,.013,.006); kneestrap(F,l); thighstrap(F,l,.150,L2,.004)
def medium_legs(F,l,sh):
    thigh(F,l,L1,L2,.095,.755,.008,-1.15,1.80,0.,.020); [thighstrap(F,l,z,L2,.004) for z in(.135,.205)]; knee(F,l,L1,L2,.058,1.0,.010,.010); kneestrap(F,l); at=legat(l)
    for a in(-.70,0.,.70,1.35): p=at(a,F.kz+.250,.013); sh.stud(p,p-l.legax(p),.0055,M1,wLeg(l),.6,6)
def medium_fine_legs(F,l,sh):
    thigh(F,l,L2,M1,.080,.775,.007,-1.35,1.95,0.,.010); tiles(sh,lambda a,z,o:legat(l)(a,z,.008+o),l.legax,np.arange(F.kz+.130,.765,.030),np.linspace(-1.18,1.62,11),.0155,.042,(M2,M2,M3),wLeg(l)); thighstrap(F,l,.120,L1); kneelames(F,l,L1,.010,0.,M1); knee(F,l,L1,M1,.066,1.12,.014,.014,.006); kneestrap(F,l)
def ranger_legs(F,l,sh):
    """leather leggings laced up the outside, with patches on the knees"""
    at=legat(l); kz=F.kz; sh.sign=l.legax
    sh.plate(lambda u,v:at(lerp(1.80,2*pi+1.34,u),lerp(kz+.050,.790,v),.0075+.0015*math.sin(v*24+u*9)),wLeg(l),20,7,L1,L2,rim=.008,lift=.002,thick=.004,solid=True); Zs=np.linspace(kz+.075,.760,8)
    for i in range(7):
        for a,b in((1.36,1.78),(1.78,1.36)): sh.tube([at(a,Zs[i],.013),at((a+b)/2,(Zs[i]+Zs[i+1])/2,.016),at(b,Zs[i+1],.013)],.0026,L3,wLeg(l),4,False)
    knee(F,l,L3,L2,.052,.86,.008,.006,0.,.007); [sh.tube([l.leg(x,F.kz+.005+y-.006,.021),l.leg(x+.01,F.kz+.005+y+.006,.021)],.0015,L2,l.wKn,4,False) for x in(-.6,-.3,0,.3,.6) for y in(.036,-.036)]
    ribbon(sh,[l.leg(t,kz-.075,.007) for t in circle(20)],l.legax,.018,.004,L2,l.wLo,True)
def pilgrim_legs(F,l,sh):
    """loose cloth hose, bound from the knee down, with a mended knee"""
    kz=F.kz; sh.sign=l.legax
    for ph in(0,pi): ribbon(sh,[l.leg(t+ph,lerp(kz-.050,.185,t/(5*pi)),.005) for t in np.linspace(0,5*pi,36)],l.legax,.030,.0035,C2,l.wLo)
    knee(F,l,C1,C1,.048,.80,.005,.006,0.,.006); [sh.tube([l.leg(x,kz+.005+y-.007,.0135),l.leg(x+.015,kz+.005+y+.007,.0135)],.0017,L3,l.wKn,4,False) for x in(-.55,-.2,.15,.5) for y in(.034,-.034)]
def light_legs(F,l,sh):
    at=legat(l); ribbon(sh,[at(pi/2,z,.004) for z in np.linspace(.86,F.kz+.040,12)],l.legax,.026,.003,C2,wLeg(l)); ribbon(sh,[l.leg(t,F.kz-.070,.006) for t in circle(20)],l.legax,.030,.004,C2,l.wLo,True); ribbon(sh,[l.leg(t,F.kz-.070,.010) for t in circle(20)],l.legax,.008,.003,C1,l.wLo,True)
def light_fine_legs(F,l,sh):
    at=legat(l); [ribbon(sh,[at(pi/2+o,z,.004) for z in np.linspace(.86,F.kz+.040,12)],l.legax,w,t,c,wLeg(l)) for o,w,t,c in((0.,.040,.003,C2),(-.26,.006,.005,C1),(.26,.006,.005,C1))]
    for z in np.linspace(F.kz+.085,.72,5): sh.tube([at(pi/2+x,z+y,.0085) for x,y in((0,.018),(.13,0),(0,-.018),(-.13,0))],.0020,M1,wLeg(l),4)
    sh.sign=l.legax; sh.plate(lambda u,v:l.leg(u*2*pi,lerp(F.kz-.120-.020*rg(u*2*pi,.7),F.kz-.052,v),.009+.005*(1-v)),l.wLo,24,2,C2,C1,rim=.008,lift=.002,thick=.004,closed=True); p=l.leg(0,F.kz-.085,.020); slab(sh,p,p-l.legax(p),Z,.011,.011,.007,M1,l.wLo,2.,10)
# ================================================================ boots
def bootstrap(F,l,z,col=L2,g=.016,w=.020,buckle=M1): strapped(F.suit,lambda a,z_,o:l.shin(a,z_,g-.004+o),l.shinax,.4,2*pi+.4,z,w,col,l.wLo,buckle,.08)
def backstrap(F,l,z,col=L2,g=.013,w=.018,a0=1.45): strapped(F.suit,lambda a,z_,o:l.shin(a,z_,g-.004+o),l.shinax,a0,2*pi-a0,z,w,col,l.wLo,M1,.16)
def shinplate(F,l,col,trim,z0=.130,dz=-.080,g=.016,span=1.55,keel=.007,rim=.011,point=.030):
    F.suit.sign=l.shinax; F.suit.plate(lambda u,v:(lambda t:l.shin(t,lerp(z0+point*rg(t,.9),F.kz+dz+.012*math.cos(t),v),g+keel*rg(t)+.006*(1-v)**4))(lerp(-span,span,u)),l.wLo,14,6,col,trim,rim=rim,lift=.0035,thick=.005,solid=True)
def footlames(F,l,col,trim,n=3,g=.009,toe=None,keel=.004):
    F.suit.sign=l.footax
    for i in range(n)[::-1]: F.suit.plate(lambda u,v:l.foot(math.radians(lerp(-82,82,u)),min(lerp(.94*i/n-.02,.94*(i+1)/n+.03,v),1.),g+.003*v+keel*max(0,1-abs(2*u-1)/.3)),l.wBo,10,1,col,(toe or trim) if i==n-1 else trim,rim=.007,lift=.0025,thick=.004,only='top')
def toecap(F,l,col,trim,q0=.58,g=.008): F.suit.sign=l.footax; F.suit.plate(lambda u,v:l.foot(math.radians(lerp(-84,84,u)),lerp(q0+.12*abs(2*u-1),.985,v),g),l.wBo,10,4,col,trim,rim=.008,lift=.0025,thick=.004,solid=True)
def instep(F,l,q,col,g=.008,w=.020): F.suit.sign=l.footax; ribbon(F.suit,[l.foot(math.radians(t),q+.05*math.cos(math.radians(t)),g) for t in np.linspace(-84,84,13)],l.footax,w,.004,col,l.wBo)
def heavy_boots(F,l,sh): l.boot(L1,L1,L2,F.kz-.090,.009,0.); shinplate(F,l,M2,M2); [backstrap(F,l,z) for z in(.205,.325)]; footlames(F,l,M2,M2,2)
def heavy_fine_boots(F,l,sh): l.boot(L2,L2,L2,F.kz-.080,.009,0.); shinplate(F,l,M2,M1,.128,-.066,.017,1.75,.012,.012,.040); [backstrap(F,l,z,a0=1.62) for z in(.200,.315)]; footlames(F,l,M2,M2,4,.011,M1,.007)
def ironshod_boots(F,l,sh):
    """marching boots with an iron toe, an iron heel and studs"""
    l.boot(L1,L2,L2,.335,.010,.050); toecap(F,l,M2,M2,.60,.009); instep(F,l,.30,L2); bootstrap(F,l,.175,L2,.017); sh.sign=l.shinax; sh.plate(lambda u,v:l.shin(pi+lerp(-1.05,1.05,u),lerp(.105,.150,v),.015),l.wLo,8,2,M2,M2,rim=.006,lift=.002,thick=.004,solid=True)
    for z in(.215,.250): [sh.stud(p,p-l.shinax(p),.0055,M1,l.wLo,.6,6) for p in(l.shin(t,z,.014) for t in circle(9)+(.35 if z>.23 else 0))]
def riveted_boots(F,l,sh):
    """lapped iron bands up the shin, riveted down the middle"""
    l.boot(L2,L2,L2,F.kz-.095,.009,0.); z1=F.kz-.085; n=5; sh.sign=l.shinax
    for i in range(n): h=(z1-.135)/n; sh.plate(lambda u,v:(lambda t:l.shin(t,lerp(.135+h*i-.006,.135+h*(i+1)+.006,v),.015+.006*(1-v)))(lerp(-1.7,1.7,u)),l.wLo,14,1,M2,M2,rim=.006,lift=.002,thick=.005,solid=True); [sh.stud(p,p-l.shinax(p),.0052,M1,l.wLo,.7,6) for p in(l.shin(t,.135+h*(i+.55),.022) for t in(-1.35,0,1.35))]
    footlames(F,l,M2,M3,3)
def medium_boots(F,l,sh): l.boot(L1,L1,L2,F.kz-.100,.010,.062); [bootstrap(F,l,z,L2,.017) for z in(.180,.250)]; toecap(F,l,L2,L2,.62,.006); instep(F,l,.28,L2)
def medium_fine_boots(F,l,sh):
    l.boot(L2,L1,M1,F.kz-.085,.010,.058); sh.sign=l.shinax; sh.plate(lambda u,v:l.shin(lerp(-1.25,1.25,u),lerp(.130+.02*rg(lerp(-1.25,1.25,u),.9),F.kz-.135,v),.014),l.wLo,10,4,L1,M1,rim=.008,lift=.002,thick=.004,solid=True)
    tiles(sh,lambda a,z,o:l.shin(a,z,.0155+o),l.shinax,np.arange(.190,F.kz-.150,.027),np.linspace(-1.02,.84,7),.0150,.036,(M2,M2,M3),l.wLo); toecap(F,l,L1,M1,.55,.007); instep(F,l,.26,L1); bootstrap(F,l,.165,L1,.019,.018)
def pathfinder_boots(F,l,sh):
    """soft hide boots with fur at the top, bound crosswise"""
    z1=F.kz-.095; l.boot(L1,L1,L2,z1,.010,0.); sh.sign=l.shinax; rs=np.random.RandomState(6)
    for r in range(3):
        for a in circle(18)+.17*r: p=l.shin(a,z1+.004-.022*r,.015); n=unit(p-l.shinax(p)); lock(sh,p-n*.004,-Z+n*.34,.046*rs.uniform(.8,1.2),.0105,(L3,L3,C1)[rs.randint(3)],l.wLo)
    for ph in(0,pi): ribbon(sh,[l.shin(t+ph,lerp(.150,z1-.080,t/(3*pi)),.0135) for t in np.linspace(0,3*pi,28)],l.shinax,.013,.004,L2,l.wLo)
    toecap(F,l,L2,L2,.60,.005); instep(F,l,.24,L2)
def light_boots(F,l,sh): l.boot(C2,C2,C1,.205,.004,.030); toecap(F,l,C2,C1,.52,.005); instep(F,l,.20,C1,.007,.010)
def light_fine_boots(F,l,sh):
    """tall cloth slippers with a pointed tongue and a stone"""
    l.boot(C2,C2,C1,.300,.005,0.); sh.sign=l.shinax; sh.plate(lambda u,v:(lambda t:l.shin(t,lerp(.225-.030*rg(t,.8),.306+.050*rg(t,.8),v),.010+.006*v))(u*2*pi),l.wLo,26,2,C3,C1,rim=.008,lift=.002,thick=.004,closed=True)
    toecap(F,l,C3,C1,.42,.006); p=l.foot(0,.30,.012); slab(sh,p,p-l.footax(p),Y,.011,.013,.008,M1,l.wBo,2.,10); ribbon(sh,[l.shin(t,.170,.0085) for t in circle(20)],l.shinax,.014,.004,C1,l.wLo,True)
def felt_boots(F,l,sh):
    """thick grey felt, stitched, and tied with a cord"""
    l.boot(L3,L3,L2,.200,.007,.036); [sh.tube([l.foot(math.radians(t),q+.04,.0085) for t in(-7,0,7)],.0019,L2,l.wBo,4,False) for q in np.linspace(.18,.78,6)]
    for z in(.150,.158): sh.tube([l.shin(t,z+.004*math.sin(t*3),.0125) for t in circle(22)],.0036,L2,l.wLo,5)
    p=l.shin(.25,.154,.018); [sh.tube(curve([p,p+X*k*.016-Z*.010+(-Y)*.006,p+X*k*.012-Z*.040-Y*.004],7),.0030,L2,l.wLo,4,False) for k in(1,-1)]
# ================================================================ what each piece borrows from the body, and its file
def under_knee(F):
    """the front of the knee goes, where a plate hides it, or it comes through when the leg bends"""
    LG=F.B.base['cloth_00_legs']['co']; return lambda p:not(abs(p[2]-F.kz)<.036 and p[1]<(lambda m:(m.min()+m.max())/2)(LG[(abs(LG[:,2]-p[2])<.03)&(LG[:,0]*p[0]>0)][:,1])-.036)
def drawn_in(F,by):
    """the hose lies a little deeper under what covers the thigh"""
    L={l.k:l for l in F.limbs()}
    def f(p):
        l=L[1 if p[0]>0 else -1]; k=step((p[2]-F.kz-.03)/.05)*step((.88-p[2])/.06)*by; c=l.legax(p); d=p-c; r=np.linalg.norm(d); q=step((p[2]-F.kz+.16)/.05)*step((.88-p[2])/.06)
        over=max(0,r-np.linalg.norm(l.leg(math.atan2(d[0],-d[1]),p[2],0)-c)) if q>0 and r>1e-6 else 0; return c+d*(1-(k+q*over)/max(r,.03))   # nothing of it stands out past the measured outline that the pieces are laid on
    return f
def legs_(plated): return lambda F:F.B.lend(F.suit,'cloth_00_legs',C3,drawn_in(F,.012 if plated else 0.),under_knee(F) if plated else None)
def boots_(col): return lambda F:F.B.lend(F.suit,'cloth_00_boots',col,None,lambda p:p[2]<.165)
LENDS=dict(heavy_gloves=glove(L1),heavy_fine_gloves=glove(L2),riveted_gloves=glove(L1),gravewarden_gloves=glove(L2),plated_gloves=glove(L2),medium_gloves=glove(L1),medium_fine_gloves=glove(L2),boarhide_gloves=glove(L1),lampblack_gloves=glove(L2),scribes_gloves=glove(C2),light_gloves=glove(None,BARE),light_fine_gloves=glove(None,BARE),
    heavy_boots=boots_(L1),heavy_fine_boots=boots_(L2),ironshod_boots=boots_(L1),riveted_boots=boots_(L2),medium_boots=boots_(L1),medium_fine_boots=boots_(L2),pathfinder_boots=boots_(L1),light_boots=boots_(C2),light_fine_boots=boots_(C2),felt_boots=boots_(L3),
    **{k+'_legs':legs_(k not in('pilgrim','light','light_fine','ranger')) for k in('heavy','heavy_fine','footman','cryptstone','medium','medium_fine','ranger','pilgrim','light','light_fine')})
ALL_={k:v for k,v in list(globals().items()) if callable(v) and k.rsplit('_',1)[-1] in('helmet','gloves','legs','boots') and '_' in k and k not in('leather_boots',) and k[0]!='_' and not k.startswith('under')}
if __name__=='__main__':
    os.makedirs(OUT,exist_ok=True); pick=sys.argv[4:]
    for x in[x for x in pick if x in('Male','Female')] or['Male','Female']:
        F=Figure(x)
        for n in[x for x in pick if x in ALL_] or ALL_:
            slot=n.rsplit('_',1)[1]; F.suit,F.hat=Shape(),Shape(); F.suit.rows=F.hat.rows=2
            if slot=='helmet': ALL_[n](F,head(F)); s=F.hat
            else: [ALL_[n](F,l,F.suit) for l in F.limbs()]; LENDS[n](F); s=F.suit
            F.B.write({slot:s},UV,f'{OUT}/{n[:-len(slot)-1]}_{x.lower()}_{{}}.glb',alone=('helmet',))
