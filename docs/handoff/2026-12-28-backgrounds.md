# Origin backgrounds for new characters
Account: second
Changed: the owner asked for this (Dec 28) and picked "a small lasting bonus". Character creation has a Background row:
Soldier (+5% health), Bounty Hunter (+5% silver from loot, chests and crypt rewards, not sales or quest pay), Thrill
Seeker (+10% damage below half health), Specialist (+5% damage to the dead). Captain Vane's first remark and two
people's welcome words change with it. The owner will judge fairness themself, so no fight simulations were run.
Files: data/backgrounds.json and scripts/backgrounds.gd (new), tests/background_check.gd. Small edits to
scripts/main.gd and scripts/hud.gd, and one each in combat.gd, items.gd, crypt_goals.gd, crypt_surprises.gd, quests.gd.
Save format: one new key, "background". Saves without it have no background and play as before.
Watch out: a new creature that is one of the dead goes in "dead" in data/backgrounds.json. Coin gained from a new
source should pass through main.backgrounds.coins(). start_new's background is its last argument, "" for none.
