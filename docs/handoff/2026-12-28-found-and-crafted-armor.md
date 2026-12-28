# Models for the helmets, gloves, legs and boots that belong to no set
Account: second
Changed: the 80 found, bought and crafted pieces that shared Polytope's shapes have 44 models of their own, made to go with the chest
pieces. The smith's have a plain cut for tiers 1 and 2 and a fine one above. The closed heavy helm with the pink plume is gone from
these items; the new helms leave the face open.
The heavy, ridged and hollow chest models have mail at the waist now, where running opened a gap you could see through.
Files: data/items.json (at the owner's wish, only `look.fine` of those 80), data/art.json (one word in hide_beard: the Nightrunner's
Hood covers the mouth), assets/characters/pieces/ (new), authoring/build_pieces.py (new), build_chests.py,
8 files in assets/characters/chests/, tests/pieces_check.gd and pieces_look.gd (new).
Watch out: colors still come from the chest piece that is worn, as before. After build_pieces.py run stiff_plates.py. Leather and mail on
the thighs bend with the leg (`wLeg`), plates don't. The woman's trousers have a knee pad 4 cm thick, which `drawn_in` flattens.
Left open: the Low preset keeps the old shapes. Speed on a real graphics card is not measured.
