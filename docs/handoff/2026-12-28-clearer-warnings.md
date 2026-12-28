# Clearer attack warnings on floors 13 to 15
Account: second
Changed: on floors 13 and below, ground warnings dim the floor's glow under them and have a black rim (the owner's
pick from pictures). Floors above, circles worth standing in and burning pools look as before.
Files: `assets/shaders/danger_mark.gdshader` (`deep`), `scripts/fight_marks.gd` (`RED_FLOORS`, `red_floor()`),
`scripts/boss_fights.gd` (`_draw` sets `deep`).
Watch out: a new warning made with `danger_mark` needs `deep` set, unless it goes through `marks.circle()` or `_draw`.
Left open: not seen on the owner's laptop.
