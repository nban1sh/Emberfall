Emberfall update 4: gear, vendor, zombie, grips, stone crypt, new forest (Dec 17)

How to install
1. Close Godot.
2. Unzip into your game folder (Documents\Emberfall\game) and let it replace files.
   Updates 2 and 3 should already be in.
3. Open the project in Godot 4.8. The first open imports the new weapons, nature kit and dungeon
   pack, so it takes a few minutes.
4. Make a new character to get the testing money (old saves keep their old money).

What changed
- Every class now uses the Polytope modular armour body, so armour shows piece by piece on all of them.
- Weapons and shields from four packs (Fantasy Armory, Free Fantasy RPG Weapons, halfpucked swords,
  low-poly medieval weapons), one or two colours per shape. Each item has a name, a tier and a price.
- Money is silver and gold only: 100 silver = 1 gold.
  Tier 1 (no level needed): daggers 6s, shields 7s, one-handed weapons 8s, bows 10s, two-handed 12s.
  Tier 2 (level 3): daggers 18s, shields 21s, one-handed 24s, bows 30s, two-handed 36s.
  Tier 3 (level 5): daggers 48s, shields 56s, one-handed 64s, bows 80s, two-handed 96s.
  Tier 4 (level 7): Dawnward Aegis 1g 40s, one-handed 1g 60s, two-handed 2g 40s.
  The Broken Sword is junk and sells for 2s. The full list with every name is in data/items.json.
- New characters start with 300 gold for testing (data: "starting_money" in items.json, in silver).
- Marta Vell the Quartermaster stands near the spawn point in Fort Aldmere with Buy and Sell tabs.
- Zombies (Rotting Thrall) now share the barrow with the skeletons.
- Weapon grips: each weapon is placed across the palm from the hand's own bones and the fingers
  close into a fist around it. Per-weapon tweaks live in data/art.json (grip_along, grip_palm_m,
  grip_tilt_deg, grip_roll_deg, fist_curl_deg).
- Crypt: walls are uneven stone blocks with mortar and rounded corners instead of flat boxes. The
  floor uses the dungeon pack's tiles tinted gray. Room corners get barrels, crates, jars, bones,
  candles and benches from the pack, and some walls have chains. Turn the rough walls off with
  "rough_walls": false in data/barrow.json if they ever cost too much speed.
- Forest: trees thinned so there is always a way through, and a tree now only blocks at its trunk.
  Canopies sit well above head height. Ground cover comes from the Stylized Nature MegaKit: tall
  grass, ferns, clover, mushrooms, flowers, pebbles and path rocks, with green and autumn trees.
  Sizes and how many kinds load are in data/art.json under "nature".

Not checked here
- I can only render with OpenGL in my workspace, so Forward+ on your PC is untested, including the
  black stone fix from update 2. Torchlight in the crypt looks quite orange in my pictures.
- Unity- and pack-only leftovers (dungeon tile scenes, mesh library) are in library/ in the full
  project copy and are not needed by the game.
