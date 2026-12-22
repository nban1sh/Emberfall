"""The crypt bosses' bodies, armour, cloth, hair and chains, on the undead's rig, for scripts/boss_model.gd.

    pip install numpy scikit-image fast-simplification
    python build_bosses.py ../bones/ghoul_joints.json OUTDIR
then copy OUTDIR/boss_parts.glb and boss_chains.json to assets/undead/, and the rest to assets/weapons/bosses/.
Which boss wears what is in data/boss_looks.json.
"""
import json, os, sys
import kit
import bosses_low, bosses_high, bosses_beasts, weapons

OUT = sys.argv[-1]
os.makedirs(OUT, exist_ok=True)
for make in (bosses_low.bonecaller, bosses_low.gutmaw, bosses_low.king, bosses_low.hollis, bosses_low.wrack, bosses_low.gaoler,
             bosses_high.gorrak, bosses_high.abbot, bosses_high.cinderhulk):
    make()
kit.write_glb(os.path.join(OUT, "boss_parts.glb"))
json.dump(kit.CHAINS, open(os.path.join(OUT, "boss_chains.json"), "w"), indent=1)
for make in weapons.ALL:
    kit.PARTS.clear()
    make()
    kit.write_glb(os.path.join(OUT, next(iter(kit.PARTS)) + ".glb"), rig=False)
for make in bosses_beasts.ALL:        # the spider queen, the dragon and the goblin king have rigs of their own
    nm = make()
    kit.write_glb(os.path.join(OUT, nm + ".glb"))
    json.dump(kit.CHAINS, open(os.path.join(OUT, nm + "_chains.json"), "w"), indent=1)
