"""Fits the Militia armour (militia_armor.blend) onto Polytope's male and female armour rigs and
writes one skinned .glb per slot. Run it again after editing the .blend (needs `pip install bpy`):
  mkdir /tmp/parts
  godot --headless --path . --script res://assets/characters/authoring/export_rig_parts.gd -- /tmp/parts
  python3 assets/characters/authoring/fit_militia.py assets/characters/authoring/militia_armor.blend \\
      /tmp/parts assets/characters/authoring/militia_uv.json assets/characters/militia
militia_uv.json names one plain spot on Polytope's texture per colour channel, so item colours work."""
import bpy,sys,json,os,math
import numpy as np
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
BLEND,PT,UVF,OUT=sys.argv[1:5]
UV=json.load(open(UVF))
MAT={'Militia Faded Blue Cloth':'cloth2','Militia Blue Neck Edging':'cloth1','Militia Blue Fold Detail':'cloth1','Militia Beige Undershirt':'cloth3','Militia Brown Leather':'leather1','Militia Dark Leather':'leather2','Militia Brown Trouser Cloth':'leather3','Militia Dull Steel':'metal2','Dull Gray Steel':'metal2'}
def run(sex):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(BLEND) as(s,d): d.objects=[n for n in s.objects if n.startswith('Militia') or n=='Medieval Steel Helmet']
    src={}
    for o in d.objects:
        bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    for o in d.objects:
        o.data.transform(o.matrix_world); o.matrix_world=Matrix.Identity(4); src[o.name]=o
    base={}; rig=None
    for p in['cloth_00_body','cloth_00_legs','cloth_00_boots','cloth_00_gauntlets','head_01']:
        a=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{PT}/{sex}_{p}.glb'); bpy.context.view_layer.update()
        for o in[o for o in bpy.data.objects if o not in a]:
            if o.type=='MESH' and len(o.vertex_groups):
                me=o.data; co=[o.matrix_world@v.co for v in me.vertices]
                kd=KDTree(len(co));[kd.insert(c,i) for i,c in enumerate(co)];kd.balance()
                names=[g.name for g in o.vertex_groups]
                W=[{names[g.group]:g.weight for g in v.groups if g.weight>.001} for v in me.vertices]
                base[p]=dict(co=np.array(co),kd=kd,W=W,bvh=BVHTree.FromPolygons(co,[tuple(q.vertices) for q in me.polygons]),ob=o)
            elif o.type=='ARMATURE' and rig is None: rig=o
    J={b.name:np.array(rig.matrix_world@b.head_local) for b in rig.data.bones}
    def P(n): return np.array([v.co for v in src[n].data.vertices])
    def put(n,p):
        for v,c in zip(src[n].data.vertices,p): v.co=c
    def near(part,c,k=4):
        r={}
        for _,i,dist in base[part]['kd'].find_n(Vector(c),k):
            w=1/(dist+.004)
            for b,x in base[part]['W'][i].items(): r[b]=r.get(b,0)+w*x
        r=dict(sorted(r.items(),key=lambda t:-t[1])[:4]); s=sum(r.values()); return{b:x/s for b,x in r.items()}
    def weigh(n,W):
        o=src[n]
        for i,w in enumerate(W):
            for b,x in w.items(): (o.vertex_groups.get(b) or o.vertex_groups.new(name=b)).add([i],x,'REPLACE')
    def rigid(n,part=None,w=None):
        if w is None:
            tot={}
            for c in P(n):
                for b,x in near(part,c).items(): tot[b]=tot.get(b,0)+x
            tot=dict(sorted(tot.items(),key=lambda t:-t[1])[:4]);s=sum(tot.values());w={b:x/s for b,x in tot.items()}
        weigh(n,[w]*len(src[n].data.vertices))
    def soft(n,part): weigh(n,[near(part,c) for c in P(n)])
    def islands(n):
        me=src[n].data; par=list(range(len(me.vertices)))
        def f(i):
            while par[i]!=i: par[i]=par[par[i]]; i=par[i]
            return i
        for e in me.edges: par[f(e.vertices[0])]=f(e.vertices[1])
        g={}
        for i in range(len(par)): g.setdefault(f(i),[]).append(i)
        return list(g.values())
    # --- torso
    B=base['cloth_00_body']
    def cy(z):
        z=max(min(z,1.46),.76); o=[]
        for s in(1,-1):
            h=B['bvh'].ray_cast(Vector((.02,.03+s*.6,z)),Vector((0,-s,0)))[0]
            if h: o.append(h.y)
        return sum(o)/len(o) if len(o)==2 else .04
    zs=np.linspace(.7,1.5,33); cys=np.array([cy(z) for z in zs]); cys=np.convolve(np.pad(cys,2,'edge'),np.ones(5)/5,'valid')
    neck=J['PT_Head'][1]
    zscale=lambda z: z if z<1.3 else 1.3+(z-1.3)*.86
    def torso(n,margin,cap=.215):
        q=P(n); out=[]
        for x,y,z in q:
            nz=zscale(z); c=np.interp(nz,zs,cys)
            if nz>1.46: c=c+(neck-c)*min((nz-1.46)/.07,1)
            d=np.array([x,y]); r=np.linalg.norm(d); u=d/max(r,1e-6)
            far=None
            if nz<1.5:
                h=B['bvh'].ray_cast(Vector((u[0]*.6,c+u[1]*.6,nz)),Vector((-u[0],-u[1],0)))[0]
                if h: far=np.hypot(h.x,h.y-c)
            # the back stays flat so a cape can hang over it (the shirt inside is tucked in anyway)
            back=np.clip((u[1]-.35)/.3,0,1); mg=margin-.022*back
            if far is not None: r=(1-back)*r+back*min(r,far+mg)
            if far is not None: r=max(r,min(far+mg,cap if abs(u[0])>.7 else 9))
            out.append((u[0]*r,c+u[1]*r,nz))
        put(n,out)
    torso('Militia_Chest',.012); soft('Militia_Chest','cloth_00_body')
    torso('Militia_Leather_Straps',.022,.225); soft('Militia_Leather_Straps','cloth_00_body')
    ref={n:P(n).mean(0) for n in('Militia_Belt_Buckle','Militia_Belt_Strap_L','Militia_Belt_Strap_R','Militia_Pouch')}
    torso('Militia_Belt',.024); soft('Militia_Belt','cloth_00_body')
    belt=P('Militia_Belt')
    def shift(n,out):
        c=ref[n]; dirn=np.array([c[0],c[1]]);dirn/=np.linalg.norm(dirn); cc=np.interp(.965,zs,cys)
        rb=max(np.hypot(p[0],p[1]-cc) for p in belt if np.dot([p[0],p[1]-cc],dirn)>.9*np.hypot(p[0],p[1]-cc))
        q=P(n); inner=min(np.dot(p[:2],dirn) for p in q); put(n,q+np.array([dirn[0]*(rb+out-inner),cc+dirn[1]*(rb+out-inner),0])); rigid(n,'cloth_00_body')
    shift('Militia_Belt_Buckle',-.004);shift('Militia_Belt_Strap_L',-.002);shift('Militia_Belt_Strap_R',-.002);shift('Militia_Pouch',-.004)
    # --- arms: Nick's arms hang at 45 degrees, the rig's bind pose is a T
    for s,S in((1,'Left'),(-1,'Right')):
        side='R' if s>0 else 'L'   # the sculpt's R pieces sit on +x, which is the rig's left
        A,F,H=(J[f'PT_{S}{k}'] for k in('Arm','ForeArm','Hand'))
        n=f'Militia_Shoulder_{side}'; q=P(n)-np.array([s*.19,0,1.5]); q=q*np.array([.95,.95,.95])+A+np.array([s*.0,-.002,.055])
        R=np.array(Matrix.Rotation(math.radians(38)*s,3,'Y')); M=.45*np.eye(3)+.55*R
        put(n,(q-A)@np.linalg.inv(M).T+A); rigid(n,w={f'PT_{S}Shoulder':.45,f'PT_{S}Arm':.55})
        Se,Sw=np.array([s*.42,0,1.34]),np.array([s*.565,0,1.15])
        def seg(p,o,ax,to,tx,ls,rs):
            ax=ax/np.linalg.norm(ax); tx=tx/np.linalg.norm(tx); y=np.array([0,1,0.]); nz=np.cross(ax,y); ty=y-tx*tx[1]; ty/=np.linalg.norm(ty); tz=np.cross(tx,ty); d=p-o
            return to+np.outer(d@ax,tx)*ls+(np.outer(d@y,ty)+np.outer(d@nz,tz))*rs
        L=np.linalg.norm(H-F); n=f'Militia_Bracer_{side}'
        q=P(n); q=seg(q,Se,Sw-Se,F,H-F,L/np.linalg.norm(Sw-Se)*.92,.98)
        # centre on the forearm itself
        fa=B['co'];fa=fa[(fa[:,0]*s>abs(F[0])+.02)&(fa[:,0]*s<abs(H[0])-.03)]
        mid=(fa.min(0)+fa.max(0))/2; q[:,1]+=mid[1]-(q[:,1].min()+q[:,1].max())/2*.5-np.median(q[:,1])*.5; q[:,2]+=mid[2]-(q[:,2].min()+q[:,2].max())/2
        put(n,q); rigid(n,w={f'PT_{S}ForeArm':1.})
        n=f'Militia_Glove_{side}'; G=base['cloth_00_gauntlets']['co']; G=G[G[:,0]*s>abs(H[0])-.035]
        q=seg(P(n),Sw,np.array([s*.706,0,-.706]),H,np.array([s*1.,0,0]),1,1)
        lo,hi,gl,gh=q.min(0),q.max(0),G.min(0)-.004,G.max(0)+.004; put(n,gl+(q-lo)/(hi-lo)*(gh-gl)); soft(n,'cloth_00_gauntlets')
        # --- legs
        LG=base['cloth_00_legs']; lz=np.linspace(.18,.92,20); C=[]
        for z in lz:
            m=LG['co'][(abs(LG['co'][:,2]-z)<.045)&(LG['co'][:,0]*s>-.001)]; a,b=m.min(0),m.max(0); C.append([(a[0]+b[0])/2,(a[1]+b[1])/2,(b[0]-a[0])/2,(b[1]-a[1])/2])
        C=np.array(C); k=np.ones(3)/3; C=np.stack([np.convolve(np.pad(C[:,i],1,'edge'),k,'valid') for i in range(4)],1)
        def leg(q,extra,dz=0):
            out=[]
            for x,y,z in q:
                nz=z+dz; cx,cyy,rx,ry=[np.interp(nz,lz,C[:,i]) for i in range(4)]
                d=np.array([x-s*.125,y+.02]); t=d/np.array([.115,.09]); r=np.linalg.norm(t)
                RX=max(min(.115*.72,abs(cx)-.002),rx+.008)+extra; RY=max(.09*.85,ry+.010)+extra
                out.append((cx+t[0]*RX,cyy+t[1]*RY,nz))
            return np.array(out)
        n='Militia_Legs'; q=P(n); m=q[:,0]*s>0; q[m]=leg(q[m],0); put(n,q)
        n=f'Militia_Knee_{side}'; put(n,leg(P(n),.006,J[f'PT_{S}Leg'][2]-.455)); rigid(n,'cloth_00_legs')
        n=f'Militia_Boot_{side}'; q=P(n); K=base['cloth_00_boots']['co']; K=K[K[:,0]*s>0]; lo,hi=q.min(0),q.max(0); gl,gh=K.min(0)-.006,K.max(0)+.006; gl[2]=0; put(n,gl+(q-lo)/(hi-lo)*(gh-gl)); soft(n,'cloth_00_boots')
    soft('Militia_Legs','cloth_00_legs')
    n='Medieval Steel Helmet'; hd=base['head_01']['co']; q=P(n); cr=hd[hd[:,2]>hd[:,2].max()-.09]; kx,ky=1.1,1.3; print('OK helm',kx,ky); put(n,q*np.array([kx,ky,1.15])+np.array([0,(cr[:,1].min()+cr[:,1].max())/2,hd[:,2].max()+.04-q[:,2].max()*1.15])); rigid(n,w={'PT_Head':1.})
    # --- open shells need both sides, since the game's armour shader hides back faces
    import bmesh
    for n,o in src.items():
        bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
        if not any(k in n for k in('Glove','Boot','Pouch','Buckle')):
            g=bmesh.ops.duplicate(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:]); bmesh.ops.reverse_faces(bm,faces=[f for f in g['geom'] if isinstance(f,bmesh.types.BMFace)])
        bm.to_mesh(o.data); bm.free()
    # --- colours: every face sits on one plain spot of Polytope's colour sheet, so item colours apply
    for o in src.values():
        me=o.data; uv=me.uv_layers.new(name='UVMap')
        for p in me.polygons:
            u=UV[MAT[me.materials[p.material_index].name]]
            for l in p.loop_indices: uv.data[l].uv=u
        me.materials.clear()
    # --- the shirt and trousers underneath: Polytope's cloth pieces, tucked in wherever they are covered
    def under(part,name,recolour,tuck):
        o=base[part]['ob']; mw=o.matrix_world.copy(); o.parent=None; o.data.transform(mw); o.matrix_world=Matrix.Identity(4)
        for m in list(o.modifiers): o.modifiers.remove(m)
        for v in o.data.vertices: v.co=Vector(tuck(np.array(v.co)))
        l=o.data.uv_layers[0]; l.name='UVMap'
        for x in list(o.data.uv_layers)[1:]: o.data.uv_layers.remove(x)
        if recolour:
            for d in l.data: d.uv=UV[recolour]
        o.data.materials.clear(); o.name=name; src[name]=o
        for a in list(o.data.color_attributes): o.data.color_attributes.remove(a)
    def shirt(p):
        x,y,z=p
        if z<.985 or z>1.55 or abs(x)>.2: return p
        c=np.interp(z,zs,cys); k=np.clip((z-.985)/.03,0,1)*np.clip((.2-abs(x))/.02,0,1); r=np.hypot(x,y-c); t=1-min(.06/max(r,.05),.55)*k
        return np.array([x*t,c+(y-c)*t,z])
    under('cloth_00_body','Militia_Shirt',None,shirt)
    under('cloth_00_legs','Militia_Hose','leather3',lambda p:p)
    SL={'body':['Militia_Shirt','Militia_Chest','Militia_Leather_Straps','Militia_Belt','Militia_Belt_Buckle','Militia_Belt_Strap_L','Militia_Belt_Strap_R','Militia_Pouch'],'shoulders':['Militia_Shoulder_L','Militia_Shoulder_R'],'bracers':['Militia_Bracer_L','Militia_Bracer_R'],'gloves':['Militia_Glove_L','Militia_Glove_R'],'legs':['Militia_Hose','Militia_Legs','Militia_Knee_L','Militia_Knee_R'],'boots':['Militia_Boot_L','Militia_Boot_R'],'helmet':['Medieval Steel Helmet']}
    for sl,ns in SL.items():
        bpy.ops.object.select_all(action='DESELECT')
        for n in ns: src[n].select_set(True)
        bpy.context.view_layer.objects.active=src[ns[0]]
        if len(ns)>1: bpy.ops.object.join()
        o=src[ns[0]]; o.name=f'Militia_{sl}'; o.data.name=o.name
        for g in rig.data.bones:
            if g.name not in o.vertex_groups: pass
        o.parent=rig; o.matrix_parent_inverse=rig.matrix_world.inverted(); m=o.modifiers.new('Armature','ARMATURE'); m.object=rig
        rig.select_set(True)
        bpy.ops.export_scene.gltf(filepath=f'{OUT}/militia_{sex.lower()}_{sl}.glb',export_format='GLB',use_selection=True,export_animations=False,export_materials='NONE',export_yup=True)
        print('OK',sex,sl,len(o.data.vertices))
for s in('Male','Female'): run(s)
