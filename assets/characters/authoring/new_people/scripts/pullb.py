"""the realistic bodies of Blender's CC0 Human Base Meshes, whole"""
import bpy,numpy as np
bpy.ops.wm.open_mainfile(filepath='/tmp/dl/hbm/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend',use_scripts=False); out={}
for k,n in dict(female='GEO-body_female_realistic',male='GEO-body_male_realistic').items():
    o=bpy.data.objects[n]; mr=[m for m in o.modifiers if m.type=='MULTIRES'][0]
    for m in o.modifiers: m.show_viewport=m.type=='MULTIRES'
    mr.levels=1; me=o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); P=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',P); P=(P.reshape(-1,3)@np.array(o.matrix_world)[:3,:3].T)*100; F=np.empty(len(me.polygons)*4,int); me.polygons.foreach_get('vertices',F); out[k+'P'],out[k+'F']=P,F.reshape(-1,4)
np.savez('/mnt/project-files/new-humans/base/bodies.npz',**out); np.savez('/tmp/ref/bodies.npz',**out)
