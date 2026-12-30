# Fix the four checks that failed on main
Account: main
Changed: the spellbook no longer lists the Mana Draught for Warriors and Stalkers (the one real fault, found by
action_bar_check). The other three were checks left behind by the game: surprises_check counted the Unchained buff as
a bargain's; boss_fights_check let a companion's Shield Bash freeze the mark it was timing; fort_aesthetics_check
took a narrow gap between the inn's bench and the stable rail for a closed pocket.
Files: scripts/action_bar.gd, four tests
Watch out: a boss's marks stop counting while it is stunned, so companions only start walking out once the stun ends.
Left open: surprises_check once said "a dead prisoner is still led" (1 run of about 15). Not reproduced or explained.
