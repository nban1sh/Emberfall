EMBERFALL UPDATE 5: wolves, the Aldmere farm, farm animals and farmers
=======================================================================

HOW TO INSTALL
1. Close Godot.
2. Unzip emberfall-update-5.zip over your game folder (Documents\Emberfall\game),
   and say Yes to replace files. It holds scripts, data and new asset folders only.
3. Open the project in Godot 4.8. Let it finish importing the new models (a minute or two).
4. Press Play. Start a new character to see the farm from the start: walk east over the
   bridge on the east road, then north up the farm path.

WHAT CHANGED
- Wolves: the Grey Wolf and the Thornwatch Alpha now use the Dire Wolf Lite model
  (Literock Studios). The Alpha is the same wolf, bigger. It has no death animation, so
  a dead wolf freezes and rolls onto its side. The Quaternius wolf is kept as "wolf_low"
  in data/art.json (animals.kinds) if you ever want it: it is lower detail but has real
  death and hit animations.
- Deer and stag now use the Quaternius deer and stag. A fox model is in too (not placed yet).
- The map is wider (180 tiles, was 150). The new east part holds Aldmere Farmstead.
- The farm, built to match your two pictures:
  * A red gambrel barn with white trim, X-braced doors, a loft door and stacked hay.
    (No barn like that exists in the free kits, so it is built in code, in the same
    simple style as the picture.)
  * A two-storey farmhouse built from the Quaternius Medieval Village MegaKit
    (plaster and timber walls, tiled roof, chimney).
  * A stone windmill with turning sails, and a roofed stone well.
  * A ploughed field of brown dug-soil furrows with rows of young crops.
  * Wooden fences, a pen and a chicken coop from the Avramania Props, Tools & Fencing pack,
    plus troughs, barrels, crates, sacks, a wheelbarrow, tools, a cart and dirt paths.
- Farm animals (Forge Studios): 3 dairy cows and 2 draft horses wander the pen, a farm dog
  wanders the yard, 3 goats stand in the pen and 3 chickens in the coop. The goat and
  chicken models have no animations, so they stand still.
- Farmers, animated with the Quaternius Universal Animation Library 2:
  Wendel Aldmere (harvesting), Tam Aldmere (watering), Old Pell (chopping wood) and
  Harl Aldmere (arms folded at the farmhouse door). They wear plain cloth clothes on the
  same modular body the classes use. Talk to them for lines.
- Gear: tier 2 to 4 items no longer need a level, so you can test any of it at level 1.
  (132 items set to level 1 in data/items.json.)

NOT DONE / KNOWN GAPS
- No boar yet: it still waits on a free boar model download.
- Old Pell chops with empty hands (no axe in his hand yet).
- The farmers are all men for now: the modular body is the male one.
- No mountain backdrop like your first picture: the zone is ringed by forest.
- Not tested on your PC: tested here on Godot 4.8 in the simpler OpenGL renderer.
  All 6 game tests pass.

LICENCES (kept beside each pack)
- Dire Wolf Lite: Literock Studios licence, assets/monsters/dire-wolf/LICENSE.txt.
  Fine to use in your game; don't share the model on its own or use it for AI training.
- Forge Studios farm animals: assets/animals/forge-farm/LICENSE.txt. Same rules:
  in-game use is fine, no reselling or sharing the pack, no AI training.
- Quaternius animals, Universal Animation Library 2 and Medieval Village MegaKit (free
  version): CC0, free for any use. UAL2's licence: assets/animations/extra/UAL2_License.txt.
- Avramania Props, Tools & Fencing: CC0, assets/props/farm/License.txt.
