# Smoother goblins
Account: second
Changed: goblins get what the orc got: `gait` and `lead` in art.json, an `idle_ready` and a second slash. Their slash now
starts ahead of the damage and lands with it. No damage, speed or timing of a hit changed.
- A clip in art.json "animals" can now be part of a longer one: {"clip", "from", "to"} (art_assets.gd _part_of).
- Anything with a `gait` loses its "hit" clip; weight_modifier.gd jolts it, also in mid-step and mid-swing.
- models.wind_up may cut short the end of the last swing, for fighters quicker than their clip (the cutthroat).
Files: scripts/art_assets.gd, scripts/models.gd, scripts/combat.gd (rend), data/art.json
Watch out: Skrag (a boss) and the goblins of Sourroot Camp who sit or work keep the old moves on purpose.
tests/orc_goblin_check.gd and tests/orc_goblin_film.gd are the orc's tests under a new name, for both.
Left open: nothing.
