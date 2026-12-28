# Woods extended north, the sanctuary moved to the head of the road
Account: second
Changed: 48 rows of woods (96 m) added north of the map. The Forgotten Sanctuary, crypt door, hill, its two people,
the skeletons and the road moved from tile (154, 29) to (100, -12). The road comes up through the great gateway.
The alpha's den and two boar pairs moved into the new woods; the stream now runs to the new north edge.
Files: data/thornwatch_woods.json, data/barrow.json (entrance only), data/npcs.json, data/quests.json (north_hill
"at"), data/enemies.json, scripts/world_data.gd, world_builder.gd, hud.gd (maps), fort_square.gd, opening.gd
Watch out: **tile y now runs from `wd.TOP` (-48) to H, not from 0.** Rows were added above 0 so no older place,
save or script number changed (MAP_VERSION is the same). Index the surface arrays with `wd.ti(x, y)` (map, cell_h,
soft) and `wd.vi(i, j)` (vh), and ask `wd.edge(x, y)` for the distance from the map's edge. Loops over the woods
go `range(wd.TOP, wd.H)`. World z is negative in the north.
Left open: enchants_check and shield_hold_check fail here as they do on main.
