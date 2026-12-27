# The player's house: bigger rooms, wooden figures, a set for each figure
Account: second
Changed: the front room is 18 by 12 m (was 14 by 10), the cellar and upstairs 14 by 10 (were 10 by 8). The cellar's
arched door has stone and a timber frame round it, doors fill their arches, the notebook's stand faces the room, and
chests are a box and a lid (the pack has them as two models). A dressed figure is bare wood where skin would show and
has its weapons put away. There are five figures, not ten: each takes the boss set of one crypt part for the player's
class and specialization, and what fits glows in the bags.
Files: scripts/house_rooms.gd, house.gd, mannequins.gd, mannequin_ui.gd, gear_glow.gd (new), inventory_ui.gd (one line
in _slot_button), quests.json (at the owner's wish: four lines of Hilde's and Osric's, and house_figures asks for one figure), house.json,
lessons.json, art_assets.gd (_modular_material: the look's "wood"), pt_armor.gdshader (uniform wood), house_check.gd.
Watch out: figure n goes with crypt section n (mannequins.gd set_for). The boxes mannequin_6 to mannequin_10 stay known to
storage.gd so old saves load; clear_out moves what is in them to the bank or the bags whenever a room is entered. Until
house_figures is done the figure takes any gear, for that quest asks for "a helmet or an old coat". Rooms need an odd number of 2 m wall pieces across.
Left open: the house's outside is as it was. keep_builder.gd still puts ChestL.001 (no lid) and ChestL.002 (only a lid)
in the keep as if each were a chest.
