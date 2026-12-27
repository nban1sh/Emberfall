import bpy,numpy as np,math
def begin():
    bpy.ops.wm.read_factory_settings(use_empty=True); s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.samples=20; s.cycles.use_denoising=False; s.cycles.max_bounces=3; s.view_settings.view_transform='Standard'
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True; b=[n for n in w.node_tree.nodes if n.type=='BACKGROUND']; b=b[0] if b else w.node_tree.nodes.new('ShaderNodeBackground'); b.inputs[0].default_value=(.16,.20,.25,1); b.inputs[1].default_value=1.6
    if not any(n.type=='OUTPUT_WORLD' for n in w.node_tree.nodes): o=w.node_tree.nodes.new('ShaderNodeOutputWorld'); w.node_tree.links.new(b.outputs[0],o.inputs[0])
    l=bpy.data.lights.new('s','SUN'); l.energy=3.2; l.angle=.08; l.color=(1,.93,.80); o=bpy.data.objects.new('s',l); o.rotation_euler=(math.radians(50),0,math.radians(-38)); s.collection.objects.link(o)
    m=bpy.data.materials.new('m'); m.use_nodes=True; n=m.node_tree; n.nodes.clear(); a=n.nodes.new('ShaderNodeVertexColor'); a.layer_name='C'; d=n.nodes.new('ShaderNodeBsdfDiffuse'); o=n.nodes.new('ShaderNodeOutputMaterial'); n.links.new(a.outputs[0],d.inputs[0]); n.links.new(d.outputs[0],o.inputs[0]); return m
def add(m,P,T,C,off=(0,0,0),turn=0,about=(0,0),N=None):
    a=math.radians(turn); q=P-[about[0],about[1],0]; Q=np.stack([q[:,0]*math.cos(a)-q[:,1]*math.sin(a),q[:,0]*math.sin(a)+q[:,1]*math.cos(a),q[:,2]],1)+np.array(off)
    me=bpy.data.meshes.new('x'); me.vertices.add(len(Q)); me.vertices.foreach_set('co',Q.astype(np.float32).ravel()); me.loops.add(len(T)*3); me.loops.foreach_set('vertex_index',T.astype(np.int32).ravel()); me.polygons.add(len(T)); me.polygons.foreach_set('loop_start',np.arange(0,len(T)*3,3,dtype=np.int32)); me.update(); me.polygons.foreach_set('use_smooth',np.ones(len(T),bool))
    c=me.color_attributes.new('C','FLOAT_COLOR','POINT'); c.data.foreach_set('color',np.concatenate([C,np.ones((len(C),1))],1).astype(np.float32).ravel()); me.materials.append(m); o=bpy.data.objects.new('x',me); bpy.context.scene.collection.objects.link(o); return o
def shot(path,w,h,cx,cz,span,dist=400):
    s=bpy.context.scene; c=bpy.data.cameras.new('c'); c.lens_unit='FOV'; c.angle=2*math.atan(span/2/dist); c.clip_end=5000; o=bpy.data.objects.new('c',c); o.location=(cx,-dist,cz); o.rotation_euler=(math.pi/2,0,0); s.collection.objects.link(o); s.camera=o; s.render.resolution_x=w; s.render.resolution_y=h; s.render.filepath=path; s.render.image_settings.file_format='JPEG'; bpy.ops.render.render(write_still=True)
srgb=lambda h:[((int(h[i:i+2],16)/255+.055)/1.055)**2.4 for i in(1,3,5)]
