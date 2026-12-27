# Necks of kneeling people
Account: second
Changed: the kneeling work clip folded the top of the back so far that the neck stuck out level. Part of that fold is
taken away as the clip is loaded. Someone bent over who glances at the player now lifts the upper back a little, and
the head stops at what a neck can reach.
Files: scripts/art_assets.gd (_ease_spine), scripts/glance_modifier.gd, data/art.json (characters.spine_ease).
Watch out: spine_ease lists clips by name; add a clip there if its neck kinks the same way. Bosses are left out:
two use the same clip for a pose set by hand (data/boss_looks.json).
Left open: nothing.
