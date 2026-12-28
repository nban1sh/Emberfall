# Models for the chest pieces that belong to no set
Account: second
Changed: the 25 found, bought and crafted chest pieces that shared Polytope's three bodies (plate, leather, a plain shirt for all
robes) have 16 models of their own and a full list of colors. The smith's have a plain cut for tiers 1 and 2 and a fine one above.
Files: data/items.json (at the owner's wish, only `look.fine` and `look.colors` of those 25), assets/characters/chests/ (new),
authoring/build_chests.py (new), tests/chests_check.gd (new).
Watch out: trousers and boots take the chest piece's colors, so a chest piece needs all nine. After build_chests.py run stiff_plates.py and
tuck_shoulders.py. In robes cloth3 is the main cloth, elsewhere cloth2.
Left open: the smith's and found legs, boots, gloves and helmets still use the shared Polytope shapes. The Low preset keeps the old
bodies in the new colors. Speed on a real graphics card is not measured.
