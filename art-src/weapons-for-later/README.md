# Weapons saved for after the crypt
17 finished weapon models that the game doesn't use yet. The owner wants them kept for what comes after the crypt
(2026-12-30), so don't give them to items, monsters or people before that. Pictures: open a .glb, or see the names.
Godot doesn't import this folder, so they cost no loading time.

To use one: move its .glb and .glb.import to assets/weapons/, import the project (its pictures come out of the .glb),
and name the file in the item's look. Then run tests/weapon_size_check.gd and tests/weapon_edge_check.gd; a one-edged one
needs an entry under "edge" in data/art.json. Check that data/art.json's word searches still find the same weapons.
