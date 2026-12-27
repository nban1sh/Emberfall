# Some bosses turn on another party member
Account: second
Changed: Gutmaw, the Hollow King, Gorrak and two deeper bosses have "fixate" in data/bosses.json: now and then they leave whoever holds them and go for another of the party for a few seconds. Never when the player is alone.
Files: scripts/boss_fights.gd, data/bosses.json, tests/boss_sim.gd (fixate=, "fell"), tests/boss_fights_check.gd
Watch out: threat is not changed; `_target` returns the picked one while it lasts. It only starts between a boss's moves.
Left open: the owner has not yet OK'd which bosses or the numbers. Do not merge before that.
