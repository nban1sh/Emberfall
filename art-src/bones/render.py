"""Render the bones. python3 render.py BLEND OUT.png [view]"""
import bpy, sys, math
from mathutils import Vector
blend, out, view = sys.argv[-3], sys.argv[-2], sys.argv[-1]
bpy.ops.wm.open_mainfile(filepath=blend)
scn = bpy.context.scene
scn.render.engine = "CYCLES"; scn.cycles.device = "CPU"; scn.cycles.samples = 20; scn.cycles.use_denoising = True
scn.view_settings.view_transform = "AgX"
w = bpy.data.worlds.new("w"); scn.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.09, 0.08, 0.1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
# bone albedo like the game: #d8cfb4 x vertex colour
for m in bpy.data.materials:
    if m.name == "Bone":
        nt = m.node_tree; b = nt.nodes["Principled BSDF"]
        mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"; mul.inputs[0].default_value = 1.0
        vc = [n for n in nt.nodes if n.type == "VERTEX_COLOR"][0]
        nt.links.new(vc.outputs["Color"], mul.inputs[6]); mul.inputs[7].default_value = (0.69, 0.62, 0.45, 1)
        nt.links.new(mul.outputs[2], b.inputs["Base Color"])
bpy.ops.mesh.primitive_plane_add(size=8)
g = bpy.context.active_object; gm = bpy.data.materials.new("g"); gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.08, 0.075, 0.07, 1); g.data.materials.append(gm)
def light(rot, e, col):
    L = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); scn.collection.objects.link(L)
    L.data.energy = e; L.data.color = col; L.rotation_euler = [math.radians(a) for a in rot]
light((50, 0, -30), 3.0, (1.0, 0.8, 0.6)); light((70, 0, 150), 1.5, (0.5, 0.6, 1.0))
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); scn.collection.objects.link(cam); scn.camera = cam
def look(pos, tgt, lens):
    cam.location = Vector(pos); cam.rotation_euler = (Vector(tgt) - Vector(pos)).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = lens
V = {"full": ((-1.9, -3.9, 1.4), (0, 0, 1.0), 40, 700, 900), "head": ((-0.4, -0.85, 1.9), (0, -0.1, 1.8), 60, 600, 600),
     "torso": ((-0.7, -1.7, 1.5), (0, 0, 1.3), 50, 700, 700), "hand": ((1.05, -0.55, 1.75), (1.05, 0, 1.56), 60, 500, 500),
     "back": ((1.4, 3.2, 1.4), (0, 0, 0.95), 40, 700, 900), "feet": ((-0.7, -1.0, 0.45), (0, -0.05, 0.12), 50, 600, 500), "face": ((-0.12, -0.75, 1.86), (0, -0.1, 1.8), 60, 600, 600), "side": ((-3.6, 0, 1.0), (0, 0, 1.0), 40, 600, 900)}
pos, tgt, lens, rx, ry = V[view]
look(pos, tgt, lens); scn.render.resolution_x, scn.render.resolution_y = rx, ry
scn.render.filepath = out; bpy.ops.render.render(write_still=True)
