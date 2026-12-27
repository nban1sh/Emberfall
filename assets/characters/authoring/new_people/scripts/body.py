import bodybase
from head import *
B={'male':dict(
  W=[(80,8.),(88,11.5),(94,12.4),(100,12.4),(106,12.3),(112,12.3),(118,14.2),(124,16.8),(130,17.8),(135,16.6),(139,13.2),(143,9.5),(147,6.6)],
  F=[(80,-4.6),(88,-7.2),(94,-8.4),(100,-8.6),(106,-8.3),(112,-8.4),(118,-8.9),(124,-9.7),(130,-9.7),(135,-7.8),(139,-4.8),(143,-2.4),(147,-.6)],
  B=[(88,11.5),(94,12.8),(100,11.),(106,10.4),(112,11.4),(118,13.8),(124,16.2),(130,17.4),(135,17.2),(139,16.),(143,14.6),(147,13.)],
  yc=[(88,2),(110,1.6),(124,3.4),(135,5.2),(147,6.)], n=[(88,2.3),(110,2.4),(126,2.6),(147,2.)],
  arm=[(18.6,6.1,137.6),(45.7,7.2,136.),(71.9,5.7,136.)], ar=(6.0,4.7,2.9), leg=[(8.2,1.6,88),(9.6,.6,51.),(9.2,2.6,14.)], lr=(7.2,5.0,3.2), pec=1., cut=100., wrist=72., ankle=15.9, fin=(1.46,1.15)),
'female':dict(
  W=[(80,9.),(86,14.6),(92,15.8),(98,14.6),(104,11.8),(109,9.8),(114,9.),(120,10.),(126,11.6),(131,13.),(135,13.),(139,10.8),(143,7.),(147,4.8)],
  F=[(80,-3.),(86,-5.8),(92,-7.3),(98,-8.),(104,-8.2),(109,-8.1),(114,-8.1),(120,-8.6),(126,-8.8),(131,-7.8),(135,-6.),(139,-3.6),(143,-1.4),(147,-.4)],
  B=[(86,11.5),(92,13.6),(98,12.2),(104,9.4),(109,7.6),(114,7.4),(120,8.9),(126,11.2),(131,12.9),(135,13.),(139,12.),(143,10.3),(147,9.)],
  yc=[(86,2.),(110,0.),(126,1.4),(135,3.),(147,4.2)], n=[(86,2.2),(110,2.2),(126,2.35),(147,2.)],
  arm=[(16.7,5.2,137.4),(41.6,5.6,135.1),(67.5,3.9,134.7)], ar=(3.85,3.1,2.15), leg=[(9.4,1.2,87),(9.6,-.4,49.2),(9.1,1.4,12.)], lr=(7.4,4.1,2.6), pec=0., cut=100., wrist=67.9, ankle=14.4, fin=(1.08,.85))}
def linen(p,sex):
    """how far (cm) inside the underclothes a place is: a man's shorts, a woman's band and briefs"""
    X,y,z=np.abs(p[...,0]),p[...,1],p[...,2]
    if sex=='male': return np.where(X<26,np.minimum(99.2-z,z-73.+.12*X),-9.)
    briefs=np.minimum(np.minimum(93.2+.42*X,99.0)*(1-ss(3.,8.,y))+98.2*ss(3.,8.,y)-z,(z-np.interp(X,[0,1.5,3,5,8,11,15,18],[80.2,81.2,82.6,84.8,88.2,91.,94.,95.6])*ss(-2.,5.,y)-np.interp(X,[0,1.5,3,5,8,11,15,18],[80.2,81.6,84.4,88.2,91.8,93.6,95.,95.8])*(1-ss(-2.,5.,y)))*.7); back=ss(3.,8.,y)
    band=np.minimum(np.interp(X,[0,2,5,7.5,10,13,17],[126.8,128.6,132.6,134.6,132.6,130.3,126.6])-z,z-np.interp(X,[0,4,8,12,15],[122.4,121.6,121.8,122.6,123.4]))-30*back; strap=np.minimum(1.3-np.abs(X-(7.4+.16*np.clip(z-134,0,6))),z-128.)
    panel=np.minimum(np.minimum(np.interp(z,[121,125,129,133,138,142,147],[21,18,13.2,10.6,9.4,9.2,9.6])-X,np.interp(X,[0,3,5.8,7.4],[141.2,141.8,143.4,150])-z),z-123.)-30*(1-back)
    side_=np.minimum(np.minimum(np.interp(X,[10,13,17],[132.6,130.3,126.6])-z,z-123.2),X-9.); top=band
    for q in(np.where(y<8.5,strap,-9.),panel,side_): top=smax(top,q,1.6)      # strap, back and band run into each other in a curve, not a corner
    top=np.minimum(top,142.46+.209*y+.332*X-.7-z)      # the cloth ends just short of the line where the head joins on
    return np.where((X<17.5)|((z<128.6)&(X<21)),np.maximum(briefs,top),-9.)
def limb(p,P,rs,flat=None):
    a=cone(p,P[0],P[1],rs[0],rs[1],flat); b=cone(p,P[1],P[2],rs[1],rs[2],flat); return smin(a,b,1.5)
def body(K,sex,J):
    """torso, arms and legs down to the wrists and ankles: the posed real body, tidied where it meets neck, hands and feet"""
    M=sex=='male'; q=B[sex]; sk=bodybase.skin(sex); A,r,L=q['arm'],q['ar'],q['leg']; w_,a_=q['wrist'],q['ankle']
    def f(p):
        p=p.copy(); p[...,0]=np.sqrt(p[...,0]**2+.12); x,y,z=p[...,0],p[...,1],p[...,2]; d=sk(p)
        # the top of the shoulder, where the lifted arm leaves a hollow
        if M: d=smin(d,cone(p,(4.2,8.2,146.0),(19.5,6.2,140.2),3.0,3.6),6.); d=smax(d,-tube(p,[(0,-13.2,134.),(0,-13.8,128),(0,-11.4,121)],(.9,1.1,.5)),1.4)
        else: d=smin(d,cone(p,(3.4,7.0,146.0),(17.,5.4,139.6),2.2,2.8),6.)
        if M:   # the lines of the belly muscles, pressed in a little
            e=lambda v,w:np.exp(-(v/w)**2); cen=e(x,.9)*ss(100,106,z)*ss(127,121,z); rows=sum(e(z-zz-.10*x,.95) for zz in(120.8,114.4,108.))*ss(8.2,5.6,x)*ss(.2,1.2,x); side=e(x-np.interp(z,[100,110,122],[6.6,8.0,8.8]),1.6)*ss(100,106,z)*ss(125,120,z); d=d+(0.62*np.maximum(np.maximum(cen,rows*.9),side*.75)-.22*ss(8,6,x)*ss(104,108,z)*ss(124,121,z))*ss(2,-3,y)
        d=smin(d,ell(p,(0,11.3,89.),(7.,4.6,8.5)) if M else ell(p,(0,9.6,88.),(7.,4.4,7.5)),3.)      # linen lies over the cleft
        fl=-9.0 if M else -9.4; k=ss(8,4,x)*ss(98,93,z)*ss(74,80,z)*ss(0,-4,y); d=d*(1-k)+smax(d,fl-y,2.5)*k     # flat under the linen
        d=smax(d,z-143.5,4.); d=smax(d,-(np.maximum(x-.45,z-81.)),1.2)      # the legs stay apart
        d=smin(d,K.neck(p),3.4); l=linen(p,sex); return d-.30*ss(-.5,.5,l)
    return f
def hand(sex,J): return bodybase.skin(sex,'hand')
def foot(sex,J):
    sk=bodybase.skin(sex,True)
    return lambda p: smax(sk(p),.12-p[...,2],.5)
M_=lambda s:s=='male'
