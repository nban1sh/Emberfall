# Checks that failed by chance, and creatures stuck behind boulders
Account: second
Changed: mob_check, finds_check and stalker_talents_check no longer hang on lucky dice. No limit was moved.
- mob_check: two creatures count as stacked when they stay within half a metre for half a second (15 frames),
  not when they cross paths for a moment (up to 6 frames). Only creatures that aren't fighting count as wandering:
  one that fights a passing adventurer may chase it to its leash.
- finds_check: the number of different names is averaged over 6 rounds of 400 finds. The fights go on past
  8 kits, up to 64, while the answer is too close to call.
- stalker_talents_check: Numbing Brew is measured over 3000 blows instead of 300.
- Creatures now find their way round broad boulders. One that chases someone and gets no nearer for 0.7 seconds, with
  something in the way, looks for a way round (scripts/detour.gd) and walks it. Before, it ran back and forth
  behind the rock for good, or gave up. mob_check sends a goblin and a boar round the two boulders where it happened.
Files: tests/mob_check.gd, tests/finds_check.gd, tests/stalker_talents_check.gd, scripts/detour.gd (new), scripts/combat.gd
(four lines in `_mob_ai`). scripts/main.gd is untouched.
Watch out: a failure of these three checks is now worth believing the first time. The detour only covers ordinary
chases: boss fights, party members and villagers still steer by `_move_toward` alone. Its state is in `m.ex["detour"]`.
Left open: nothing.
