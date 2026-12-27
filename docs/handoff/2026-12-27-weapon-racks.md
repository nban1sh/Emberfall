# Working weapon racks in the player's cellar
Account: second
Changed: the two racks in the cellar (there from Osric's "A Dry Cellar" on) were scenery. Now each holds and shows any
five weapons and two shields of the player's, put up and taken back like a figure's gear.
Files: scripts/weapon_racks.gd and rack_ui.gd (new), house.gd, house_rooms.gd (_rack, hang), mannequin_ui.gd (KEY is now
the variable key), enchants.gd (glow, split out of dress_weapon), house_check.gd.
Watch out: the save has two more boxes in items.storage, weapon_rack_1 and weapon_rack_2; an older save just has none. A
box takes weapons and shields in any slot, so go through weapon_racks.gd put and take, never storage.move() to a chosen
slot. house.ui is now whichever of the two windows, figure or rack, was opened last.
Left open: the racks in the front room and the keep are still scenery.
In the finished cellar the two posts, the wall torches and one crate moved a little, to leave the racks in view.
