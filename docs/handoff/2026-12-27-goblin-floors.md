# Solid furniture and better placed timbers on floors 7 to 9
Account: second
Changed: tents, barrels, crates, sacks, cages, boulders, campfires, picks and fallen walls on floors 7 to 9 can't be
walked through any more. 12 creatures whose home was inside one, or on a chest, stand beside it (packs stay at four or
fewer). Free-standing mine timbers now span narrow passages; two with no such passage near are gone.
Files: `data/barrow.json` ("coffins", "props", "spawns" on floors 7 to 9; no walls, rooms or doors, so the map version
is the same), `scripts/world_data.gd` (`LOW_KINDS`), `tests/crypt_layout_check.gd`, `art-src/goblin-floors/tidy_floors.py` (new).
Watch out: run `tidy_floors.py` again after any script that rewrites those floors. Barrels, crates, sacks and campfires
that stand on a blocked tile, on any floor, now block only their own shape for the player, who can jump onto them.
Left open: boss rooms were left alone, so a few things in them (the shrine's tents, totems and altar on floor 9) can
still be walked through.
