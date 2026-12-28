"""Makes the hard pieces of the armour models stiff: a plate keeps its shape and rides on the body, where before it
stretched with the joint under it. Run it after any build_*.py, on the files that were built (running it twice does no harm):
  python3 assets/characters/authoring/stiff_plates.py assets/characters/emberforged/*.glb
Needs only numpy. Every separate hard piece gets one bone. A piece that sits on a joint (a shoulder, a knee, a hip plate) gets a bone
of its own that turns part of the way with the joint; its name says which joint and how far, and scripts/plate_bones.gd
moves it in the game. Cloth, fur, mail and trims sewn on cloth still bend.
It also writes each point's place on the standing figure (UV3, and UV4.x) and a random number per piece (UV4.y), by which
pt_armor.gdshader paints the surface, so the painting doesn't swim when the wearer moves.
The clothes of the people of the world (townsfolk/, uniforms/) get 1 added to that number for a visible weave, or 2 for work that
also soils and wears them. Their things hang on loose cloth, so those keep bending with it: townsfolk/ is painted only, and on
uniforms/ nothing on the skirts is made stiff."""
import json,os,struct,sys
import numpy as np
HERE=os.path.dirname(os.path.abspath(__file__)); UV=json.load(open(HERE+'/militia_uv.json')); NAMES=list(UV); SPOTS=np.array([[UV[k][0],1-UV[k][1]] for k in NAMES])   # glTF counts v from the top
TYPES={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}; WIDTH={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
JOINTS=[('Shoulder','Arm','Shoulder'),('Arm','ForeArm','Elbow'),('ForeArm','Hand','Wrist'),('Hips','UpLeg','Hip'),('UpLeg','Leg','Knee'),('Leg','Foot','Ankle'),('Foot','Toe','Toe')]
ROBES=('arcanist_','skullshaman')   # their metal colours are mostly thread on cloth
TIDY=('clergy','steward','innkeeper','offering','garrison','trader','kitchen','prisoner')   # townsfolk whose clothes stay clean (the prisoner is a ghost)
def wear(path):
    """0 armour, 1 woven, 2 woven and worn by work"""
    if 'uniforms/' in path: return 1
    return 0 if 'townsfolk/' not in path else 1 if os.path.basename(path).startswith(TIDY) else 2
def joints():
    """(bone above, bone below) -> the name of the joint between them"""
    r={}
    for s in('Left','Right'):
        for a,b,n in JOINTS: r[('PT_Hips' if a=='Hips' else f'PT_{s}{a}',f'PT_{s}{b}')]=f'{s[0]}{n}'
    return r
JOINT=joints()
def read(path):
    b=open(path,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); raw=b[28+n:]; out=[]
    for a in j['accessors']:
        v=j['bufferViews'][a['bufferView']]; d=np.dtype(TYPES[a['componentType']]); c=WIDTH[a['type']]; out.append(np.frombuffer(raw,d,a['count']*c,v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,c))
    return j,out
def save(path,j,data):
    """data: one (array, glTF type, normalized, target) per accessor"""
    raw=b''; j['accessors']=[]; j['bufferViews']=[]; kind={np.dtype(v):k for k,v in TYPES.items()}
    for x,t,norm,target in data:
        raw+=b'\0'*(-len(raw)%4); v={'buffer':0,'byteOffset':len(raw),'byteLength':x.nbytes}
        if target: v['target']=target
        a={'bufferView':len(j['bufferViews']),'componentType':kind[x.dtype],'count':len(x),'type':t}
        if norm: a['normalized']=True
        if t=='VEC3': a['min']=x.min(0).tolist(); a['max']=x.max(0).tolist()
        j['bufferViews'].append(v); j['accessors'].append(a); raw+=x.tobytes()
    raw+=b'\0'*(-len(raw)%4); j['buffers']=[{'byteLength':len(raw)}]; head=json.dumps(j,separators=(',',':')).encode(); head+=b' '*(-len(head)%4)
    open(path,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(head)+len(raw))+struct.pack('<I4s',len(head),b'JSON')+head+struct.pack('<I4s',len(raw),b'BIN\0')+raw)
def pieces(P,I):
    """the number of the separate piece each point belongs to"""
    w=np.unique(np.round(P,5),axis=0,return_inverse=True)[1].ravel(); up=np.arange(w.max()+1); e=np.concatenate([w[I[:,:2]],w[I[:,1:]]])
    while True:   # the smallest number spreads through each piece
        old=up.copy(); m=np.minimum(up[e[:,0]],up[e[:,1]]); np.minimum.at(up,e[:,0],m); np.minimum.at(up,e[:,1],m); up=up[up]
        if (old==up).all(): return np.unique(up[w],return_inverse=True)[1].ravel()
def seat(mean,most):
    """where a stiff piece with these average (and highest) weights rides: a bone, or (bone above, bone below, how far in tenths)"""
    top=max(mean,key=mean.get); best=None
    for (a,b) in JOINT:
        s=mean.get(a,0)+mean.get(b,0)
        if top in(a,b) and min(mean.get(a,0),mean.get(b,0))>0 and (best is None or s>best[0]): best=(s,a,b,most.get(b,0) if a=='PT_Hips' else mean.get(b,0)/s)   # a hip plate swings as its lower edge did, or the thigh comes through
    if best is None or best[0]<.6: return None
    k=round(best[3]*10); return best[1] if k<=1 else best[2] if k>=9 else (best[1],best[2],k)
def stiffen(path):
    j,acc=read(path); pr=j['meshes'][0]['primitives'][0]; at=pr['attributes']; sk=j['skins'][0]; bones=[j['nodes'][i]['name'] for i in sk['joints']]
    P=acc[at['POSITION']]; I=acc[pr['indices']].reshape(-1,3).astype(int); W=np.array(acc[at['WEIGHTS_0']],float); B=np.array(acc[at['JOINTS_0']],np.uint16); U=acc[at['TEXCOORD_0']]; U2=acc[at['TEXCOORD_1']] if 'TEXCOORD_1' in at else None
    ibm=list(acc[sk['inverseBindMatrices']]); isl=pieces(P,I); part=np.argmin(((U[:,None]-SPOTS)**2).sum(2),1); n=isl.max()+1; robe=any(r in path for r in ROBES); painted='townsfolk/' in path; uniform='uniforms/' in path; done=0
    full=np.zeros((len(P),len(bones))); np.add.at(full,(np.arange(len(P))[:,None],B),W); order=np.argsort(isl,kind='stable'); cuts=np.searchsorted(isl[order],np.arange(n+1)); new={}
    for q in range(0 if painted else n):
        ix=order[cuts[q]:cuts[q+1]]; f=full[ix]; size=np.linalg.norm(np.ptp(P[ix],axis=0)); swing=np.ptp(f,axis=0).max(); hard=NAMES[np.bincount(part[ix],minlength=len(NAMES)).argmax()].startswith('metal')
        if U2 is not None and (U2[ix,0]>9).mean()>.5: hard=False   # mail and quilting
        if not(swing<.02 or size<.07 or (hard and not robe and size<.5)): continue
        m=f.mean(0); mean={bones[i]:m[i] for i in np.nonzero(m>.004)[0]}
        if len(mean)<2 and swing<.02: continue
        if uniform and P[ix,1].mean()>.62 and mean.get('PT_LeftUpLeg',0)+mean.get('PT_RightUpLeg',0)>.02: continue   # on the skirts
        to=seat(mean,{bones[i]:f[:,i].max() for i in np.nonzero(m>.004)[0]})
        if to is None:   # round the spine or the neck: one steady mix, which hardly shrinks there
            i=np.argsort(-m)[:4]; w=m[i]/m[i].sum(); B[ix]=i; W[ix]=w; done+=1; continue
        if isinstance(to,tuple):
            name=f'PT_Plate{JOINT[to[:2]]}{to[2]}'
            if name not in bones:
                below=bones.index(to[1]); up=next(x for x in j['nodes'] if x.get('name')==to[0]); node={k:v for k,v in j['nodes'][sk['joints'][below]].items() if k in('translation','rotation','scale')}; node['name']=name
                j['nodes'].append(node); up.setdefault('children',[]).append(len(j['nodes'])-1); sk['joints'].append(len(j['nodes'])-1); bones.append(name); ibm.append(ibm[below])
            to=name
        B[ix]=0; W[ix]=0; B[ix,0]=bones.index(to); W[ix,0]=1; done+=1; new[to]=new.get(to,0)+1
    rnd=np.random.RandomState(7).rand(n).astype('<f4')*(.98 if wear(path) else 1)+np.float32(wear(path)); data=[]; norm=[a.get('normalized',False) for a in j['accessors']]; kinds=[a['type'] for a in j['accessors']]
    def put(x,t,no=False,target=34962): data.append((x,t,no,target)); return len(data)-1
    A={}
    for k in('POSITION','NORMAL','TEXCOORD_0','TEXCOORD_1','COLOR_0'):
        if k in at: A[k]=put(np.array(acc[at[k]]),kinds[at[k]],norm[at[k]])
    if 'TEXCOORD_1' in A: A['TEXCOORD_2']=put(np.array(P[:,:2],'<f4'),'VEC2'); A['TEXCOORD_3']=put(np.stack([P[:,2],rnd[isl]],1).astype('<f4'),'VEC2')
    A['JOINTS_0']=put(B.astype('u1'),'VEC4'); A['WEIGHTS_0']=put(W.astype('<f4'),'VEC4'); pr['attributes']=A
    pr['indices']=put(np.array(acc[pr['indices']]),'SCALAR',False,34963); sk['inverseBindMatrices']=put(np.array(ibm,'<f4'),'MAT4',False,None); save(path,j,data)
    print(os.path.basename(path),f'{done} of {n} pieces stiff',{k:v for k,v in new.items() if 'Plate' in k},flush=True)
if __name__=='__main__':
    for f in sys.argv[1:]: stiffen(f)
