# Solid furniture, better placed timbers and two new looks on floors 7 to 9
Account: second
Changed: tents, barrels, crates, sacks, cages, boulders, campfires, picks and fallen walls on floors 7 to 9 can't be
walked through any more. 12 creatures whose home was inside one, or on a chest, stand beside it (packs stay at four or
fewer). Free-standing mine timbers now span narrow passages; two with no such passage near are gone.
The owner also picked a look for two of these floors from pictures: brown earth on 8, soot with faint embers on 9.
At the owner's word the embers in the ground begin on 9 and grow every floor until 15 (floors 10 to 12 had none, 13 to 15 all had the same).
Sparks in the air do the same (`scripts/crypt_sparks.gd`, `crypt_sparks.gdshader`): one drawing that its shader moves, hung on the carried lamp (`crypt.gd`).
Files: `scripts/crypt_builder.gd` (`LOOKS`, over `FLOORS` and `WALLS`), `assets/shaders/crypt_ground.gdshaderinc` (`ember_spread`), `data/lighting.json` ("warrens" and "embers"; "deep" is floor 7 only now),
`data/barrow.json` ("coffins", "props", "spawns" on floors 7 to 9; no walls, rooms or doors, so the map version
is the same), `scripts/world_data.gd` (`LOW_KINDS`), `tests/crypt_layout_check.gd`, `art-src/goblin-floors/tidy_floors.py` (new).
Watch out: run `tidy_floors.py` again after any script that rewrites those floors. Barrels, crates, sacks and campfires
that stand on a blocked tile, on any floor, now block only their own shape for the player, who can jump onto them.
A look is set by floor, not theme. Keep strong orange and red out of them: they drown fires and attack warnings.
Left open: boss rooms were left alone, so a few things in them (the shrine's tents, totems and altar on floor 9) can
still be walked through.
