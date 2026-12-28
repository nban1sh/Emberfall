# Better cloth, leather and metal for the townsfolk
Account: second
Changed: the clothes of the townsfolk and guards get the painted surface of the armor sets, plus a weave, folds, pebbled leather
and, for those who work outdoors, soiled hems. The guards' hard plates ride on the body without bending.
Files: every .glb in assets/characters/townsfolk and uniforms, pt_armor.gdshader, authoring/stiff_plates.py, tests/outfits_look.gd (new, for pictures).
Watch out: after build_townsfolk.py or build_uniforms.py, run authoring/stiff_plates.py on the files. The whole part of UV4.y now says
what kind of clothes it is (0 armor, 1 woven, 2 woven and worked in; `wear` in stiff_plates.py), the rest is still the random number per piece.
Armor sets have 0 and look as before.
Left open: the four starting outfits have not been through stiff_plates.py. Speed on a real graphics card is not measured.
