# Checks that failed by chance
Account: second
Changed: mob_check, finds_check and stalker_talents_check no longer hang on lucky dice. No limit was moved.
- mob_check: two creatures count as stacked when they stay within half a metre for half a second (15 frames),
  not when they cross paths for a moment (up to 6 frames). Only creatures that aren't fighting count as wandering:
  one that fights a passing adventurer may chase it to its leash.
- finds_check: the number of different names is averaged over 6 rounds of 400 finds. The fights go on past
  8 kits, up to 64, while the answer is too close to call.
- stalker_talents_check: Numbing Brew is measured over 3000 blows instead of 300.
Files: tests/mob_check.gd, tests/finds_check.gd, tests/stalker_talents_check.gd
Watch out: a failure of these three is now worth believing the first time.
Left open: a real bug in the game, for the main account (it is in the chase code, `_move_toward` in
scripts/main.gd and `_mob_ai` in scripts/combat.gd). A creature can fail to get round a wide boulder. Put the
player at tile (253.5, 198.2) and a Goblin Skirmisher at (253.5, 194.5): it runs back and forth behind the rock
for as long as you like, and never arrives or gives up, because `chase_stuck` only counts standing still. A boar at
(233.0, 17.6) with the player at (233.2, 19.4) stands still behind a rock and gives up after 3 seconds. mob_check
allows one such creature a run, as before.
