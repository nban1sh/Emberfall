"""Rounds Polytope's low-poly body and armour parts: welds them, adds one level of subdivision and keeps the
real edges crisp. The game shows these in place of the originals (data/art.json modular.smooth). Needs `pip install bpy`:
  mkdir /tmp/parts /tmp/smooth
  godot --headless --path . --script res://assets/characters/authoring/export_rig_parts.gd -- /tmp/parts
  python3 assets/characters/authoring/refine_parts.py /tmp/parts /tmp/smooth
Then copy each file to assets/characters/polytope/smooth/ as pt_<sex>_armor_<part>.glb, all lower case. The cloaks there come from
build_capes.py instead, so leave those out."""
import bpy,bmesh,sys,glob,os,math
from collections import Counter
CREASE=math.radians(62)   # edges bent more than this stay crisp
def colour(f,uv):
    n=len(f.loops); return(round(sum(l[uv].uv.x for l in f.loops)/n,3),round(sum(l[uv].uv.y for l in f.loops)/n,3))
def refine(o,levels=1,crease=CREASE):
    me=o.data
    for x in list(me.uv_layers)[1:]: me.uv_layers.remove(x)
    for a in list(me.color_attributes): me.color_attributes.remove(a)
    me.normals_split_custom_set([(0,0,0)]*len(me.loops)) if me.has_custom_normals else None
    bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=2e-5)
    uv=bm.loops.layers.uv[0]
    col={f:colour(f,uv) for f in bm.faces}
    # pair triangles of one colour into quads, flattest pairs first, so the rounding is even
    pairs=sorted((e.calc_face_angle(9),-e.calc_length(),e.index,e) for e in bm.edges if len(e.link_faces)==2 and col[e.link_faces[0]]==col[e.link_faces[1]])
    used=set(); gone=[]
    for a,_,_,e in pairs:
        f,g=e.link_faces
        if a>math.radians(25) or f in used or g in used: continue
        q=[l for l in f.loops if l.vert not in e.verts]+[l for l in g.loops if l.vert not in e.verts]
        ok=True
        for v in e.verts:
            p,r=(q[0].vert.co-v.co),(q[1].vert.co-v.co)
            if p.length<1e-6 or r.length<1e-6 or p.angle(r)>math.radians(165): ok=False
        if ok: used|={f,g}; gone.append(e)
    bmesh.ops.dissolve_edges(bm,edges=gone,use_verts=False,use_face_split=False)
    cr=bm.edges.layers.float.get('crease_edge') or bm.edges.layers.float.new('crease_edge')
    for e in bm.edges:
        if len(e.link_faces)!=2: e[cr]=1.
        else:
            a=e.calc_face_angle(0); e[cr]=1. if a>crease else 0.
    # rivets and other tiny pieces gain nothing from more faces: they are put back unsubdivided
    seen=set(); tiny=[]
    for v in bm.verts:
        if v in seen: continue
        st=[v]; isl=[]; seen.add(v)
        while st:
            a=st.pop(); isl.append(a)
            for e in a.link_edges:
                b=e.other_vert(a)
                if b not in seen: seen.add(b); st.append(b)
        ext=max(max(x.co[k] for x in isl)-min(x.co[k] for x in isl) for k in range(3))
        if ext<.028: tiny+=isl
    small=None
    if tiny:
        small=me.copy(); b2=bm.copy(); ix={v.index for v in tiny}; b2.verts.ensure_lookup_table()
        bm.verts.index_update(); ix={v.index for v in tiny}
        bmesh.ops.delete(b2,geom=[v for v in b2.verts if v.index not in ix],context='VERTS'); b2.to_mesh(small); b2.free()
        bmesh.ops.delete(bm,geom=tiny,context='VERTS')
    vc=bm.verts.layers.float.get('crease_vert') or bm.verts.layers.float.new('crease_vert')
    for v in bm.verts:   # corners of trims and plates stay corners
        s=[e for e in v.link_edges if e[cr]==1.]
        if len(s)==2:
            d=[(e.other_vert(v).co-v.co).normalized() for e in s]
            if d[0].angle(d[1],0)<math.radians(112): v[vc]=1.
        elif len(s)>2: v[vc]=1.
    bm.to_mesh(me); bm.free()
    for m in list(o.modifiers): o.modifiers.remove(m)
    s=o.modifiers.new('S','SUBSURF'); s.levels=levels; s.uv_smooth='NONE'; s.boundary_smooth='PRESERVE_CORNERS'; s.use_limit_surface=True
    bpy.context.view_layer.objects.active=o; o.select_set(True)
    bpy.ops.object.modifier_apply(modifier='S')
    if small:
        k=bpy.data.objects.new('small',small); bpy.context.scene.collection.objects.link(k)
        for g in o.vertex_groups: k.vertex_groups.new(name=g.name)
        bpy.ops.object.select_all(action='DESELECT'); k.select_set(True); o.select_set(True); bpy.context.view_layer.objects.active=o; k.matrix_world=o.matrix_world; bpy.ops.object.join()
    me=o.data
    for p in me.polygons: p.use_smooth=True
    me.set_sharp_from_angle(angle=math.radians(40))
    return o
if __name__=='__main__':
    src,out=sys.argv[1:3]; filt=sys.argv[3] if len(sys.argv)>3 else ''
    for f in sorted(glob.glob(src+'/*.glb')):
        n=os.path.basename(f)
        if filt and filt not in n: continue
        bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f)
        for o in [o for o in bpy.data.objects if o.type=='MESH']:
            if not o.vertex_groups: bpy.data.objects.remove(o); continue
            a=len(o.data.polygons); refine(o); arm=o.parent
            m=o.modifiers.new('Armature','ARMATURE'); m.object=next(x for x in bpy.data.objects if x.type=='ARMATURE')
            print('OK',n,a,'->',sum(len(p.vertices)-2 for p in o.data.polygons),flush=True)
        bpy.ops.export_scene.gltf(filepath=f'{out}/{n}',export_format='GLB',export_animations=False,export_materials='NONE',export_yup=True)
