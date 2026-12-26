# Starting point for two accounts
Account: main
Changed: added these shared notes (rules in CLAUDE.md, "Two Claude accounts work on this game").
Files: CLAUDE.md, docs/handoff/

## Where the game is (main at pull request 168)
- Godot 4.8, desktop first. Title screen with What's New, four classes to pick (the Ranger is hidden, its files stay).
- The woods, Fort Aldmere (with a bank and the player's own house) and the crypt: 15 floors, levels 4 to 20, cap 50.
- 86 checks (`tests/*_check.gd`), run with `tests/run_all.sh`.

## Watch out
- The target PC is a GTX 1050 laptop. The aim is at least 30 frames a second without making anything look worse.
  Measure with `tests/frame_cost.gd` against main, never by the frame rate of a software renderer.
- After pulling new art, Godot has to finish importing before pressing F5, or the game half loads.
- Saves must keep loading. If the map layout moves, raise `MAP_VERSION` in `scripts/main.gd`.
- Ask for an action, never a key (`scripts/keys.gd`).
- Original game only: no names, moves or art from World of Warcraft or any other game. No ice theme.
- A new system players must learn needs a tip card. NPC lines should sound like people talking.
- Some packs may not be redistributed on their own (see CREDITS.md).
- To run the checks: get Godot 4.8 for Linux (the godotengine releases on GitHub), import once with
  `godot --headless --path . --import` (several minutes), then `GODOT=/path/to/godot tests/run_all.sh`
  (about 20 minutes, four at a time).
- `mob_check`, `finds_check` and `stalker_talents_check` sometimes fail by chance. Run a failure again before blaming a change.

## On hold until the owner says otherwise
The Druid class, and anything past floor 15 (endless floors, the mountain zone with the dwarves).

Left open: the README is out of date (it still says slice 7 and ten quests).
