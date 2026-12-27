"""the realistic woman's and man's heads from Blender's CC0 Human Base Meshes, fine enough to measure"""
import bpy,numpy as np
bpy.ops.wm.open_mainfile(filepath='/tmp/dl/hbm/human-base-meshes-bundle-v1.4.1/human_base_meshes_bundle.blend',use_scripts=False); out={}
for k,n in dict(female='GEO-body_female_realistic',male='GEO-body_male_realistic').items():
    o=bpy.data.objects[n]; mr=[m for m in o.modifiers if m.type=='MULTIRES'][0]; print(k,'levels',mr.total_levels)
    for m in o.modifiers: m.show_viewport=m.type=='MULTIRES'
    mr.levels=min(2,mr.total_levels); e=o.evaluated_get(bpy.context.evaluated_depsgraph_get()); me=e.to_mesh(); P=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',P); P=P.reshape(-1,3); M=np.array(o.matrix_world); P=(P@M[:3,:3].T)*100; N=np.empty(len(P)*3); me.vertices.foreach_get('normal',N); N=N.reshape(-1,3)
    F=np.empty(len(me.polygons)*4,int); me.polygons.foreach_get('vertices',F); F=F.reshape(-1,4); top=P[:,2].max(); on=(P[:,2]>top-36)&(np.abs(P[:,0])<16); F=F[on[F].all(1)]; u=np.unique(F); b=np.full(len(P),-1); b[u]=np.arange(len(u)); out[k+'P'],out[k+'N'],out[k+'F']=P[u],N[u],b[F]; print(k,len(u),top)
    for s in'LR':
        q=bpy.data.objects[n+'.eye.'+s]; Q=np.array([q.matrix_world@v.co-o.matrix_world.translation for v in q.data.vertices])*100; c=(Q.min(0)+Q.max(0))/2; out[k+s]=np.r_[c,(Q.max(0)-Q.min(0))/2]; print(s,out[k+s].round(2))
np.savez('/tmp/ref/heads.npz',**out)
for k in('female','male'):
    P=out[k+'P']; top=P[:,2].max(); mid=P[np.abs(P[:,0])<.12]
    print(k,'z below top: midline front y | back y | half width')
    for h in np.arange(1,34,1.): q=mid[np.abs(mid[:,2]-(top-h))<.3]; w=P[(np.abs(P[:,2]-(top-h))<.25)]; wf=w[w[:,1]<-6]; print(int(h),q[:,1].min().round(2) if len(q) else '-',q[:,1].max().round(2) if len(q) else '-',w[:,0].max().round(2),wf[:,0].max().round(2) if len(wf) else '-',end=' ; ')
    print()
