The crypt bosses, modelled from code (numpy only, no Blender).

  python3 art-src/bosses/build_bosses.py art-src/bones/ghoul_joints.json OUTDIR     about a minute

writes into OUTDIR; copy the results over:
  assets/undead/boss_parts.glb, boss_chains.json      the twelve bosses on the undead's rig
  assets/crypt/deep/bosses/*.glb, *_chains.json       Brood Queen, Vhalgrath, Skrag on their own rigs
  assets/weapons/bosses/*.glb                         their weapons
  assets/undead/boss_grain.png                        (paint_grain.py) skin, bone, cloth and iron grain

kit.py          distance fields, plates, cloth, links, vertex colours (alpha = glow), glTF writer, slim()
forms.py        shapes several bosses share: skulls, pauldrons, crowns
bosses_low.py   Vurn, Gutmaw, Morcant, Hollis, Mother Wrack, Brannoc
bosses_high.py  the Ashen Abbot, Cinderhulk, Gorrak
bosses_court.py the Captain of the Watch, the Pale Huntsman, Queen Ysmere
bosses_beasts.py, beast.py   the three with rigs of their own
weapons.py      weapons
goblin_joints.json   where the goblin's joints are, and nothing else of that licensed model

How a boss looks and moves in the game is data/boss_looks.json; the fields are listed at the top of
scripts/boss_model.gd. A new attack needs a clip and the second its blow lands under "moves".
A boss stays within about 40,000 triangles, what it wears underneath included (slim budgets in
build_bosses.py). Things that hang are chains of extra bones, swung by the game.

Check:  godot --path . --script res://tests/boss_models_look.gd   (-- gutmaw close, for one)
It saves a sheet of every move of each boss to user://.
