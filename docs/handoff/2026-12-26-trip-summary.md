# A card that sums up a crypt trip
Account: second
Changed: coming out of the crypt shows a small card on the left: floors visited and cleared, bosses beaten, creatures
slain and the best piece of gear found. It never shows in a fight, over a window or during a talk, and leaves by itself.
Files: scripts/trip_summary.gd (new), scripts/omens.gd (calls to it), scripts/items.gd (one line in `_pop`),
tests/trip_summary_check.gd. main.gd and hud.gd are untouched.
Watch out: the crypt save's "trip" has a new key, "tally". Older saves load without it. A floor counts as cleared when none
of its own creatures (barrow.json "spawns") is alive. Gear counts as found when items.gd `_pop` announces it inside the crypt.
Left open: nothing.
