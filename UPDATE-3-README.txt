Emberfall update 3: Polytope modular armour (Dec 17)

How to install
1. Close Godot.
2. Unzip into your game folder (Documents\Emberfall\game) and let it replace files.
   Unzip update 2 first if you haven't yet.
3. Open the project in Godot 4.8. The first open imports the new FBX files and takes a few minutes.
   While it imports, Godot's Output may list "Can't open file ... PT_..._Tex.png" lines. They come from
   paths saved inside Polytope's FBX files, happen once, and don't matter: the game paints the
   armour itself.

What changed
- Stalker now uses Polytope's modular body: the hooded dark set, so it reads as a rogue.
- Armour pieces show one by one, as in WoW or Diablo: chest, legs, boots, gloves, helmet and cape each
  swap their own piece when you equip an item. 22 armour items in data/items.json have a "parts" look
  and some have "colors" (for example cloth, leather, metal) so the same piece can be repainted.
- The other classes keep their Mixamo bodies. To try one on the armour body, add its name to
  "roles" under characters > modular in data/art.json, for example ["stalker", "warrior"].
- Sorted in, not used yet: Polytope weapons (bows, crossbow, longbow, quiver, arrow, swords, mace,
  pike, war axe, 3 shields) in assets/weapons/polytope, the chest in assets/props/polytope, and the
  tree, rock, grass, poppy and their textures in assets/nature/polytope.
- Unity-only files from the pack (prefabs, shaders, materials, packages, the PDF) are in
  library/polytope-unity. Godot ignores that folder.
