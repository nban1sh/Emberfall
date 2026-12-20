Emberfall update 2: Mixamo characters, moves and visible gear
=============================================================

How to install
1. Close Godot.
2. Unzip this file into your game folder (Documents\Emberfall\game) and say Yes to replace files.
   It adds assets\characters\mixamo and assets\animations\mixamo, and replaces scripts and data.
3. Open the project in Godot 4.8. The first open imports the new FBX files, which can take a few minutes.

What changed
- Hero body by class: Warrior = Knight Pelligrini, Cleric = Paladin, Ranger = Erika Archer (her own bow),
  Stalker and Arcanist keep the old body and moves for now. The Brute is kept
  in the files for a brigand enemy later (not used yet).
- NPCs: Captain Vane = Erika with a sword (bow hidden), Ranger Maeve = Erika with her bow,
  Brother Aldous = Paladin, Brom, Corin and the fort guards = Castle Guard with swords.
- Crypt: Barrow Skeletons = Maw J Laygo with zombie moves, Barrow Warden = Warrok (zombie moves),
  the Hollow King = Vampire with sword moves. Names stay the same.
- Moves: sword-and-shield pack for idle, walk, run, strafe left/right, backpedal, slash, hit and death;
  longbow pack for the Ranger; magic pack for spell casting; zombie pack for the crypt.
  Mobs now play a death animation instead of tipping over.
- Gear you can see: shields sit on the outside of the left forearm. Some chest armour swaps the whole outfit:
  Squire's Hauberk = Paladin look, Hollow King's Mantle = Knight look.
- Nameplates: mobs show only their name (level when targeted), only within 22 m, and
  labels that would overlap stack upward instead of smearing together.

Where to change things (data\art.json, characters section)
- "mixamo" > "by_role" and "by_name": which model each class or NPC uses.
- "mixamo" > "models": the file, the move set, meshes to hide.
- "anim_sets": which clip plays for each move.
- items.json: an item's look "armor_model" picks the outfit it swaps to.
