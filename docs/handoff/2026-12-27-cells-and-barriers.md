# Cell fronts that hid the player, and the barrier on sealed boss doors
Account: second
Changed: the stone round a cell's bars is cut away in front of the player, as pillars are (it blocked about 1 view in 6
inside an open cell). The barrier on a sealed boss door is mist that fills the arch, not a striped sheet that stopped short.
Files: scripts/crypt_props.gd ("brick" in the gaol), scripts/boss_locks.gd (the veil), tests/cell_gaps_check.gd.
Watch out: the cells' stone uses a copy of crypt_wall.gdshader made when the game runs, by adding a cut at the line
`void fragment() {`. Keep that line as it is. The barrier's shape follows the arch in art-src/throne-room/build_throne_room.py.
Left open: nothing.
