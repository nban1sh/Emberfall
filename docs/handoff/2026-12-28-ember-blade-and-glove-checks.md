# Two checks that failed on main: ember blade and Lampblack Gloves
Account: second
Changed: enchants_check passes again. It was a fault in the check, not the game: the north_hill visit raises
the dead, which puts the player in a fight, and the check's clock stands still, so Ansgar refused to temper for
the rest of the run. The check now ends that fight before it tempers. shield_hold_check passes again: the finger
strips on the Lampblack Gloves sit 1 mm higher, so the shield is seated just clear of the knuckles.
Files: tests/enchants_check.gd, assets/characters/authoring/build_pieces.py, the two lampblack_*_gloves.glb.
Watch out: a check that freezes the clock and walks into a visit with "rise" leaves the player in combat
(set main.P.combat_t = -99.0). Rebuilding pieces on Linux needs symlinks in /tmp/smooth, because
build_uniforms.py asks for naked_gauntlets_s_01 and the files are named _S_.
Left open: nothing.
