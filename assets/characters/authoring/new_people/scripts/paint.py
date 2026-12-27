from head import *
def near(x,z,pts,n=10):
    """distance to a drawn curve and how far along it (0 to 1)"""
    P=bend(pts,n) if len(pts)>2 else np.array(pts,float); D=np.full(x.shape,1e9); T=np.zeros(x.shape); m=len(P)-1
    for i in range(m):
        a,b=P[i],P[i+1]; d=b-a; t=np.clip(((x-a[0])*d[0]+(z-a[1])*d[1])/(d@d),0,1); r=np.hypot(x-a[0]-t*d[0],z-a[1]-t*d[1]); k=r<D; D[k]=r[k]; T[k]=(i+t[k])/m
    return D,T
G=lambda d:np.exp(-d*d)
def soft_(d,w): return ss(w,-w,d)
def tufts(x,seed=0): return .6*np.sin(x*3.1+seed)+.4*np.sin(x*7.3+seed*2.1)
def hairline(K,sex,X,Y,Z):
    top=178.6 if sex=='male' else 178.1; az=np.degrees(np.arctan2(X,-(Y-2.))); M=sex=='male'
    return top-np.interp(az,[0,16,34,48,60,72,84,92,104,120,146,180],[6.2,5.9,5.0,6.2,8.4,11.,13.4,14.2,17.,18.6,19.6,19.8])+.10*tufts(az*.35)
def paint(K,sex,P,N,occ,face=0):
    """light, blush and the masks at each point: mask (hair, iris, white, lips), paint (light, blush, stubble, glint)"""
    import faces; o=faces.LOOK[sex][face].get; own=faces.BROW[sex][face]
    M=sex=='male'; x=P[...,0]; X=np.abs(x); Y,Z=P[...,1],P[...,2]; fr=ss(3.,-1.,Y); ex,ez=K['eye']; mz,mw=K['mouth']; g=lambda cx,cz,rx,rz:np.exp(-((X-cx)/rx)**2-((Z-cz)/rz)**2)*fr
    t,up,lo=almond(K,X,Z); eye=(t>0)&(t<1)&(Z<up)&(Z>lo)&(Y<-3); up_=N[...,2]
    # painted planes: light from above, darker undersides, dark in the folds
    li=.72+.29*np.clip(occ,0,1)**.8+.10*np.clip(up_,-1,1)-.10*ss(-.15,-.8,up_)
    li+=.10*g(0,K['nose']['mid'][2],.38,2.0)+(.03*g(4.7,162.2,2.2,1.6) if M else .03*g(4.4,161.6,2.,1.2))+.05*g(0,170.6,3.2,1.5)+.05*g(0,K['chin'][0][2]+.4,1.2,.6)
    j=.03 if M else .02; d,_=near(X,Z,[(7.6,162.2),(6.0,160.6),(4.6,158.4)]); li-=j*np.exp(-(d/1.1)**2)*fr
    li-=(.16 if M else .10)*g(ex-1.7,ez+.6,.9,1.2)+.10*g(ex,ez+1.35*(1 if M else 1.1),2.0,.40); li-=.12*g(0,mz-1.35,1.3,.30); li-=.22*ss(159.,153.,Z)*ss(-.1,-.7,up_)
    d,_=near(X,Z,[(K['nose']['wing'][0]+.6,161.9),(K['nose']['wing'][0]+1.25,160.4),(mw+.45,mz+.7)]); li-=(.06 if M else .015)*G(d/.35)*fr
    nz=K['nose']['tip'][2]; hole=np.exp(-((X-K['nose']['wing'][0]*.55)/.40)**2-((Z-(nz-.88))/.26)**2)*ss(-.1,-.5,up_)*fr; li-=.34*hole
    blush=(.20 if M else .46)*g(K['cheek'][0][0],K['cheek'][0][2]-.4,2.3,1.8 if M else 1.5)+.40*g(0,nz,1.3,.9)+.14*g(0,155.6,1.6,1.)+.30*ss(7.6,8.8,X)*np.exp(-((Y-K['ear'][1])/3)**4)*ss(158,160,Z)*(Z<168)+.16*g(ex,ez+1.6,2.4,.6)
    # lines of age, a deeper shade under the cheekbone, freckles
    age=o('age',0.); nx_=K['nose']['wing'][0]; blush*=o('blush',1.)
    if o('shade'): d,_=near(X,Z,[(7.4,161.9),(5.9,160.2),(4.5,157.8)]); li-=o('shade')*np.exp(-(d/1.2)**2)*fr
    if age:
        def line(pts,w,k): D_,T_=near(X,Z,pts); return k*G(D_/w)*ss(-.02,.18,T_)*ss(1.02,.7,T_)*fr*(Y<-1)
        li-=age*(line([(nx_+.45,162.),(nx_+1.35,160.3),(mw+.55,mz+.3)],.24,.23)+line([(mw+.25,mz-.35),(mw+.45,mz-1.2),(mw+.2,mz-2.1)],.18,.20)+line([(ex-1.7,ez-1.15),(ex-.3,ez-2.0),(ex+1.4,ez-1.75)],.17,.20))
        li-=age*(line([(ex+2.5,ez+.35),(ex+3.0,ez+.65),(ex+3.6,ez+1.1)],.10,.20)+line([(ex+2.5,ez-.05),(ex+3.1,ez-.1),(ex+3.7,ez-.05)],.10,.20)+line([(ex+2.4,ez-.45),(ex+2.95,ez-.85),(ex+3.4,ez-1.3)],.10,.18))
        for h,wd in((169.9,4.2),(170.9,3.7)): li-=age*.13*G((Z-h-.18*np.sin(X*1.1))/.13)*ss(wd,wd-1.6,X)*fr
        li-=age*.14*G((X-.55)/.12)*ss(167.,167.5,Z)*ss(169.1,168.5,Z)*fr
    if o('freckles'):
        rg=np.random.default_rng(5); n_=42; fx=rg.normal(0,3.0,n_*2); fz=162.3+rg.normal(0,.75,n_*2)-.03*fx**2; ok=(np.abs(fx)<6.4); sp=np.zeros(x.shape)
        for a_,b_,c_,k_ in zip(fx[ok],fz[ok],rg.uniform(.055,.11,ok.sum()),rg.uniform(.4,1,ok.sum())): sp=np.maximum(sp,k_*soft_((np.hypot(x-a_,Z-b_)-c_),.045))
        sp*=fr*(Y<-3); li-=.06*o('freckles')*sp; blush=blush+.5*o('freckles')*sp
    # lips
    q=np.clip(X/mw,0,1); bow=.16*np.exp(-((X-.62)/.45)**2)-.07*np.exp(-(X/.25)**2); sm=np.interp(X,*K['seam'])-mz; uz=mz+sm+K['lipup']*(1-q**1.8)+bow; lz=mz+sm-K['liplow']*(1-q**2.3); soft=lambda d,w:ss(w,-w,d); lip=soft(Z-uz,.07)*soft(lz-Z,.08)*soft(X-mw,.08)*fr*(Y<-4); lip*=(.62 if M else 1.)*o('lip',1.)
    part=G((Z-(mz+sm))/.085)*soft(X-mw-.15,.15)*fr*(Y<-4); li-=lip*(.10*(Z>mz)-.07*G((Z-mz+.42)/.18)*G(X/1.1)); li*=1-.82*part
    # brows: one clean shape with a notch or two, thick at the nose
    b=K['brow']['p']; pts=[(1.35,167.3),(3.3,167.85),(5.5,168.15),(7.1,167.0)] if M else [(1.6,168.35),(3.4,168.8),(5.5,168.75),(7.1,167.5)]; bw=1.
    if own: pts,bw=own
    d,T=near(X,Z,pts); w=bw*(.60 if M else .50)*(1.05-.85*T**1.7)*ss(-.03,.05,T+.02); brow=soft(d-w**1.,.08)*fr*(Y<0)
    hl=hairline(K,sex,X,Y,Z); ey_,eh=K['ear'][1:3]; hair=ss(-.10,.10,Z-hl)*(1-(X>7.7)*np.exp(-((Y-ey_-.4)/2.7)**6-((Z-eh)/3.7)**6))
    hair*=1-ss(8.25,8.55,X)*(np.abs(Z-eh)<3.8) if M else 1.     # nor on the back of the ears
    if M: hair=np.maximum(hair,soft(np.abs(Y-(ey_-2.7))-.9,.1)*ss(161.0,161.4,Z)*(Z<170)*(X>5.5))
    jaw=ss(160.6+np.clip((Y+4)*.38,-1,2.8),156.8+np.clip((Y+4)*.34,-1,2.6),Z)*ss(150.,152.5,Z)*ss(ey_-1.2,ey_-2.6,Y); must=np.exp(-((X-1.3)/1.9)**2-((Z-(mz+1.5))/.6)**2)*fr; stub=np.clip(np.maximum(jaw,must)*(1-lip),0,1)*.85 if M else 0*X
    # the eye
    ix,iz=ex-.10,ez+(.06 if M else .05); ir=(.80 if M else 1.0)*o('iris',1.)*faces.EYES[sex]*max(1,faces.FACES[sex][face].get('eyes',1.)); r=np.hypot(X-ix,Z-iz)
    if True:      # drawn round on the finished face, however the eye has been stretched
        near_eye=r<2.6; W_=faces.shape(np.stack([X,Y,Z],-1)[near_eye],sex,face,K); yc=float(ballfront(K,np.float64(ix),np.float64(iz))); c_=faces.shape(np.array([[ix,yc,iz]]),sex,face,K)[0]; r=r.copy(); r[near_eye]=np.hypot(W_[:,0]-c_[0],W_[:,2]-c_[2])
    iris=soft(r-ir,.045)*eye; e=np.where(eye,1-.45*G((up-Z)/.42)-.22*G((t-.02)/.10)-.18*G((t-1)/.10),1.); inner=(1-.75*G((r-ir)/.17))*(.55+.85*ss(iz+.35*ir,iz-.8*ir,Z)); e=np.where(iris>.5,inner*(1-.35*G((up-Z)/.35)),e); e=np.where(eye,e*(1-.97*soft(r-ir*.42,.05)),e)
    gl=soft(np.hypot(x-np.sign(x)*ix+.34*ir,Z-(iz+.36*ir))-.19*ir,.04)*eye+.45*soft(np.hypot(x-np.sign(x)*ix-.36*ir,Z-(iz-.42*ir))-.09*ir,.04)*eye
    c=np.clip(t,0,1); lash=np.where((t>-.02)&(t<1.0)&(Z>ez-.9),ss((.17 if M else .25)*(.55+.75*c)+.05,(.17 if M else .25)*(.55+.75*c)-.03,np.abs(Z-up-.06)),0)*(Y<-2)*ss(.02,.28,t); low=np.where((t>.12)&(t<.97),G((Z-lo+.02)/(.06 if M else .07)),0)*(Y<-2)
    if not M: hw=K['open'][0]; d,T=near(X,Z,[(ex+hw-.25,ez+.36),(ex+hw+.42,ez+.86)]); lash=np.maximum(lash,ss(.17-.12*T+.03,.17-.12*T-.03,d)*(Y<-1))
    li=np.where(eye,e,li); fold=np.where((t>.0)&(t<1.12),G((Z-up-.62-.1*t)/.13),0)*(Y<-2)*fr; li-=np.where(eye,0,(.22 if M else .17)*fold); li*=(1-.93*np.clip(lash,0,1))*(1-.55*low*(~eye))
    return np.stack([np.clip(np.maximum(hair,brow),0,1),iris,np.clip(eye*1.-iris,0,1),lip],-1),np.stack([np.clip(li,0,1.25)/1.25,np.clip(blush,0,1),stub,np.clip(gl,0,1)],-1)
def colour(mk,pt,skin,hair,eyes,stub=.35,scalp=1.):
    """what the game's shader does with the sheets, roughly"""
    skin,hair,eyes=(np.array(c,float) for c in(skin,hair,eyes)); mix=lambda a,b,w:a+(b-a)*w[...,None]; c=np.broadcast_to(skin,mk.shape[:-1]+(3,)).copy(); c=mix(c,skin*[1.06,.62,.52],pt[...,1]); c=mix(c,skin*[.86,.36,.33],mk[...,3]*.85); c=mix(c,hair*.8+skin*.1,pt[...,2]*stub); c=mix(c,hair,mk[...,0]); c=mix(c,np.array([.56,.52,.48]),mk[...,2]); c=mix(c,eyes,mk[...,1])
    d=pt[...,0]*1.25; e=np.maximum(mk[...,1]+mk[...,2],mk[...,0]); w=np.stack([1.15+(1-1.15)*e,1.75+(1-1.75)*e,1.9+(1-1.9)*e],-1); return mix(c*np.maximum(d,0)[...,None]**w,np.array([1.,1,1]),pt[...,3])
