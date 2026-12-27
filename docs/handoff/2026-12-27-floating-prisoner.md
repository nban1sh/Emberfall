# The hanging prisoner in the Flayed Cells is back on the wall
Account: second
Changed: the room on floor 2 had been made wider, which left the hanging body in the middle of it. She now hangs on the east wall, and she and her irons are set against the real rock face instead of the edge of the tile.
Files: `data/barrow.json` (the one "hang" entry in "corpses"), `scripts/crypt_builder.gd` (`_corpses`), `tests/crypt_layout_check.gd`
Watch out: the layout check now fails when a hanging body or a wall decoration in `barrow.json` has no rock behind it. Move those too when a room changes shape.
Left open: nothing.
