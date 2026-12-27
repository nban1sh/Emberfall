"""OUT OF DATE: ../people now comes from new_people/ (see its README). Running this into ../people puts the previous people back.
Builds the people: heads, hair, beards, bare bodies and the sheets they are painted from.
Needs `pip install bpy numpy pillow`. From this folder:
  python3 build_people.py ../people            everything (about four minutes; the jobs can run side by side)
  python3 build_people.py ../people heads male      one job: heads | hair | beards | body | marks, then male or female
Shapes come from the rounded pack parts in ../polytope/smooth, so skeleton, armour and grips all still fit.
The numbers of faces, hairstyles, beards, tattoos and scars are saved with characters: add at the end, never reorder."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from people_hair import *
from PIL import Image
FACES={'male':[   # 0 steady 1 veteran 2 square 3 lean 4 long 5 broad 6 young 7 hawk
 {},dict(hollow=.12,brow=.10,socket=.12,nosew=.08,smile=-.10,long=.25),dict(jaw=.30,wide=.05,chin=.22,brow=.08),dict(wide=-.07,hollow=.14,cheek=.10,chin=-.05,jaw=-.25),
 dict(long=.75,nose=.35,wide=-.05,nosew=-.06,jaw=-.10),dict(cheek=.14,wide=.045,nosew=.22,wing=.12,lips=.28,bridge=-.12,hollow=-.10),dict(eyes=.10,hollow=-.10,jaw=-.32,brow=-.22,chin=-.12,wide=-.03,lips=.10,long=-.2),dict(bridge=.22,tip=.12,nose=.25,wide=-.06,tilt=.10,brow=.10,cheek=.12,mouth=-.05)],
 'female':[{},dict(hollow=.08,brow=.08,cheek=.08,long=.25,smile=-.06),dict(jaw=.32,wide=.05,chin=.14),dict(wide=-.06,hollow=.10,cheek=.10),
 dict(long=.60,nose=.25,nosew=-.06),dict(cheek=.14,wide=.05,nosew=.24,wing=.10,lips=.26,hollow=-.06),dict(eyes=.11,hollow=-.06,wide=-.04,long=-.25,lips=.12,nose=-.15,smile=.08),dict(bridge=.20,tip=.10,nose=.20,tilt=.13,wide=-.05,cheek=.14,brow=.08)]}
HAIR=range(1,13); BEARDS=['full','goatee',None,'moustache','short','long','braided','chops']   # 1.. ; 3 is stubble, painted by the shader
def write(o,arm,path,colour=False):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); arm.select_set(True); arm.matrix_world.identity(); o.parent=arm; o.matrix_world.identity(); o.modifiers.clear(); m=o.modifiers.new('Armature','ARMATURE'); m.object=arm; o.data.materials.clear()
    bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',use_selection=True,export_animations=False,export_materials='NONE',export_yup=True,export_vertex_color='ACTIVE' if colour else 'NONE')
    print('OK',os.path.basename(path),sum(len(p.vertices)-2 for p in o.data.polygons),flush=True)
def sheet(a,path): Image.fromarray((np.clip(a[::-1],0,1)*255+.5).astype(np.uint8),'RGBA').save(path)
def ready(sex): o,arm,bm=load(sex); refine(bm,L[sex]); return o,arm,bm
def heads(out,sex):
    o,arm,bm=ready(sex); P0=co(bm); sculpt(bm,sex); F=tris(bm); flat=co(bm); q=tri_uv(flat,F); q=q+np.array([2,0]); K=L[sex]
    A1,A2,E=paint(bm,sex,extras=True); sheet(A1,f'{out}/face_{sex}_mask.png'); sheet(A2,f'{out}/face_{sex}_paint.png'); T,S=face_marks(E); half=lambda c:np.stack([(b[::2,::2]+b[1::2,::2]+b[::2,1::2]+b[1::2,1::2])/4 for b in c],-1)
    sheet(half(T[:4]),f'{out}/face_{sex}_ink_a.png'); sheet(half(T[4:]),f'{out}/face_{sex}_ink_b.png'); sheet(half(S),f'{out}/face_{sex}_scars.png')
    ul=bm.loops.layers.uv.new('Paint'); bm.faces.ensure_lookup_table(); base=bm.loops.layers.uv[0]
    for f,t in zip(bm.faces,q):
        for l,u in zip(f.loops,t): l[ul].uv=u; l[base].uv=(.027,.035)   # plain skin on the pack's own sheet
    for i,f in enumerate(FACES[sex]):
        b=bm.copy(); put(b,P0); P=sculpt(b,sex,f); P=shape(P,sex,f); put(b,P); me=o.data.copy(); b.to_mesh(me); b.free(); x=o.copy(); x.data=me; x.name=f'head_{sex}_{i}'; me.name=x.name; bpy.context.scene.collection.objects.link(x)
        vg=x.vertex_groups.new(name='keep'); cx=(K['ei'][0]+K['eo'][0])/2; a=np.abs(P[:,0]); w=np.maximum(np.exp(-((a-cx)/1.9)**4-((P[:,2]-K['ei'][1]-.1)/.95)**4),.6*np.exp(-(a/3.2)**4-((P[:,2]-K['mz'])/1.2)**4))*(P[:,1]<0)
        for v,k in enumerate(w): vg.add([v],1-float(k),'REPLACE')
        bpy.ops.object.select_all(action='DESELECT'); x.modifiers.clear(); bpy.context.view_layer.objects.active=x; x.select_set(True); m=x.modifiers.new('d','DECIMATE'); m.ratio=5200/len(me.polygons); m.vertex_group='keep'; m.vertex_group_factor=3.; bpy.ops.object.modifier_apply(modifier='d'); x.vertex_groups.remove(x.vertex_groups['keep']); x.data.shade_smooth()
        if (n:=x.data.attributes.get('custom_normal')): x.data.attributes.remove(n)   # the pack's own shading, made for its old lips and eyes
        seam_shade(x.data,sex,1. if abs(np.array([v.co for v in x.data.vertices])).max()>5 else 100.)
        write(x,arm,f'{out}/{x.name}.glb'); bpy.data.objects.remove(x)
def grown(out,sex,arm,bm,name,fill,goal):
    H=Hair(bm,4); fill(H); x=H.slim(H.mesh(name),goal); x.data.shade_smooth(); g=x.vertex_groups.new(name='PT_Head'); g.add(range(len(x.data.vertices)),1.,'REPLACE')
    write(x,arm,f'{out}/{name}.glb',True); bpy.data.objects.remove(x)
def hair(out,sex):
    o,arm,bm=ready(sex); sculpt(bm,sex); bm.normal_update()
    for i in HAIR: grown(out,sex,arm,bm,f'hair_{sex}_{i}',lambda H:style(H,bm,sex,i),2600)
def beards(out,sex='male'):
    """every beard, moved along with each face so that no jaw pokes through"""
    o,arm,bm=ready('male'); P0=co(bm); sculpt(bm,'male'); bm.normal_update(); P=co(bm); from mathutils.kdtree import KDTree; near=KDTree(len(P)); [near.insert(p,i) for i,p in enumerate(P)]; near.balance(); moved=[]
    for f in FACES['male']: b=bm.copy(); put(b,P0); Q=shape(sculpt(b,'male',f),'male',f); b.free(); moved.append(Q-P)
    for i,k in enumerate(BEARDS):
        if not k: continue
        H=Hair(bm,4); bearded(H,bm,k); x=H.slim(H.mesh(f'beard_{i+1}'),1500); x.data.shade_smooth(); g=x.vertex_groups.new(name='PT_Head'); g.add(range(len(x.data.vertices)),1.,'REPLACE'); V=np.array([v.co for v in x.data.vertices]); scale=1 if abs(V).max()>5 else 100
        W=[near.find_n(v*scale,8) for v in V]
        for n,D in enumerate(moved):
            for v,c,w in zip(x.data.vertices,V,W): q=np.array([1/(t[2]+.05) for t in w]); v.co=c+(D[[t[1] for t in w]]*q[:,None]).sum(0)/q.sum()/scale
            x.data.update(); write(x,arm,f'{out}/beard_{n}_{i+1}.glb',True)
def joints(arm): return {b.name.replace('PT_',''):tuple(arm.matrix_world@b.head_local) for b in arm.data.bones}
SKIN=lambda f,uv:sum(l[uv].uv.x for l in f.loops)/len(f.loops)<.06 and sum(l[uv].uv.y for l in f.loops)/len(f.loops)<.07
def body(out,sex,marks=False):
    """the bare parts, shaped and painted; the shirt keeps its shape and only its arms are painted"""
    all_=bmesh.new(); J=None
    for part,goal in(('naked_body_01',4200),('naked_legs_01',2200),('naked_boots_01',1100),('naked_gauntlets_s_01',3000),('cloth_00_body',None)):
        o,arm,bm=load(sex,part,True); J=joints(arm); base=bm.loops.layers.uv[0]; shirt=part.startswith('cloth')
        if not shirt:
            bmesh.ops.triangulate(bm,faces=bm.faces); fine=1.0 if 'gaunt' in part else 2.2
            for _ in range(3):
                es=[e for e in bm.edges if e.calc_length()*100>1.45*fine and not e.is_boundary]
                if not es: break
                bmesh.ops.subdivide_edges(bm,edges=es,cuts=1,use_grid_fill=True); bmesh.ops.triangulate(bm,faces=bm.faces)
            P=co(bm); E=edges(bm); d=np.where([v.is_boundary for v in bm.verts],0.,99.)
            for _ in range(8): w=np.linalg.norm(P[E[:,0]]-P[E[:,1]],axis=1); np.minimum.at(d,E[:,0],d[E[:,1]]+w); np.minimum.at(d,E[:,1],d[E[:,0]]+w)
            if 'gaunt' not in part: P=relax(bm,P,3,.4); put(bm,P); N=nrm(bm); P=P+N*(muscle(P,N,sex,J)*ss(.2,3.,d))[:,None]; put(bm,P)
        F=tris(bm); P=co(bm); ch=chart(P[F].mean(1),J); q=body_tri_uv(P,F,ch,J); ul=bm.loops.layers.uv.new('Paint'); bm.faces.ensure_lookup_table()
        for f,t in zip(bm.faces,q):
            on=not shirt or SKIN(f,base)
            for l,u in zip(f.loops,t): l[ul].uv=(u[0]+3,u[1]) if on else (0,0)
        if not marks:
            me=o.data
            if me.has_custom_normals: me.normals_split_custom_set([(0,0,0)]*len(me.loops))
            if not shirt: bm.transform(o.matrix_world.inverted())
            bm.to_mesh(me); o.name=f'pt_{sex}_armor_{part}'; me.name=o.name
            if goal:
                me.transform(o.matrix_world); o.modifiers.clear(); o.parent=None; o.matrix_world.identity(); bpy.context.view_layer.objects.active=o; o.select_set(True); m=o.modifiers.new('d','DECIMATE'); m.ratio=min(1,goal/len(me.polygons)); bpy.ops.object.modifier_apply(modifier='d')
            else: o.modifiers.clear(); o.parent=None
            o.data.shade_smooth()
            if shirt: o.data.set_sharp_from_angle(angle=math.radians(40))
            if part=='naked_body_01': seam_shade(o.data,sex,1. if abs(np.array([v.co for v in o.data.vertices])).max()>5 else 100.)
            write(o,arm,f'{out}/pt_{sex}_armor_{part}.glb')
        if not shirt: t=bpy.data.meshes.new('t'); bm.to_mesh(t); all_.from_mesh(t)
        bm.free()
    bmesh.ops.remove_doubles(all_,verts=all_.verts,dist=3e-4); all_.normal_update(); return all_,J
def body_sheet(out,sex): b,J=body(out,sex); A,_=body_paint(b,sex,J); sheet(A,f'{out}/body_{sex}_paint.png')
def marks(out,sex='male'):
    b,J=body(out,'male',True); _,E=body_paint(b,'male',J); T=body_marks(E,J); sheet(np.stack(T[:4],-1),f'{out}/body_ink_a.png'); sheet(np.stack(T[4:],-1),f'{out}/body_ink_b.png')
JOBS=dict(heads=heads,hair=hair,beards=beards,body=body_sheet,marks=marks)
if __name__=='__main__':
    out=os.path.abspath(sys.argv[1]); os.makedirs(out,exist_ok=True)
    if len(sys.argv)>2: JOBS[sys.argv[2]](out,sys.argv[3] if len(sys.argv)>3 else 'male')
    else:
        for j in('heads','hair','body'):
            for s in('male','female'): JOBS[j](out,s)
        beards(out); marks(out)
