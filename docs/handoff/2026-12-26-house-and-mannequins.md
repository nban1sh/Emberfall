# The player's house: bigger rooms, wooden figures, a set for each figure
Account: second
Changed: the front room is 18 by 12 m (was 14 by 10), the cellar and upstairs 14 by 10 (were 10 by 8). The cellar's
arched door has stone and a timber frame round it, doors fill their arches, the notebook's stand faces the room, and
chests are a box and a lid (the pack has them as two models). A dressed figure is bare wood where skin would show and
has its weapons put away. Each figure takes one boss set of the player's class; what fits glows in the bags.
Files: scripts/house_rooms.gd, house.gd, mannequins.gd, mannequin_ui.gd, gear_glow.gd (new), inventory_ui.gd (one line
in _slot_button), art_assets.gd (_modular_material: the look's "wood"), pt_armor.gdshader (uniform wood), house_check.gd.
Watch out: figures 1 and 2 go with crypt section 1, 3 and 4 with section 2 and so on (mannequins.gd set_for). A Stalker
has two sets a section and the other classes one, which both figures then take. Until house_figures is done they take
any gear, for that quest asks for "a helmet or an old coat". Rooms need an odd number of 2 m wall pieces across.
Left open: the house's outside is as it was. keep_builder.gd still puts ChestL.001 (no lid) and ChestL.002 (only a lid)
in the keep as if each were a chest.
