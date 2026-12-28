# A bigger keep with rooms, and Fort Aldmere laid out afresh
Account: second
Changed: the owner asked for both (Dec 28) and picked the keep's plan from three. The keep is 15 by 10 tiles (was 13 by 8): a great
hall up to the roof, kitchen and pantry to the west, war room and captain's study to the east, the stair tower outside its north-east
corner. The ward's north wall stands 2 tiles further out, the Ember Forge and Ansgar 1 tile further east. In the town the barracks,
practice yard, stable and carts are by the gate, the stalls are one row on the square, the smithy is across from them, the chapel is past
the inn, and three homes stand round a green with the oak. People, walks, sounds and freed prisoners' homes moved along.
Files: data/thornwatch_woods.json (fort, courtyard, buildings), npcs.json (places, and who says where people are), surprises.json,
audio.json, classes.json (release_point), keep_builder.gd (the keep), world_data.gd (a building's "rooms"), ember_forge.gd (AT),
fort_square.gd (the masons' stones). No save format change. The gate, ramp, inn, bank, player's house and Vane did not move.
Watch out: a building may have "rooms", parts with a lower ceiling for the camera; the keep's must match SIDE_W and SIDE_CEIL in
keep_builder.gd. This changes the starting area's layout, which design-decisions.md says to keep: the owner asked for it.
Left open: speed on the GTX 1050 is not measured. The keep has three more lamps and more walls than before.
