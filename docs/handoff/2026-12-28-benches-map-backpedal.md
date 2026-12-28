# Backpedal arm, benches, turning with the map open, the Hooded Trader
Account: second
Changed: the owner reported all four (Dec 28). With weapons put away, backing up used the mage's staff moves (right fist raised);
it uses ss_walk_2 / ss_run_2 now. Piers's two benches were turned to face their table (Piers too, and he sits 0.22 tile south of his bench's middle, on the seat), and they block now; one bench on
the green faces outward like the other. With the map open, dragging turns the camera again, beside the map or on it. The trader's
greeting says what they sell and when there is more.
Files: scripts/main.gd (the drag moved from _unhandled_input to _input, window_drag), scripts/hud.gd (_build_map, 3 lines),
data/art.json (sheathed set), data/thornwatch_woods.json (bench yaws), data/npcs.json (piers, hooded), tests/map_turn_check.gd.
Watch out: a captured mouse counts as being in the middle of the screen, so any window there swallows motion meant for
_unhandled_input. The bench model's seat faces +z at yaw 0: a sitter's "face" equals the bench's yaw.
Left open: the sheathed strafes still use the mage's moves; not reported, not changed.
