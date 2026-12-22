The crypt's dead: withered bodies and grave clothes (scripts/dead_model.gd). Godot skips this folder.

build_dead.py       Rebuilds everything (pip install bpy scikit-image, about 10 seconds):
                        python build_dead.py ../bones/ghoul_joints.json OUTDIR
                    then copy OUTDIR/barrow_dead.glb to assets/undead/.
barrow_dead.blend   The same parts as a Blender file, one object per part, on the skeletons' rig.

Parts: body_gaunt, body_bulk, rags, rags_bulk, wraps, shackles, gown, robe, hood, hair, mantle, crown,
apron. A creature's "dead" entry in data/enemies.json picks parts and colours, so a new kind of undead
needs no new model. tests/monster_lineup.gd stands them all beside the player.
