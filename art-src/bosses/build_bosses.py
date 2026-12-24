"""The crypt bosses' bodies, armour, cloth, hair and chains, on the undead's rig, for scripts/boss_model.gd.

    pip install numpy scikit-image fast-simplification
    python build_bosses.py ../bones/ghoul_joints.json OUTDIR
then copy OUTDIR/boss_parts.glb and boss_chains.json to assets/undead/, and the rest to assets/weapons/bosses/.
Which boss wears what is in data/boss_looks.json.
"""
import json, os, sys
import kit
import bosses_low, bosses_high, bosses_court, bosses_beasts, bosses_demon, weapons

OUT = sys.argv[-1]
os.makedirs(OUT, exist_ok=True)
for make in (bosses_low.bonecaller, bosses_low.gutmaw, bosses_low.king, bosses_low.hollis, bosses_low.wrack, bosses_low.gaoler,
             bosses_high.gorrak, bosses_high.abbot, bosses_high.cinderhulk, *bosses_court.ALL, bosses_demon.demon):
    make()
# about 40k triangles a boss is the most the game should draw; those with a skeleton showing spend 14k on it
for part, total, big in (("vurn", 22000, None), ("gutmaw", 32000, 15500), ("morcant", 27000, None), ("hollis", 25500, None),
                         ("brannoc", 37000, 13000), ("gorrak", 37500, 15500), ("cinderhulk", 36000, 31000),
                         ("halvard", 25500, None), ("huntsman", 24500, None), ("ysmere", 27000, None), ("vhalgrath", 42000, 30000)):
    kit.slim(part, total, big)
kit.write_glb(os.path.join(OUT, "boss_parts.glb"))
json.dump(kit.CHAINS, open(os.path.join(OUT, "boss_chains.json"), "w"), indent=1)
for make in weapons.ALL + bosses_court.WEAPONS:
    kit.PARTS.clear()
    make()
    kit.write_glb(os.path.join(OUT, next(iter(kit.PARTS)) + ".glb"), rig=False)
for make in bosses_beasts.ALL:        # the spider queen, the dragon and the goblin king have rigs of their own
    nm = make()
    kit.slim(nm, *{"brood_queen": (37000, 20000), "vhalgrath": (42000, 21000), "skrag": (19000, 6500)}[nm])
    kit.write_glb(os.path.join(OUT, nm + ".glb"))
    json.dump(kit.CHAINS, open(os.path.join(OUT, nm + "_chains.json"), "w"), indent=1)
