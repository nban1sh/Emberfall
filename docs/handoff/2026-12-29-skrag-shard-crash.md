# Crash in the Skrag fight
Account: second
Changed: smashing a burning shard no longer stops the game. Its flame and light were added to wb.flames and
wb.crypt_lights and stayed there after the shard was freed; main.gd _animate_props then failed on them.
Files: scripts/boss_fights.gd (make_object, _let_go), tests/boss_fights_check.gd. No big shared files.
Watch out: anything built from crypt props that can be removed mid-play has to come off those two lists.
Left open: nothing.
