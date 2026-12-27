# New human models
Account: second
Changed: every human body, hand, head, hairstyle and beard is new, built from Blender's Human Base Meshes (CC0, no
credit needed). Skeleton, neck line, file names and saved numbers are the same, so outfits and saves still fit. Hands
close until they touch the handle, and empty hands use a sculpted fist. Each face has its own painted sheets.
Files: assets/characters/people, data/art.json (fit_handle, people note), scripts/art_assets.gd, scripts/fist_modifier.gd,
scripts/shield_fit.gd, new scripts/bare_fist.gd. Builder and guides: assets/characters/authoring/new_people.
Watch out: authoring/build_people.py is out of date and would put the old people back. The angles in bare_fist.gd must
equal those in new_people/scripts/fistshape.py. Heads have a Masked shape, switched on by hide_beard in art.json, so
closed helmets fit: add new closed helmets to that list. People have about a quarter more triangles than before, which
is about 4% more for the whole view at the fort.
Left open: heads carry smile, angry, blink, open mouth and raised brow shapes, but nothing plays them yet. Ponytails and
braids do not swing. Not tried on a real graphics card.
