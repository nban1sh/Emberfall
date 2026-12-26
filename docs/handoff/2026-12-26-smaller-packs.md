# Smaller packs in the crypt, and two bosses that hit less hard
Account: second
Changed: the owner chose these after a difficulty report on all 15 floors (Dec 26).
- 48 creatures on floors 2, 7, 8, 9 and 13 have new homes, up to about 13 m away. None were added or taken out.
- Floor 1's ordinary creatures hit 15% less hard ("mob_dmg" 1.07 to 0.91).
- Mother Wrack ("dmg" 1.25 to 1.06) and Cinderhulk (1.72 to 1.46) hit 15% less hard. Their health is the same.
- tests/floor_run_sim.gd let dead creatures get up again on top of the player, so it showed far too many deaths
  and draughts. They now stay dead, as in the game.
Files: data/barrow.json ("spawns" and floor 1's "mob_dmg"; no walls, rooms or doors), data/bosses.json,
tests/floor_run_sim.gd, tests/crypt_layout_check.gd (at most four homes within 6 m on those five floors).
Watch out: 6 m apart is not enough to split a pack. Creatures also notice the player by themselves from about 8 m,
so the split groups stand 9 to 12 m apart. Anything tuned with floor_run_sim before this is worth measuring again.
Left open: Gutmaw is still hard for Stalkers, and Arcanists and Assassins use far more draughts than the other
specializations. The owner has seen both and nothing is decided.
