# Difficulty check on all 15 floors, and what it changed
Account: main
Changed: every floor and boss was simulated with all 8 specializations. Red Harvest gives back 12% health (was 6%). Gutmaw's
ledge lasts 20 s (16) and each dead one left feeds him 5% (8%). Blows: Keeper Hollis 1.12 to 0.99, Cinderhulk 1.46 to 1.28,
Brannoc 0.77 to 0.89, Skrag 0.71 to 0.82. Ordinary creatures ("mob_dmg"): floor 3 1.23 to 1.72, floors 4 to 6 25% up.
Files: data/classes.json, data/bosses.json, data/barrow.json (level_info "mob_dmg" only; no layout), tests/boss_sim.gd, pull_sim.gd,
floor_run_sim.gd
Watch out:
- Run floor_run_sim and pull_sim with kit=all. Without it the Arcanist stands still and never uses Frost Nova, which is
  where "Arcanists use far more draughts" came from: with it they use about none.
- Monsters needing to see the player changed no pack: every creature within 6 m of another also sees it.
- New options: gear=shelf (Hilde's shelf), mates_gear, tune, feed, help, party_hp, numb, evis, sight.
Left open: companions fall in nearly every hard boss fight and, for an average player, don't make those bosses easier than going
alone. Average Arcanists and Stalkers mostly lose to the Pale Huntsman; careful ones always win. Nothing was changed for either.
