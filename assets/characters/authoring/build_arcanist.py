"""Models the Arcanist's five robe sets for the crypt. Every robe is one long skirt that follows both legs, a bodice, a
shoulder mantle, and bell sleeves (the bracers piece); each set adds its own hat and ornaments:
  cairnlight   section 1: hood, rope belt, a stole with rune stones
  penitent     section 2: iron-banded hood, chains, shackles, oath papers with wax seals
  deepglow     section 3: mushroom hat with shining spots, crystals, a ragged hem
  cinderweave  section 4: tall collar, crown of flames, two hems cut like fire
  candlewake   section 4: ivory hood under a halo of lit candles, ribbons of gold thread round a flowing skirt
First make /tmp/smooth with refine_parts.py, then:
  python3 assets/characters/authoring/build_arcanist.py /tmp/smooth \\
      assets/characters/authoring/militia_uv.json assets/characters [set] [Male|Female]"""
import sys,json,math,os
import numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from armor_kit import *
PT,UVF,OUT=sys.argv[1:4]; UV=json.load(open(UVF))
GLOW,IRON,GOLD,CLOTH,TRIM,UNDER,HIDE,PARCH,DARK='metal1','metal2','metal3','cloth2','cloth1','cloth3','leather1','leather2','leather3'
def candle(sh,p,d,r,L,wt):
    """a lit candle in a gold cup: wax that has run down one side, and a flame"""
    d=unit(d); a=unit(np.cross(d,[.31,.52,.79])); b=np.cross(d,a); T=np.linspace(0,2*np.pi,9,endpoint=False); R=lambda y,k:[p+d*y+(a*math.cos(t)+b*math.sin(t))*r*k*(1+.10*math.sin(2*t+y*90)) for t in T]
    sh.grid([R(-.006,.3),R(-.004,1.35),R(.006,1.5),R(.007,1.0)],GOLD,wt,True); sh.grid([R(.005,1.05),R(L*.55,.92),R(L*.94,1.0),R(L,.55),R(L*.96,.02)],PARCH,wt,True)
    q=p+d*(L*.97); f=r*2.6; sh.grid([[q+Z*f*y+(a*math.cos(t)+b*math.sin(t))*r*k for t in T[::2]] for y,k in((0,.15),(.25,.62),(.55,.50),(1.1,.03))],GLOW,wt,True)
def run(sex,LOOK):
    B=Body(PT,sex,['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']); J=B.J; S={k:Shape() for k in('helmet','body','bracers','gloves','legs','boots')}
    wT=B.near('cloth_00_body'); sh=S['body']; zsh=J['LeftArm'][2]; xsh=abs(J['LeftArm'][0]); axis=lambda p: np.array([0,B.C(p[2]),p[2]])
    head=B.base['head_01']['co']; nk=head[head[:,2]<head[:,2].min()+.07]; nc=(nk.min(0)+nk.max(0))/2; nr=(nk.max(0)-nk.min(0))/2; zc=max(zsh+.075,nk[:,2].min()+.03)
    bk=lambda a:.5-.5*math.tanh((math.cos(a)+.35)/.18); hips=B.ring('cloth_00_body',1.0); wC,wL,wB=(B.ring('cloth_00_body',z) for z in(1.27,1.09,1.0)); wP=lambda p:wC if p[2]>1.15 else wL
    def wM(p):   # the mail skirt hangs between both legs
        if p[2]>1.08: return wT(p)
        if p[2]>1.0: k=(p[2]-1.0)/.08; a=wT(p); m={b:a.get(b,0)*k+hips.get(b,0)*(1-k) for b in{**a,**hips}}; m=dict(sorted(m.items(),key=lambda t:-t[1])[:4]); q=sum(m.values()); return{b:x/q for b,x in m.items()}
        k=.80*np.clip((1.0-p[2])/.23,0,1); q=.5+.5*math.tanh(p[0]/.09); return{'PT_Hips':1-k,'PT_LeftUpLeg':k*q,'PT_RightUpLeg':k*(1-q)}
    legs=lambda q,k:(lambda p:(lambda m:{'PT_Hips':1-m,'PT_LeftUpLeg':m*q,'PT_RightUpLeg':m*(1-q)})(k*np.clip((.99-p[2])/.20,0,1)**.8))
    KZ=J['LeftLeg'][2]; rnd=np.random.RandomState(5); ONE,TWO,THREE,FOUR,FIVE=(LOOK==x for x in('cairnlight','penitent','deepglow','cinderweave','candlewake'))
    # ---- the robe: a bodice, then a skirt that widens down to the ankles, with a lining so it is never see-through
    bk2=lambda a:.5-.5*math.tanh((math.cos(a)+.45)/.25); hemz={'cairnlight':.115,'penitent':.105,'deepglow':.12,'cinderweave':.10,'candlewake':.095}[LOOK]; flare={'cairnlight':.150,'penitent':.135,'deepglow':.185,'cinderweave':.190,'candlewake':.195}[LOOK]
    def gown(a,z,g=0):
        if z>=.98: return B.torso(a,z,.010+g)
        if z>=.80: return B.torso(a,z,.010+g+.012*(.98-z)/.18*(1-.7*bk2(a))+.004*step((.98-z)/.18)*math.cos(9*a+.7*math.sin(3*a)))
        q=B.torso(a,.80,0); d=q-np.array([0,B.C(.80),.80]); r=np.linalg.norm(d); h=(.80-z); r2=r+.010+g+.012*(1-.7*bk2(a))+flare*h**.92*(1-.50*bk2(a))+(.004+.030*h)*math.cos(9*a+.7*math.sin(3*a)+h*1.1); d=d/r
        return np.array([d[0]*r2,B.C(.80)+d[1]*r2,z])
    def wG(p):   # the skirt hangs from the hips and is carried by whichever leg is nearer
        if p[2]>1.06: return wT(p)
        m=.93*np.clip((1.0-p[2])/.26,0,1)**.85; kn=lerp(.55,.92,step((p[1]-B.C(.80)+.02)/.08))*step((KZ+.06-p[2])/.26); q=.5+.5*math.tanh(p[0]/.075); w={'PT_LeftUpLeg':m*q*(1-kn),'PT_RightUpLeg':m*(1-q)*(1-kn),'PT_LeftLeg':m*q*kn,'PT_RightLeg':m*(1-q)*kn,'PT_Hips':1-m}
        if p[2]>1.0: k=(p[2]-1.0)/.06; a=wT(p); w={b:a.get(b,0)*k+w.get(b,0)*(1-k) for b in{**a,**w}}
        w=dict(sorted(w.items(),key=lambda t:-t[1])[:4]); q=sum(w.values()); return{b:x/q for b,x in w.items()}
    def skirt(top,low,g,col,trim,wd,n=72,nv=13):   # low(a): height of the hem
        AA=np.linspace(0,2*np.pi,n,endpoint=False); V=list(np.linspace(0,1,nv)); G=[[gown(a,lerp(top,low(a)+wd,v),g) for a in AA] for v in V]+[[gown(a,low(a)+wd,g+.0035) for a in AA],[gown(a,low(a)+wd*.5,g+.0040) for a in AA],[gown(a,low(a),g+.0025) for a in AA]]
        k=len(G); G+=[[gown(a,low(a)+.002,g-.004) for a in AA]]+[[gown(a,lerp(low(a)+wd,min(top,.90),v),g-.006) for a in AA] for v in(0,.35,.7,1.)]; sh.grid(G,lambda i,j:col if i<nv-1 else trim if i<k-1 else UNDER,wG,True)
    sh.sign=axis; rag=lambda a:.050*abs(math.sin(a*7.5+1.1*math.sin(a*3)))**1.3+.018*math.sin(a*5+1); fire=lambda n,h:(lambda a:h*(1-abs(((a*n/(2*np.pi)+.12*math.sin(a*3))%1)*2-1))**.75)
    if FOUR:
        f1=fire(12,.085); f2=fire(10,.11); skirt(1.0,lambda a:hemz+f1(a),0,UNDER,GLOW,.016,96); skirt(1.01,lambda a:KZ-.060+f2(a),.014,CLOTH,GOLD,.013,96,8)
    elif FIVE:   # a wine under-robe, and an ivory one over it whose hem runs like melted wax
        wave=lambda a,k:.5+.5*math.sin(3*a+k)*math.cos(a*.5+k)
        skirt(1.0,lambda a:hemz,0,UNDER,GOLD,.016,72); skirt(1.01,lambda a:KZ-.215+.150*wave(a,.6),.014,CLOTH,GOLD,.014,96,10)
    elif THREE: skirt(1.0,lambda a:hemz+.6*rag(a),0,UNDER,UNDER,.02,90); skirt(1.01,lambda a:KZ-.13+1.5*rag(a+.5),.012,CLOTH,TRIM,.014,90,9)
    else: skirt(1.0,lambda a:hemz,0,CLOTH,TRIM,.030 if ONE else .016)
    sh.grid([[B.torso(a,z,.010-.006*bk(a),False) for a in B.A[::2]] for z in np.linspace(.97,zsh-.02,16)],CLOTH,wT,True)
    ell=lambda a,g,z:np.array([nc[0]+math.sin(a)*(nr[0]+g),nc[1]-math.cos(a)*(nr[1]+g),z]); top=np.array([B.torso(a,zsh-.02,.010-.006*bk(a),False) for a in B.A[::2]]); col_=np.array([ell(a,.012,zc+.010) for a in B.A[::2]]); G=[]
    for f in(0,.25,.5,.75,1.): q=top*(1-f)+col_*f; q[:,2]=top[:,2]+(col_[:,2]-top[:,2])*f**1.4; G.append(q)
    sh.grid(G,CLOTH,wT,True); sh.grid([[ell(a,g,z) for a in B.A[::3]] for z,g in((zc-.055,.004),(zc-.01,.007),(zc+.026,.009),(zc+.038,.005))],DARK if not ONE else UNDER,lambda p:{'PT_Neck':.6,'PT_Spine3':.4},True)
    on=lambda a,z,g:gown(a,z,g) if z<1.0 else B.torso(a,z,.010+g-.006*bk(a)*step((z-1.0)/.05))   # a point on the robe
    def strip(a0,a1,z0,z1,hw,g,col,trim,nv=12,rim=.007,point=0.,wt=None):   # a flat band of cloth that lies on the robe; hw in metres
        def f(u,v):
            x=lerp(-1,1,u); z=lerp(z0+point*abs(x),z1,v); a=lerp(a0,a1,v); p=on(a,z,g); r=max(math.hypot(p[0],p[1]-B.C(max(z,.8))),.08); return on(a+x*hw/r,z,g)
        sh.plate(f,wt or wG,4,nv,col,trim,rim=rim,lift=.0015,thick=.003,solid=True); return f
    # ---- shoulder mantle
    nA=len(B.A)
    MD={'cairnlight':1.0,'penitent':1.25,'deepglow':.95,'cinderweave':.80,'candlewake':1.10}[LOOK]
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
        zb=zsh-MD*(.070+.085*max(0,1-abs(wrap(a))/.75))+.10*step((abs(math.sin(a))-.72)/.25)+.050*bk(a)*(abs(math.sin(a))<.9)*step((.95-abs(math.sin(a)))/.25); pts=[mp(a,e,.018) for e in es]; lo.append(next((e for e,p in zip(es,pts) if p[2]>=zb),0.)); nx=1/math.sqrt((math.sin(a)/(nr[0]+.030))**2+(math.cos(a)/(nr[1]+.030))**2)
        hi.append(next((e for e,p in zip(es,pts) if e>.3 and (p[2]>zc-.004 or math.hypot(p[0],p[1]-C0[1])<nx)),es[-1]))
    lo,hi=smooth(lo,2),smooth(np.maximum(hi,smooth(hi,30)),12); at=lambda T,a:np.interp(a%(2*np.pi),B.A,T,period=2*np.pi)
    man=lambda a,v,g:mp(a,lerp(at(lo,a),at(hi,a),v),.021-.009*bk(a)+.004*(1-v)+g)
    def wS(p): k=.55*step((abs(p[0])-.07)/.09); q='Left' if p[0]>0 else 'Right'; return{'PT_Spine3':1-k,f'PT_{q}Shoulder':k}
    sh.sign=lambda p:C0; cut_={'cairnlight':lambda a:0,'penitent':lambda a:0,'deepglow':lambda a:.16*abs(math.sin(a*6.5)),'cinderweave':lambda a:.20*(1-abs(((a*9/math.pi)%1)*2-1)),'candlewake':lambda a:.22*(1-abs(((a*7/(2*math.pi)+.5)%1)*2-1))**1.6}[LOOK]
    sh.plate(lambda u,v:(lambda a:man(a,cut_(a)*(1-v)+v,0))(u*2*math.pi),wS,72 if THREE or FOUR else 84 if FIVE else 48,5,CLOTH if not TWO else UNDER,TRIM if ONE else GOLD if FOUR or FIVE else TRIM,rim=.012 if not ONE else .016,lift=.003,closed=True)
    wC=B.ring('cloth_00_body',1.27); sh.sign=axis
    def necklace(gz,gd): return lambda a:(lambda k:lerp(ell(a,.034,zc-.004),man(a,.35,.004) if 0 else B.torso(a,zsh-.045-gd,.040),k))(.95*max(math.cos(a),0)**1.5+.10)
    # ---- belts and ornaments
    off=lambda a,g:g-.012*bk(a)
    if ONE:
        for z,ph in((1.012,0),(.994,2.)): sh.tube([B.torso(a,z+.004*math.sin(a*2+ph),off(a,.022)) for a in B.A[::2]],.0085,HIDE,wB,6)
        for s in(1,-1):
            f=strip(s*.40,s*.44,hemz+.10,zsh-.075,.036,.010,UNDER,TRIM,16,.006)
            for z in(.36,.62,1.19): p=f(.5,(z-hemz-.10)/(zsh-.075-hemz-.10)); q=on(s*.42,z,.0); n=unit(p-np.array([0,B.C(max(z,.8)),z])); slab(sh,p+n*.002,n,Z,.022,.029,.010,IRON,wG(p)); t1=unit(np.cross(Z,n)); c=p+n*.0125; w_=wG(p); sh.tube([c+Z*.017,c-Z*.017],.0024,GLOW,w_,5,False); sh.tube([c+Z*.010+t1*.010,c-Z*.001,c+Z*.010-t1*.010],.0024,GLOW,w_,5,False)
            P=[on(s*.10+s*.05*t,lerp(1.0,.70,t),.022+.006*math.sin(t*3)) for t in np.linspace(0,1,8)]; sh.tube(P,.0075,HIDE,wG,6,False); horn(sh,[P[-1]-Z*x for x in(-.004,.008,.03,.055)],[.009,.013,.011,.012],HIDE,wG(P[-1]),8)
        p=B.torso(.0,1.004,.030); sh.stud(p,-Y,.017,HIDE,wB,.8,10)
    if TWO:
        ribbon(sh,[B.torso(a,1.0,off(a,.018)) for a in B.A[::2]],axis,.050,.008,HIDE,wB,True); p=B.torso(0,1.0,.026); slab(sh,p,-Y,Z,.033,.033,.008,IRON,wB,5.); slab(sh,p-Y*.008-Z*.002,-Y,Z,.006,.014,.0015,DARK,wB,3.)
        for s in(1,-1):   # chains over the chest, and one that hangs round the hips
            Q=[(s*lerp(-1.15,.95,t),lerp(1.035,zsh-.115,t)) for t in np.linspace(0,1,24)]; P=[B.torso(a,z,.018+(.005 if s>0 else 0)) for a,z in Q]; sh.chain(P,[unit(p-axis(p)) for p in P],.0185,.028,.0175,.0030,IRON,wT)
        P=[on(a,.945-.045*math.sin(a*2)**2,.020-.010*bk2(a)) for a in np.linspace(0,2*np.pi,60)]; sh.chain(P,[unit(p-axis(p)) for p in P],.0205,.030,.019,.0032,IRON,wG)
        for a,z0,z1,hw in((-.52,.44,.955,.034),(.30,.60,.955,.030),(.74,.36,.955,.036),(-1.05,.56,.955,.030),(1.5,.50,.955,.032),(-1.75,.42,.955,.034)):   # oath papers
            f=strip(a,a*1.02,z0,z1,hw,.013,PARCH,PARCH,8,.004,.010)
            for k in range(6): v=lerp(.12,.80,k/5); w0=.62 if k%3 else .40; ribbon(sh,[f(u,v)+unit(f(u,v)-axis([0,0,z1]))*np.array([1,1,0])*.0010 for u in np.linspace(.5-w0/2-.08,.5+w0/2,4)],lambda p:np.array([0,B.C(max(p[2],.8)),p[2]]),.0045,.0008,DARK,wG)
            p=f(.5,.93); n=unit((p-axis(p))*np.array([1,1,0])); slab(sh,p+n*.001,n,Z,.016,.016,.007,TRIM,wG(p),2.); 
    if THREE:
        ribbon(sh,[B.torso(a,1.0,off(a,.018)) for a in B.A[::2]],axis,.038,.008,HIDE,wB,True)
        for i,(a,L,r) in enumerate(((-.62,.075,.013),(-.38,.105,.016),(-.12,.070,.012),(.50,.090,.014),(.78,.062,.012))):   # crystals hung from the belt
            p=on(a,.965,.022); w_=wG(p-Z*.05); sh.tube([p+Z*.03,p-Z*.004],.0028,HIDE,wB,5,False); crystal(sh,p-Z*.012,-Z,r,L,w_); sh.tube([p-Z*.010+(X*math.cos(t)+Y*math.sin(t))*r*.95 for t in np.linspace(0,2*np.pi,8,endpoint=False)],.0035,IRON,w_,5)
        for s,items in((1,((-10,.13,.020),(22,.10,.016),(-38,.095,.016),(48,.075,.013),(8,.075,.013))),(-1,((0,.080,.014),(30,.060,.011),(-30,.065,.012)))):   # and growing from the shoulders
            A_=J[('Left' if s>0 else 'Right')+'Arm']; Sd='Left' if s>0 else 'Right'
            for k,(ph,L,r) in enumerate(items): ph=math.radians(ph); d=np.array([s*(.42+.12*(k%2)),math.sin(ph)*.9,math.cos(ph)]); q=A_+np.array([s*(-.010+.020*(k%3)),math.sin(ph)*.062,.052+.012*math.cos(ph)]); crystal(sh,q,d,r,L,{f'PT_{Sd}Shoulder':.6,f'PT_{Sd}Arm':.4})
        for i in range(16): a=rnd.uniform(0,2*np.pi); z=rnd.uniform(.20,.46); p=on(a,z,.0); n=unit((p-np.array([0,B.C(.8),z]))*np.array([1,1,0])); slab(sh,p+n*.001,n,Z,r_:=rnd.uniform(.006,.012),r_,.003,GLOW,wG(p),2.,10)
    if FIVE:
        four=lambda t,k=.72:1-k*abs(math.sin(2*t))**.55   # the outline of a four-pointed star
        def spark(S_,p,n,r,h,wt,col=GLOW,back=None):
            if back: disc(S_,p-unit(n)*.001,n,[(r*1.45,-.002,back),(r*1.45,h*.35,back),(.001,h*.6,back)],wt,24,four)
            disc(S_,p,n,[(r,-.002,col),(r,h*.5,col),(r*.45,h,col),(.0005,h*1.1,col)],wt,24,four)
        ribbon(sh,[B.torso(a,1.0,off(a,.022)) for a in B.A[::2]],axis,.050,.008,UNDER,wB,True); [ribbon(sh,[B.torso(a,1.0+e*.024,off(a,.024)) for a in B.A[::2]],axis,.008,.010,GOLD,wB,True) for e in(1,-1)]
        p=B.torso(0,1.0,.034); disc(sh,p,-Y,[(.040,-.006,GOLD),(.040,.005,GOLD),(.034,.008,GOLD),(.030,.004,UNDER),(.001,.004,UNDER)],wB,26); spark(sh,p-Y*.005,-Y,.030,.010,wB)
        for k,(z0,amp,w,g_,cl) in enumerate(((.735,.060,.0230,.020,GLOW),(.690,.070,.0080,.021,GOLD),(.610,.075,.0170,.021,GLOW),(.500,.060,.0100,.012,GLOW))):   # gold thread: ribbons that wind round the skirt
            zz=lambda a:z0+amp*math.sin(2*a+k*1.3)+.022*math.sin(5*a+k*2.1); ribbon(sh,[on(a,zz(a),g_ if zz(a)>KZ-.215+.150*wave(a,.6)+.012 else .006) for a in np.linspace(0,2*np.pi,110,endpoint=False)],lambda p:np.array([0,B.C(.8),p[2]]),w,.0022,cl,wG,True)
        for i in range(26): a=i*2.399; z=.20+.26*((i*.618)%1); p=on(a,z,.003); n=unit((p-np.array([0,B.C(.8),z]))*np.array([1,1,0])); spark(sh,p,n,(.010,.015,.007)[i%3],.0035,wG(p),GLOW if i%4 else GOLD)
        f=strip(0,0,KZ-.10,.970,.050,.030,UNDER,GOLD,14,.007,.055,lambda p:wG((0,p[1],p[2])))
        for v,r in((.86,.020),(.66,.026),(.44,.020),(.24,.014)): p=f(.5,v); q=unit(f(.5,v+.03)-f(.5,v-.03)); n=np.cross(X,q); spark(sh,p+(n if n[1]<0 else -n)*.002,n if n[1]<0 else -n,r,.005,wG((0,p[1],p[2])))
        q=man(0,.40,.005); disc(sh,q,q-C0,[(.034,-.006,GOLD),(.034,.004,GOLD),(.028,.007,GOLD),(.025,.004,UNDER),(.001,.004,UNDER)],wS,24); spark(sh,q+unit(q-C0)*.004,q-C0,.030,.011,wS)
        for i in range(7):
            a=2*math.pi*i/7
            if math.cos(a)>-.2 and i: p=man(a,.22,.004); spark(sh,p,p-C0,.015,.005,wS)
        for s,Sd in((1,'Left'),(-1,'Right')):   # three candles float over each shoulder
            A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.6,f'PT_{Sd}Arm':.4}
            for ph,h_,L,r,cl in((-26,.105,.060,.0110,GLOW),(0,.128,.090,.0150,GOLD),(26,.105,.060,.0110,GLOW)): ph=math.radians(ph); q=A_+np.array([s*.020,math.sin(ph)*.150,h_-.020]); candle(sh,q-Z*L*.45,Z,r,L*.62,wt)
    if FOUR:
        P=[B.torso(a,1.0-.012*math.cos(a),off(a,.024)) for a in B.A[::2]]; ribbon(sh,P,axis,.046,.009,HIDE,wB,True); ribbon(sh,[p+Z*.026 for p in P],axis,.007,.012,GOLD,wB,True); ribbon(sh,[p-Z*.026 for p in P],axis,.007,.012,GOLD,wB,True)
        strip(0,0,KZ-.13,.972,.052,.030,UNDER,GOLD,14,.008,.06,lambda p:wG((0,p[1],p[2]))); p=B.torso(0,.99,.034)
        for w,h,d,cl in((.034,.040,.010,GOLD),(.023,.028,.017,GLOW)): slab(sh,p,-Y,Z,w,h,d,cl,wB,1.4)
        for z,k in((.80,1.),(.70,.85),(.60,.7)): q=on(0,z,.0325); w_=wG(q); tn=unit(on(0,z+.02,.0325)-on(0,z-.02,.0325)); slab(sh,q,np.cross(X,tn)*(1 if np.cross(X,tn)[1]<0 else -1),tn,.016*k,.030*k,.004,GLOW,w_,1.2)
        q=man(0,.42,.004); slab(sh,q,unit(q-C0),Z,.026,.026,.010,GOLD,wS,2.); slab(sh,q,unit(q-C0),Z,.017,.017,.018,GLOW,wS,2.)
        # tall collar, open in front, with a flame-cut rim
        fl=lambda u:.030*(1-abs(((u*7)%1)*2-1)); sh.sign=lambda p:np.array([nc[0],nc[1],p[2]+.05]); sh.plate(lambda u,v:(lambda a:ell(a,lerp(.030,.118,v**1.1),lerp(zc-.030,zc+.050+.115*math.sin(math.pi*u)**.6+fl(u),v)))(lerp(.80,2*math.pi-.80,u)),lambda p:{'PT_Spine3':1.},56,6,CLOTH,GOLD,rim=.009,lift=.003,thick=.006,solid=True); sh.sign=axis
        for s,Sd in((1,'Left'),(-1,'Right')):   # tongues of flame rise from the shoulders
            A_=J[Sd+'Arm']; wt={f'PT_{Sd}Shoulder':.6,f'PT_{Sd}Arm':.4}
            for ph,L,r,cl in((-34,.100,.019,GOLD),(-8,.150,.024,GOLD),(20,.125,.021,GOLD),(44,.085,.017,GOLD),(-20,.085,.013,GLOW),(6,.110,.015,GLOW),(32,.080,.013,GLOW)):
                ph=math.radians(ph); q=A_+np.array([s*(.006 if cl==GOLD else .026),math.sin(ph)*.070,.040+.022*math.cos(ph)]); T=np.linspace(0,1,9); horn(sh,[q+np.array([s*(.085*math.sin(t*2.2)),math.sin(ph)*.05*t,L*1.45*t**1.15]) for t in T],[1.35*r*(math.sin(min(t*1.4+.55,math.pi/2))*(1-t)**.7)+.0010 for t in T],cl,wt,8,.55)
    # ---- arms, bell sleeves, gloves, trousers and shoes
    for s,Sd in((1,'Left'),(-1,'Right')):
        f_,h=J[Sd+'ForeArm'],J[Sd+'Hand']; L=h-f_; wb={f'PT_{Sd}ForeArm':1.}; b=S['bracers']; fn=B.limb('cloth_00_body',f_,L,-.05,.95,13,32,Z,-Y); lg=lambda p,f_=f_,L=L: f_+L*((p-f_)@L/(L@L)); b.sign=lg
        wide={'cairnlight':.115,'penitent':.095,'deepglow':.135,'cinderweave':.160,'candlewake':.165}[LOOK]; T=np.linspace(0,2*np.pi,28,endpoint=False)
        ej=lambda t:0 if ONE or TWO else .05*(1-abs(((t*5/np.pi)%1)*2-1)) if FOUR else .05*abs(math.sin(t*3.5+1))
        bell=lambda t,f,g:fn(t,min(f,.95),.011+g+wide*.45*max(f,0)**2+wide*max(f,0)**2.4*max(-math.cos(t),0)**1.4)+L*max(f-.95,0)
        we_=lambda p,f_=f_,L=L,Sd=Sd:(lambda k:{f'PT_{Sd}Arm':.5*(1-k),f'PT_{Sd}ForeArm':.5+.5*k})(step(((p-f_)@L/(L@L)+.04)/.16))
        tw=.10 if ONE else .06; F_=[-.05,.08,.22,.36,.50,.64,.76]; G=[[bell(t,f*(1-tw)/.94 if f>0 else f,0) for t in T] for f in F_]+[[bell(t,.97-tw-ej(t)*3,g_) for t in T] for g_ in(0,.003)]+[[bell(t,.97-ej(t)*3,.003) for t in T],[bell(t,.965-ej(t)*3,-.004) for t in T],[bell(t,.55,-.006) for t in T],[bell(t,.2,-.006) for t in T]]
        b.grid(G,lambda i,j:CLOTH if i<7 else (TRIM if not (FOUR or FIVE) else GOLD if FIVE else GLOW) if i<9 else UNDER,we_,True)
        if TWO:   # broken shackles
            for q in(.70,): ribbon(b,[bell(t,q,.0015) for t in T],lg,.030,.008,IRON,wb,True); p=bell(math.pi*.92,q,.012); P=[p+np.array([0,-.004*k,-.016*k]) for k in range(6)]; b.chain(P,[-Y]*6,.018,.028,.0175,.0030,IRON,wb); [b.stud(bell(t,q,.009),bell(t,q,.02)-bell(t,q,0),.005,IRON,wb,.7,7) for t in(0,1.57,4.71)]
        if FOUR: ribbon(b,[bell(t,.34,.0005) for t in T],lg,.016,.004,GOLD,wb,True)
        if FIVE: [ribbon(b,[bell(t,q+.035*math.sin(2*t+k*1.7)+.012*math.sin(5*t),.0010) for t in np.linspace(0,2*np.pi,48,endpoint=False)],lg,w,.0024,cl,wb,True) for k,(q,w,cl) in enumerate(((.42,.0070,GOLD),(.54,.0170,GLOW),(.70,.0100,GLOW)))]
        if ONE: ribbon(b,[bell(t,.30,.0005) for t in T],lg,.012,.004,HIDE,wb,True)
        if THREE:
            for t,f in((-.6,.45),(.1,.62),(.7,.40),(-1.3,.66)): p=bell(t,f,.0); n=unit(p-lg(p)); slab(b,p+n*.001,n,unit(L),.009,.009,.003,GLOW,wb,2.,10)
        g_=S['gloves']; gn=B.limb('cloth_00_gauntlets',h,X*s,-.05,.085,10,28,Z,-Y); g_.sign=lambda p,h=h: np.array([p[0],h[1],h[2]]); wh_={f'PT_{Sd}Hand':1.}; wc={f'PT_{Sd}ForeArm':.4,f'PT_{Sd}Hand':.6}
        ribbon(g_,[gn(t,-.012,.002) for t in T],g_.sign,.026,.005,HIDE,wc,True)
        if TWO: [ribbon(g_,[gn(t,x+.006*math.sin(t+x*90),.002) for t in T],g_.sign,.013,.003,PARCH,wh_ if x>.01 else wc,True) for x in(.010,.026,.042)]
        else: p=gn(0,.040,.003); slab(g_,p,p-g_.sign(p),X,.013,.013,.006,GOLD if FOUR or FIVE else IRON,wh_); slab(g_,p,p-g_.sign(p),X,.008,.008,.010,GLOW,wh_,2.,10)
        bo=S['boots']; BC=B.base['cloth_00_boots']['co']; BC=BC[BC[:,0]*s>0]; LG=B.base['cloth_00_legs']['co']; ztop=BC[:,2].max(); wo=B.near('cloth_00_boots'); ft=J[Sd+'Foot']; wd={f'PT_{Sd}Leg':1.}
        def cen(z,co=LG,d=.03): m=co[(abs(co[:,2]-z)<d)&(co[:,0]*s>0)]; return (m.min(0)+m.max(0))/2
        c1,c2=cen(.20,BC),cen(.12,BC); o2=np.array([c1[0],c1[1],.20]); ax2=np.array([c2[0]-c1[0],c2[1]-c1[1],-.08]); gb=B.limb('cloth_00_boots',o2,ax2,0.,1.,6,28,-Y,X*s,3,.13); bo.sign=lambda p: o2+ax2*((.20-p[2])/.08)
        for q in(.15,.85): ribbon(bo,[gb(t,q,.002) for t in np.linspace(0,2*np.pi,22,endpoint=False)],bo.sign,.016,.004,TRIM if q<.5 else HIDE,wd,True)
        fy0,fy1=BC[:,1].min(),ft[1]-.035; ot=np.array([cen(.03,BC,.03)[0],fy1,.028]); Lf=fy1-fy0-.012; fl2=B.limb('cloth_00_boots',ot,-Y,0.,Lf,12,28,Z,X*s,2,.16); bo.sign=lambda p: np.array([ot[0],p[1],.02])
        bo.plate(lambda u,v:(lambda q:np.array([q[0],q[1],max(q[2],.012)]))(fl2(math.radians(lerp(-80,80,u)),lerp(Lf*(.42+.2*abs(2*u-1)),Lf*.95,v),.004)),wo,10,2,GOLD if FOUR or FIVE else IRON if TWO else HIDE,GOLD if FOUR or FIVE else IRON if TWO else TRIM,rim=.007,lift=.002,thick=.004,solid=True)
        l=S['legs']; K=J[Sd+'Leg']; za,zq=.87,.24; ca,cb=cen(za),cen(zq); o=np.array([ca[0],ca[1],za]); ax=np.array([cb[0]-ca[0],cb[1]-ca[1],zq-za]); lf=B.limb('cloth_00_legs',o,ax,0.,1.,22,32,-Y,X*s,3,.13); F=lambda z:(z-za)/ax[2]; l.sign=lambda p,o=o,ax=ax: o+ax*((p-o)@ax/(ax@ax))
        for z in(.40,.36,.32): ribbon(l,[lf(t,F(z+.010*math.sin(t)),.002) for t in np.linspace(0,2*np.pi,20,endpoint=False)],l.sign,.018,.004,HIDE if TWO else UNDER,wd,True)
    # ---- heads
    H=S['helmet']; wh={'PT_Head':1.}; up=head[head[:,2]>head[:,2].max()-.15]; c=(up.min(0)+up.max(0))/2; hr=(up.max(0)-up.min(0))/2+np.array([.016,.018,0]); zt=head[:,2].max()+.026; ze=J['Head'][2]+.098; zb=ze+.036; hz=zt-zb; zlo=J['Head'][2]-.020
    C1=np.array([c[0],c[1],zb]); H.sign=lambda p: np.array([c[0],c[1],min(p[2],zb)])
    def skin(a,z,g):
        t=min(max((z-zb)/hz,0),1); r=(1-t**2.05)**(1/2.05); dn=max(zb-z,0)/(zb-zlo); x,y=math.sin(a),-math.cos(a); back=step((abs(wrap(a))-1.5)/1.1)
        k=1-.055*dn; fl_=.034*back*max(dn-.45,0)**1.6/.38; nose=.004*max(0,1-abs(wrap(a))/.55)*(1-t)**.5
        return np.array([c[0]+x*((hr[0])*k*r+g*max(r,.15)+fl_),c[1]+y*(hr[1]*k*r+g*max(r,.15)+fl_)-nose,z+g*t])
    H.sign=lambda p:np.array([c[0],c[1],p[2]]); hr0=(up.max(0)-up.min(0))/2
    if ONE or TWO or FIVE:
        hr=hr0; zt=head[:,2].max(); zlo=J['Head'][2]-.022
        yf=head[(abs(head[:,2]-ze)<.05)&(abs(head[:,0]-c[0])<.03)][:,1].min(); yb=c[1]+hr[1]+.046; cz=ze+.004; H.sign=lambda p:np.array([c[0],c[1]+.02,cz])
        def hood(u,v):   # rings round the face opening, closing behind the head
            q=u*2*math.pi; x,z=math.sin(q),math.cos(q); e=(abs(x)**2.25+abs(z)**2.25)**(-1/2.25); w=v**.9
            k=(1-(max(w-.16,0)/.84)**2.0)**(1/2.0) if w<1 else 0.; k=max(k,.02); open_=1-(.10+.40*max(z,0)**2)*(1-step(w/.30))
            rx=(hr[0]+.030)*(1+.05*math.sin(math.pi*min(w*1.4,1))); rz=(zt+.030-cz) if z>0 else (cz-zlo+.030)
            fold=.0075*math.cos(q*7+1.2)*step(w/.3)*(1 if z<.2 else .25)
            up_=.030*bump(wrap(q),.34)*(1-.55*w)*step(k*2); dn=.026*bump(wrap(q-math.pi),.45)*(1-w)
            return np.array([c[0]+x*e*(rx*open_+fold)*k,yf-.014-.030*max(z,0)*(1-w)+(yb-yf+.014)*w+.018*w*max(z,0),cz+z*e*(rz*open_+fold)*k+up_-dn+.012*w])
        H.plate(hood,wh,40,11,CLOTH,TRIM if not FIVE else GOLD,rim=.012 if TWO else .017,lift=.004,thick=.006,closed=True,only='bottom',solid=True)
        H.sign=lambda p: np.array([nc[0],nc[1],p[2]-.05]); wn=lambda p:(lambda k:{'PT_Head':.35*k,'PT_Neck':.45,'PT_Spine3':.55-.35*k})(step((p[2]-zc)/.06))
        for z0,z1,g0,g1,ph in((zc-.012,zc+.052,.062,.026,0.),(zc+.012,zc+.074,.046,.018,1.3)):
            H.plate(lambda u,v,z0=z0,z1=z1,g0=g0,g1=g1,ph=ph:(lambda a:ell(a,lerp(g0,g1,v**.8)+.004*math.cos(5*a+ph),lerp(z0-.030*max(0,1-abs(wrap(a))/.9)+.004*math.sin(3*a+ph),z1,v)))(u*2*math.pi),wn,28,3,CLOTH,CLOTH,rim=.009,lift=.003,thick=.005,closed=True,only='bottom')
        if ONE: p=hood(0,.10); slab(H,p+Z*.004-Y*.004,unit(np.array([0,-.75,.65])),Z,.017,.022,.010,IRON,wh); slab(H,p+Z*.004-Y*.004,unit(np.array([0,-.75,.65])),Z,.008,.012,.013,GLOW,wh,1.6)
        if FIVE:   # a star on the brow, and a halo of candles that stands behind the head
            H.grid([[hood(u,v)*.93+np.array([c[0],c[1]+.02,cz])*.07 for u in np.linspace(0,1,30,endpoint=False)] for v in np.linspace(0,.9,8)],UNDER,wh,True)
            p=hood(0,.10); n=unit(np.array([0,-.75,.55])); disc(H,p+Z*.004-Y*.004,n,[(.028,-.004,GOLD),(.028,.005,GOLD),(.012,.010,GOLD),(.0005,.012,GOLD)],wh,24,lambda t:1-.72*abs(math.sin(2*t))**.55); slab(H,p+Z*.004-Y*.004+n*.008,n,Z,.008,.008,.006,GLOW,wh,2.,10)
            o=np.array([c[0],c[1]+.105,cz+.030]); D=lambda t:X*math.sin(t)+Z*math.cos(t); T=np.linspace(-2.05,2.05,46); R0=.172
            H.sweep([o+D(t)*R0 for t in T],[Y]*46,[D(t) for t in T],[(-.0050,-.0075),(-.0062,0),(-.0050,.0075),(.0050,.0075),(.0062,0),(.0050,-.0075)],GOLD,wh); H.tube([o+D(t)*(R0-.020) for t in T[3:-3]],.0032,GLOW,wh,6,False)
            for i in range(9):
                t=lerp(-1.80,1.80,i/8); big=i%2==0; candle(H,o+D(t)*(R0+.004),unit(D(t)*.75+Z*.45),.0110 if big else .0085,(.062 if i==4 else .050) if big else .034,wh)
            for t in(-1.35,-.45,.45,1.35): disc(H,o+D(t)*R0-Y*.007,-Y,[(.017,-.002,GLOW),(.017,.002,GLOW),(.0005,.007,GLOW)],wh,16,lambda q:1-.72*abs(math.sin(2*q))**.55)
            for s in(1,-1): H.tube([o+D(s*2.05)*R0,o+D(s*2.2)*(R0*.72)-Y*.030,np.array([c[0]+s*.060,c[1]+.060,cz-.045])],.0045,GOLD,wh,6,False)
        if TWO:   # two iron bands riveted over the hood, and one round the neck
            ribbon(H,[hood(u,.24) for u in np.linspace(-.30,.30,24)],lambda p:np.array([c[0],c[1]+.02,cz]),.024,.006,IRON,wh); ribbon(H,[hood(0,v) for v in np.linspace(.03,.95,16)],lambda p:np.array([c[0],c[1]+.02,cz]),.024,.0075,IRON,wh)
            for u in(-.24,-.16,-.08,.08,.16,.24): p=hood(u,.24); n=unit(p-np.array([c[0],c[1]+.02,cz])); H.stud(p+n*.006,n,.006,IRON,wh,.7,7)
            for v in(.08,.24,.42,.60): p=hood(0,v); n=unit(p-np.array([c[0],c[1]+.02,cz])); H.stud(p+n*.008,n,.006,IRON,wh,.7,7)
    else:   # a close cap that leaves the face free
        coif=lambda s:H.plate(lambda u,v:(lambda a:skin(s*a,lerp(zlo-.020,zb+.012,v),-.003))(lerp(.88,math.pi,u)),wh,18,7,DARK if FOUR else UNDER,DARK if FOUR else UNDER,rim=.008,lift=.002,thick=.006,solid=True)
        coif(1); coif(-1); H.grid([[skin(a,zb+.006+(hz-.006)*math.sin(q),-.002) for a in B.A[::3]] for q in np.linspace(0,1.555,9)],DARK if FOUR else UNDER,wh,True)
    if THREE:   # the mushroom hat: a drooping cap with pale gills underneath
        o=np.array([c[0],c[1]+.012,zb+.040]); wav=lambda a:1+.045*math.sin(3*a+.6)+.025*math.sin(5*a)
        def cap(a,q):   # q 0 rim .. 1 tip
            r=.232*wav(a)*(1-q**2.1)**.62 if q<1 else 0; z=-.030+.022*max(math.cos(a),0)*(1-q)-.014*math.sin(3*a+.6)*(1-q)+.200*q**.90+.050*q**6; return o+np.array([math.sin(a)*r,-math.cos(a)*r+.030*q**3,z])
        Q=[0,.02,.06,.14,.24,.36,.48,.60,.71,.81,.89,.95,.985,.999]; R=[[cap(a,q) for a in B.A[::2]] for q in Q]
        und=[[o+(cap(a,0)-o)*np.array([k,k,1])+Z*((1-k)*.075+(.004 if j%2 else 0)) for j,a in enumerate(B.A)] for k in(.985,.80,.60,.46)]
        H.grid(R,lambda i,j:TRIM if i<2 else CLOTH,wh,True); H.cap(R[-1],CLOTH,wh); H.grid(und+[[p-Z*.004 for p in und[-1]]],PARCH,wh,True)
        for i in range(21): a=i*2.399; q=.10+.80*(i/20)**.9; p=cap(a,q); n=unit(np.cross(cap(a+.05,q)-cap(a-.05,q),cap(a,q+.03)-cap(a,q-.03))); n=n if n@(p-o)>0 else -n; r=.021*(1-.45*q)*(1+.35*math.sin(i*2.3)); slab(H,p-n*.001,n,Z+Y*.3,r,r,.005,GLOW,wh,2.,14)
        ribbon(H,[skin(a,zb+.010,.004) for a in B.A[::2]],lambda p:np.array([c[0],c[1],p[2]]),.022,.006,HIDE,wh,True)
        for k,(a,L) in enumerate(((1.35,.075),(1.62,.055),(-1.42,.065))): p=cap(a,0)*.96+o*.04; H.tube([p,p-Z*.030],.0022,HIDE,wh,5,False); crystal(H,p-Z*.030,-Z,.0095,L,wh)
    if FOUR:   # the crown of flames
        H.sign=lambda p:np.array([c[0],c[1],p[2]]); zr=ze+.066; band=lambda a,v,g:skin(a,lerp(zr-.012-.022*max(0,1-abs(wrap(a))/.40),zr+.020,v),.006+g)
        H.plate(lambda u,v:band(u*2*math.pi,v,0),wh,60,2,GOLD,GOLD,rim=.007,lift=.003,thick=.006,closed=True)
        for a0,L,hw,cl,o_ in[(0,.150,.026,GOLD,0)]+[(s*x,L,w,cl,o_) for s in(1,-1) for x,L,w,cl,o_ in((.36,.095,.019,GLOW,1),(.72,.125,.022,GOLD,0),(1.10,.085,.018,GLOW,1),(1.50,.110,.021,GOLD,0),(1.95,.080,.017,GLOW,1),(2.45,.095,.020,GOLD,0),(2.90,.070,.016,GLOW,1))]:
            q=band(a0,.55,-.004); r=unit(np.array([math.sin(a0),-math.cos(a0),0])); t_=unit(np.cross(Z,r)); T=np.linspace(0,1,9); horn(H,[q+r*(.030*math.sin(t*2.6)+.004*o_)+t_*.012*math.sin(t*5+a0*3)*t+Z*L*t for t in T],[hw*math.sin(min(t*1.6+.6,math.pi/2))*(1-t)**.75*.8+.001 for t in T],cl,wh,8,.6)
        p=band(0,.42,.006); slab(H,p,-Y,Z,.021,.029,.008,GOLD,wh,1.3); slab(H,p,-Y,Z,.014,.020,.014,GLOW,wh,1.3)
    # ---- what the body lends
    B.lend(S['legs'],'cloth_00_legs',DARK); B.lend(S['boots'],'cloth_00_boots',HIDE if not FOUR else DARK,None,lambda p:p[2]<.215); B.lend(S['gloves'],'cloth_00_gauntlets',DARK if not TWO else HIDE)
    B.lend(S['body'],'cloth_00_body',CLOTH,None,lambda p:abs(p[0])>xsh-.03 and p[2]>1.15)
    os.makedirs(f'{OUT}/arcanist_{LOOK}',exist_ok=True); B.write(S,UV,f'{OUT}/arcanist_{LOOK}/{LOOK}_{sex.lower()}_{{}}.glb',alone=('helmet',),glow=(GLOW,))
for k in(sys.argv[4:5] or['cairnlight','penitent','deepglow','cinderweave','candlewake']):
    for s in(sys.argv[5:] or['Male','Female']): run(s,k)
