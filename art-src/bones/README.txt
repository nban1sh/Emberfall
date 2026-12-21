Barrow bones: the sculpted skeleton the crypt undead wear (scripts/skeleton_model.gd).
Godot skips this folder (art-src has a .gdignore).

barrow_bones.blend   Blender file: one mesh (about 10.6k triangles, materials Bone and Eye, vertex
                     colours for grime) on a Mixamo-named rig in the Barrow Ghoul's T-pose.
build_bones.py       Rebuilds it from scratch (Blender 4.2+, or "pip install bpy"):
                         python build_bones.py ghoul_joints.json OUTDIR
                     then copy OUTDIR/barrow_bones.glb to assets/undead/.
ghoul_joints.json    Joint positions of characters/mixamo/maw_j_leygo.fbx in Godot space.
dump_joints.gd.txt   The Godot script that wrote them (rename to .gd to use):
                         godot --headless --script dump_joints.gd -- res://path/body.fbx out.json
render.py            Preview renders: python render.py barrow_bones.blend out.png full|head|torso|hand|feet|side

Every piece is rigid on one bone. In the game, skeleton_model.gd moves each piece from the
ghoul's joints to the joints of whatever body wears it (ghoul, warrok, vampire), so one file
fits every undead and they keep all their Mixamo animations.
