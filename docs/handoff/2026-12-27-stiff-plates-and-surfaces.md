# Set armor: stiff plates and painted surfaces
Account: second
Changed: hard plates no longer stretch with the joint under them. One that sits on a joint has a bone of its own (PT_Plate...)
that turns part of the way. Metal, leather and cloth of our own armor get a painted surface, and three sets glow between
the plates (color `seam_light`). Thanesworn has models of its own; the Skull Shaman has ribs tied over the chest.
Files: data/items.json (at the owner's wish, looks only: `fine` models and colors of the thanesworn pieces, `seam_light` on
three chest pieces), scripts/art_assets.gd (two small places), scripts/plate_bones.gd (new), pt_armor.gdshader, every set's .glb files,
authoring/stiff_plates.py and build_thanesworn.py (new), build_skullshaman.py, status_looks.gd (one word), tests/sets_look.gd for pictures.
Watch out: after any build_*.py for a set, run authoring/stiff_plates.py on its files, or the plates bend again and the surface has
no strokes. Bones named PT_Plate... are added to a character's skeleton when such a piece is put on. The Low preset keeps the old Thanesworn models.
Left open: speed on a real graphics card is not measured. Townsfolk, uniforms and starting outfits have not been through stiff_plates.py.
