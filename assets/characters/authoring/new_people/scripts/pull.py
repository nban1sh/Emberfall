"""the pack's meshes as plain arrays, centimetres, front -y"""
import bpy,numpy as np,sys
bpy.ops.wm.open_mainfile(filepath='/tmp/dl/hbm/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend',use_scripts=False)
want=dict(sf='GEO-body_female_stylized',sm='GEO-body_male_stylized',rf='GEO-body_female_realistic',rm='GEO-body_male_realistic',sh='GEO-head_stylized',pl='Head - Planar',ge='Head - Generic Topology')
out={}
for o in bpy.data.objects:
    if o.type=='MESH' and 'head' in o.name.lower(): print(o.name,len(o.data.vertices),[m.type for m in o.modifiers],o.data.shape_keys)
def grab(o,sub=0):
    for m in o.modifiers: m.show_viewport=False if m.type not in('SUBSURF','MULTIRES') else sub>0; 
    for m in o.modifiers:
        if m.type in('SUBSURF','MULTIRES'): m.levels=sub
    e=o.evaluated_get(bpy.context.evaluated_depsgraph_get()); me=e.to_mesh(); P=np.array([o.matrix_world@v.co for v in me.vertices])*100; F=[tuple(p.vertices) for p in me.polygons]; return P,np.array([f if len(f)==4 else (*f,f[2]) for f in F if len(f) in(3,4)])
for k,n in want.items():
    o=bpy.data.objects.get(n)
    if o is None: print('missing',n); continue
    P,F=grab(o,2 if k in('pl','ge') else (1 if k[0]=='r' else 0)); c=np.array(o.matrix_world.translation)*100; P[:,0]-=c[0]; out[k+'P'],out[k+'F']=P,F
    for s in'LR':
        e=bpy.data.objects.get(n+'.eye.'+s)
        if e: Q,G=grab(e); Q[:,0]-=c[0]; out[k+s+'P'],out[k+s+'F']=Q,G
    print(k,P.shape,F.shape,P.min(0).round(1),P.max(0).round(1))
np.savez('/tmp/ref/pack.npz',**out)
