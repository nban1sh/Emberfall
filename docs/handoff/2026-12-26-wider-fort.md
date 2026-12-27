# A wider Fort Aldmere
Account: second
Changed: the owner asked for a roomier fort with a better layout, and picked this plan from three. The west and east walls stand
further out (the old ward, the keep, the gate and the ramp did not move). Barracks, chapel, bank, smithy, stable, inn, the houses,
stalls and well moved; the bank is 5 by 4 tiles and the smithy 6 by 5. The people, their walks, sounds, the player's house and
the homes of freed prisoners moved with them.
Files: data/thornwatch_woods.json (fort, courtyard, buildings, the west path, the fort landmark), npcs.json, audio.json, surprises.json,
house.json, classes.json (release_point), fort_square.gd (bank, the mason's scaffold), keep_builder.gd (bank, smithy, chapel),
world_builder.gd (_smithy_yard). enemies.json (two wolves
east of the fort live 5 tiles further out, since the fort's safe area grew with its walls). No save format change.
Watch out: house.json `house` must equal the place of its house in fort.houses. Anything new in the fort needs the new places:
tests/fort_look.gd SPOTS has good camera spots. fort_aesthetics_check.gd now tries every spot of the wider fort, so an old save
made anywhere in it, or just outside the old walls, wakes up where the player can walk away.
Left open: speed on the GTX 1050 is not measured.
