# Brazier rework: handoff (2026-12-24)

No game code or data has been changed yet. This is the request, what reading the code showed, and a
proposed way to build it. Delete this file when the work is done.

## What Nick asked for
- Exactly 10 braziers on every crypt floor, none in the boss room. (Read as: all 10 are elsewhere.)
- Each brazier still unlit gives that floor's boss about 10% more damage, health and armour, so rushing
  the boss is punished. With all 10 lit the boss is at its normal strength.
- Braziers are hard to find: make them easier to see, place them better, or both.
- On the first visit to floor 1, 5 of 15 braziers were already lit. Nick traced this to the boss room.

## What the code does now
- `data/barrow.json` `light_loop.start_lit_rooms` lists 13 rooms whose braziers start lit: `entry` and
  most boss rooms. Floor 1 has 4 in the boss room and 1 in `entry`, which makes the 5.
- `crypt.gd` `ever_lit()` counts those, and `quests.gd` uses it, so by reading the code Sister Wren's
  `wren_carvings` (light 5 on floor 1) has its brazier objective met at once. Not tested in the game.
- Braziers come from three places: `braziers` in barrow.json, `props` with kind `brazier`, and two beside
  the throne on floor 3, made in `crypt_builder.gd` (after "Two fire bowls flank the dais").
- Counted from the first two only (add 2 on floor 3), total / in the boss room:
  1: 15/4, 2: 15/4, 3: 11/2, 4: 15/4, 5: 15/4, 6: 12/7, 7: 15/4, 8: 15/4, 9: 11/2, 10: 14/4, 11: 14/4,
  12: 15/6, 13: 10/4, 14: 15/4, 15: 3/1.
- `boss_fights.gd` `_lights()` darkens a boss room by hiding the braziers inside it. Replacement lamps
  must be hooked in there, or that move stops working.
- Armour in `combat.gd` is `armor / (armor + 60 + power * 18)`, so double armour is not double toughness.

## Proposed build (Claude's ideas, not reviewed by Nick)
1. Data: one `braziers` list with 10 spots a floor, no brazier props, no `start_lit_rooms`. Choose spots
   that can be seen from as much of the way from the stairs to the boss as possible, spaced apart, clear
   of props, chests, traps, creatures, camps and hidden-room necks.
2. Boss rooms keep their light from something that can't be mistaken for a brazier, such as fire bowls
   hung on chains. They must not be in `cb.beacons`.
3. Unlit braziers: glowing embers in the bowl and a dim light. `main.gd` `_torch_shadows` picks the
   nearest visible lights in `wb.crypt_lights`, so keep the dim ones out of it.
4. Boss bonus: apply it in `boss_fights.gd` `_start()`, from the braziers not `ever_lit()` (Dying Flames
   puts them out again, and that shouldn't count). `reset()` restores health and damage from `full_hp` and
   `base_dmg`; armour needs the same. The gate shuts at the start and no brazier is inside, so the bonus
   can't change during a fight.
5. Show it in the brazier count at the top (`_light_hud`, hidden during boss fights) and on
   `boss_bar.gd`, so it is seen before the player goes in.
6. Old saves: `deep["lit"]` holds ids made from positions ("b" + 2x + "_" + 2y). For each id with no
   brazier any more, light the nearest cold one on that floor. Floors in `deep["lifted"]` stay lit.

## Watch for
- Three bonuses multiply. Run `tests/boss_sim.gd` for every class with 0, 5 and 10 lit before settling
  on 10% each. Nothing has been simulated.
- Brazier quests ask for 3 to 7 on one floor, so 10 a floor is enough.
- Tests that touch braziers: crypt_layout_check, crypt_quests_check, enchants_check, goblin_camp_check,
  omens_check, quit_to_title_check, surprises_check, surprises_sim, crypt_views, boss_fights_check.
  `omens_check` calls `_start_lit()`.
- PR 95 (quality of life) adds a crypt map; braziers the player has been near could be marked there.
- PR 85 redraws the unit frames and the boss bar. PR 88 adds tip cards; this rule needs one.
- The thread "Make early fights harder" (branch claude/project-thread-yq1aeg, said not to be pushed yet at
  13:00 EST) makes a lit brazier heal 15% once a trip. It reads `lit`, `level`, `pos` and `id` of each
  brazier and needs ids to be unique. It assumes 10 a floor and a normal boss once all are lit.
