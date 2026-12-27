"""The eight faces. Each has its own head shape and its own nose, eyes, mouth and brows (the usual advice against "same face"),
made by pushing the finished head (cm), so all share one mesh, the same expressions and the same place on the painted sheet.
Nothing above the brows, no hairline and no ear moves, so hair fits every face. BROW and LOOK are painted per face (paint.py).
Order is saved with characters, never reorder: 0 steady 1 veteran 2 square 3 lean 4 long 5 broad 6 young 7 hawk."""
import numpy as np
from sdf import ss
# jaw/cheek: corner of the jaw and cheekbone out. full/hollow: flesh of the cheek out/in. jowl: weight along the jaw. long: chin down. wide: whole face.
# mid: fills between the jaw corner and the chin. neck: slimmer.
# nosew width, bulb tip, nose length down, bridge forward, bw its width, hook/upturn tip down/up. apart: eyes. tilt: outer corner up. hood: heavy upper lid.
FACES={'male':[{},
 dict(jaw=.50,jowl=.55,long=.55,hollow=.25,nosew=1.22,bulb=1.18,nose=.40,bridge=.20,eyez=.82,tilt=-.20,hood=.22,lipz=.72,lipx=1.06,corner=-.26,brow=.40,chinw=1.12),
 dict(jaw=.55,jawz=-.25,mid=.75,chinw=1.34,chin=.40,long=-.30,wide=1.02,full=.15,nosew=1.12,bw=1.12,lipx=1.05,lipz=1.12,brow=.30,eyez=.95),
 dict(wide=.955,cheek=.55,hollow=.62,jaw=-.85,chinw=.74,long=.30,nosew=.78,bridge=.25,nose=.20,eyez=.84,apart=-.12,lipx=.86,lipz=.9),
 dict(long=1.65,nose=.95,nosew=.90,bridge=.20,jaw=-.15,wide=.95,hollow=.20,tilt=-.14,apart=-.10,lipx=.95,chinw=1.05),
 dict(wide=1.035,full=.70,jaw=-.10,mid=.45,chinw=1.12,long=.10,nosew=1.30,bridge=-.28,bw=1.15,lipz=1.30,lipx=1.02,corner=.12,apart=.12),
 dict(eyes=1.06,full=1.0,cheek=-.25,jaw=-.45,neck=1.15,chinw=.86,chin=-.15,long=-.70,nosew=.96,nose=-.22,bridge=-.22,upturn=.10,lipx=.88,lipz=1.25,brow=-.45,apart=.05),
 dict(bridge=.90,nose=.60,hook=-.42,nosew=.86,tilt=.38,eyez=.86,cheek=.60,hollow=.50,jaw=-.10,chin=.60,chinw=.86,long=.30,brow=.40,lipz=.82)],
'female':[{},
 dict(jowl=.25,long=.45,hollow=.30,cheek=.15,nosew=1.16,bulb=1.1,nose=.30,bridge=.20,eyez=.86,tilt=-.16,hood=.15,lipz=.80,corner=-.16,jaw=.15),
 dict(jaw=.95,jawz=-.30,chinw=1.48,chin=.25,long=-.15,wide=1.025,nosew=1.12,lipx=1.15,lipz=.92,eyez=.95),
 dict(wide=.96,cheek=.28,hollow=.10,jaw=-.35,chinw=.82,long=.20,nosew=.80,bridge=.15,eyez=.92,tilt=.18,lipx=.94),
 dict(long=1.35,nose=.75,nosew=.92,bridge=.15,wide=.96,jaw=-.10,tilt=-.10,lipx=.96,lipz=.9,chinw=1.05),
 dict(wide=1.03,full=.42,cheek=.15,jaw=.05,chinw=1.08,nosew=1.28,bridge=-.25,bw=1.1,lipz=1.18,lipx=1.02,apart=.12),
 dict(eyes=1.05,full=.60,jaw=-.10,chinw=.90,long=-.55,nose=-.18,bridge=-.18,upturn=.08,nosew=.98,lipx=.92,lipz=1.12,apart=.05),
 dict(bridge=.62,nose=.42,hook=-.28,nosew=.90,tilt=.38,cheek=.48,hollow=.28,chin=.35,chinw=.90,long=.15,lipz=.92,eyez=.95)]}
# the brows as drawn (x, z on the plain head) and their thickness
BROW={'male':[None,
 ([(1.15,167.55),(3.3,167.7),(5.6,167.65),(7.3,166.4)],1.35),([(1.6,167.85),(3.4,168.05),(5.6,167.95),(7.0,167.1)],1.12),
 ([(1.6,167.55),(3.6,168.2),(5.4,168.35),(7.2,166.9)],.72),([(1.5,167.95),(3.4,168.45),(5.4,168.25),(7.2,166.9)],.85),
 ([(1.8,168.2),(3.5,168.6),(5.3,168.3),(6.9,167.1)],.98),([(1.95,168.65),(3.6,168.95),(5.3,168.6),(6.7,167.5)],.78),
 ([(1.3,167.5),(3.4,167.95),(5.8,168.25),(7.4,167.3)],1.0)],
'female':[None,
 ([(1.5,168.35),(3.4,168.55),(5.5,168.3),(7.1,167.1)],1.15),([(1.6,168.3),(3.4,168.55),(5.7,168.6),(7.2,167.7)],1.18),
 ([(1.75,168.5),(3.7,169.05),(5.4,168.95),(7.1,167.4)],.72),([(1.6,168.5),(3.5,169.05),(5.4,168.8),(7.1,167.3)],.85),
 ([(1.7,168.5),(3.5,169.0),(5.4,168.9),(7.0,167.7)],1.12),([(2.0,168.7),(3.6,169.0),(5.2,168.9),(6.6,168.1)],.85),
 ([(1.55,168.45),(3.5,168.9),(5.8,169.0),(7.3,167.9)],.95)]}
# age: lines and bags. freckles. blush, lip: stronger or weaker than the plain face. iris: size of the coloured part. shade: under the cheekbone
LOOK={'male':[{},dict(age=1.,iris=.94,lip=.8),dict(shade=.03),dict(age=.12,shade=.07,iris=.95,lip=.85),dict(age=.10),dict(lip=1.15,blush=.8),dict(freckles=.7,blush=1.4),dict(age=.12,shade=.07,iris=.96)],
'female':[{},dict(age=.75,lip=.7,iris=.95,blush=.7),dict(blush=.8),dict(shade=.03,iris=.97,blush=.6),dict(blush=.7,lip=.85),dict(blush=.8),dict(freckles=.7,blush=1.25,lip=.8),dict(shade=.04,blush=.7)]}
EYES={'male':.93,'female':.90}     # all eyes a little smaller than on the first head (owner, 2026-12-26)
def shape(P,sex,i,K):
    f=FACES[sex][i]; P=np.array(P,float)
    s=np.where(P[:,0]<0,-1.,1.); q=P.copy(); q[:,0]=np.abs(q[:,0]); d=np.zeros_like(q); M=sex=='male'; ex,ez=K['eye']; mz,mw=K['mouth']; nx,ny,nz=K['nose']['tip']; cx,cy,cz=K['chin'][0]; dy=0. if M else -.9
    def push(c,r,k=(1,1,1),m=(0,0,0)):
        e=(q-c)/np.array(r,float); w=np.exp(-((e*e).sum(1))**1.5)[:,None]; d[:]+=w*((q-c)*(np.array(k)-1)+np.array(m,float))
    g=f.get; jx=6.2 if M else 5.4
    if g('jaw') or g('jawz'): push((jx,-1.5+dy,158.),(3.0,5.5,3.4),m=(g('jaw',0.),0,g('jawz',0.)))
    if g('jowl'): push((jx-1.2,-5.+dy,155.9),(2.8,3.6,2.3),m=(.8*g('jowl'),-.35*g('jowl'),-.5*g('jowl')))
    if g('mid'): push((4.5 if M else 3.9,-5.4+dy,155.4),(2.5,3.4,2.0),m=(g('mid'),-.25*g('mid'),0))
    if g('neck'): push((6.4,2.6,154.8),(3.4,6.,5.2),m=(-g('neck'),0,0))
    if g('cheek'): push((6.4,-4.8+dy,162.6),(2.5,3.6,2.0),m=(g('cheek'),-.55*g('cheek'),0))
    if g('hollow'): push((5.2 if M else 4.9,-6.+dy,159.6),(2.2,3.0,1.9),m=(-.7*g('hollow'),.8*g('hollow'),0))
    if g('full'): push((5.3 if M else 4.8,-5.6+dy,159.4),(3.2,4.0,3.0),m=(.75*g('full'),-.55*g('full'),0))
    push((0,cy,cz),(3.4,2.8,2.0),k=(g('chinw',1.),1,1),m=(0,-g('chin',0.),0))
    push((0,ny+.7,nz+.1),(2.1,2.8,1.8),k=(g('nosew',1.),1,1),m=(0,0,-g('nose',0.)))
    if g('bulb'): push((0,ny+.5,nz),(1.5,1.6,1.2),k=(g('bulb'),g('bulb'),g('bulb')))
    if g('bridge') or g('bw'): push((0,ny+1.,nz+2.3),(1.4,2.4,1.7),k=(g('bw',1.),1,1),m=(0,-g('bridge',0.),0))
    if g('hook') or g('upturn'): push((0,ny,nz),(1.3,1.5,1.1),m=(0,0,g('hook',0.)+g('upturn',0.)))
    push((0,-9.+dy,mz),(3.5,2.4,1.45),k=(g('lipx',1.),1,g('lipz',1.)))
    if g('corner'): push((mw,-7.8+dy,mz),(1.3,2.2,1.),m=(0,0,g('corner')))
    a=g('eyes',1.)*EYES[sex]; push((ex,-7.+dy,ez),(2.9,3.2,2.0),k=(a*g('eyex',1.),1,a*g('eyez',1.)),m=(g('apart',0.),0,0))
    if g('tilt'): push((ex+1.9,-6.3+dy,ez+.2),(1.6,2.6,1.5),m=(0,0,g('tilt'))); push((ex-1.9,-7.3+dy,ez),(1.1,2.4,1.2),m=(0,0,-.35*g('tilt')))
    if g('hood'): push((ex+.5,-7.3+dy,ez+1.75),(2.4,2.6,1.0),m=(0,-.5*g('hood'),-g('hood')))
    if g('brow'): push((3.,-8.+dy,168.),(4.2,2.4,1.25),m=(0,-g('brow'),0))
    fr=ss(4.,-2.,q[:,1])
    if g('long'): d[:,2]-=g('long')*ss(164.5,156.5,q[:,2])*ss(149.,153.5,q[:,2])*fr
    if g('wide'): d[:,0]+=q[:,0]*(g('wide')-1)*ss(149.5,154.,q[:,2])*ss(172.,167.,q[:,2])*ss(7.,1.,q[:,1])
    d*=(ss(148.,151.5,q[:,2])*ss(172.5,169.5,q[:,2]))[:,None]; d[:,0]=np.where(d[:,0]<0,d[:,0]*ss(0,1.,q[:,0]),d[:,0]); q+=d; q[:,0]=np.where(np.abs(P[:,0])<1e-6,0,np.maximum(q[:,0],0)); q[:,0]*=s; return q
def turned(P,N,w,h=.02):
    """normals after the points are moved by w"""
    J=np.stack([(w(P+h*e)-w(P-h*e))/(2*h) for e in np.eye(3)],2); n=np.linalg.solve(np.swapaxes(J,1,2),N[...,None])[...,0]; return n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-9)
def masked(P,sex,short,skip):
    """for closed and masked headgear, which was made round the game's first heads: whatever stands out further than they did draws in"""
    import bpy; from scipy.spatial import cKDTree
    old=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'/tmp/people_old/head_{sex}_0.glb'); new=[o for o in bpy.data.objects if o not in old]; S,N=[],[]
    for o in new:
        if o.type=='MESH' and o.name.startswith('head'):
            v=np.array([o.matrix_world@x.co for x in o.data.vertices])*100; o.data.calc_loop_triangles(); t=np.array([x.vertices[:] for x in o.data.loop_triangles]); a=v[t]; n=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]); r=np.random.default_rng(2).dirichlet([1,1,1],(len(t),10)); S.append((a[:,None]*r[...,None]).sum(2).reshape(-1,3)); N.append(np.repeat(n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-9),10,0))
    for o in new: bpy.data.objects.remove(o)
    S,N=np.concatenate(S),np.concatenate(N); Q=P-np.array([0,0,1.])*(short*ss(147.3,154.,P[:,2]))[:,None]; d,i=cKDTree(S).query(Q,12); n=N[i].mean(1); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9; out=((Q[:,None]-S[i])*N[i]).sum(2).mean(1)
    k=np.clip(out+.4,0,4.)*ss(164.6,163.2,Q[:,2])*ss(143.,147.,Q[:,2])*ss(3.,-1.,Q[:,1]); return -n*k[:,None]
