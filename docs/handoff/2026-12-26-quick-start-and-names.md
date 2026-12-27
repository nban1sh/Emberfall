# Early key presses, steadier names, a faster start, frames and tidying
Account: second
Changed:
- A press up to 0.4 s before an ability is ready is remembered and used the moment it can be (combat.gd `press`, `EARLY`).
  Checks and simulators that call `combat.use_ability` get no such help, so balance numbers mean the same as before.
- Names over people, creatures and adventurers go through scripts/name_tags.gd (new; it took over main.gd's
  `_declutter_labels`): the same size on screen from 9 m inward, fading right by the camera, stacked when they would overlap.
- The ground's colours and the plants' places are kept in user://world_cache.bin (scripts/world_cache.gd, new). Floor 1's
  walls start being worked out before the woods (crypt_builder.gd `head_start`).
- The message box has a painted frame; Group, Help, Running, Graphics, UI and Menu have icons, borrowed from the abilities.
- Removed: functions nobody called (such as world_builder.gd `_barrow_*`), three copies of `_blocked` (now combat.gd
  `refuse_now`), UPDATE-*-README.txt, emberfall-update-9.zip and data/barrow.json.txt.
Files: scripts/main.gd (small: a preload, `head_start`, the name tags, `press`), scripts/hud.gd (the box, the icons, `show_title`
removed), combat.gd, crypt_builder.gd, world_builder.gd, enchants.gd, talents.gd, tempering.gd. The owner asked for this.
Watch out: `_terrain` and `_vegetation` are skipped when the kept copy fits. Its key covers the files in world_cache.gd `FILES`
and the plants' meshes. If either comes to depend on another file, add that file there, or the woods will be out of date.
A new label over someone should be `e.label`, so that it is sized with the rest.
Left open: an exported game has no source files to make the key from, so it works the woods out at every start.
