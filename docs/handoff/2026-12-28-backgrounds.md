# Origin backgrounds for new characters
Account: second
Changed: the owner asked for this (Dec 28) and picked "a small lasting bonus". Character creation has a Background row:
Soldier (+5% health), Mercenary (5% faster basic attacks and casts), Thrill
Seeker (+10% damage below half health), Specialist (+5 points of critical chance; the owner didn't want a bonus
against the dead only). Captain Vane's first remark and two
people's welcome words change with it. The owner will judge fairness themself, so no fight simulations were run.
Files: data/backgrounds.json and scripts/backgrounds.gd (new), tests/background_check.gd. Small edits to
scripts/main.gd and scripts/hud.gd, and one each in combat.gd and quests.gd.
Save format: one new key, "background". Saves without it have no background and play as before.
Watch out: start_new's background is its last argument, "" for none.
