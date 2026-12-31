# Working faster on the game
What earlier work found out the slow way. The scripts named here have their options in their first lines.

## The usual order
1. `tools/start_work.sh`. Read the notes it lists that are near your work.
2. First commit, draft pull request.
3. Change something, then `tools/check.sh`. After a fix, `tools/check.sh failed`. Don't rerun what passed.
4. If it can be seen: `tools/pictures.sh vs origin/main <picture script> <options>`, and look at the one sheet.
5. `tools/pr_notes.sh <topic>`, fill in both files, commit, `tools/ready.sh`.
6. Before a merge the owner asked for: `git merge origin/main`, `tools/import_game.sh`, `tools/ready.sh`, `tools/check.sh`.

`tools/check.sh all` takes 20 minutes or more, so keep it for fights, the map and the save format.

## Checks
- A check that fails may have failed before your change. `tools/second_copy.sh /tmp/other origin/main`, then there
  `OUT=/tmp/checks-main tools/check.sh only <check>` tells you.
- Some checks need a fixed clock (`--fixed-fps 30`). `tests/run_all.sh` knows which; a check started by hand without it
  can fail for no reason. Add a new one that needs it to the list there.
- Four checks at once is right for 4 processors and 15 GB. With pictures or a second run going at the same time, checks
  that count real seconds can fail. Rerun such a check alone before believing it.
- `waystone_check` ends by killing itself. That is a pass if its log says `[way] PASS`.
- A new check: `tests/<topic>_check.gd`, exit code 1 on a fault. Name it after the script it covers, and
  `tools/check.sh` finds it.
- After a big change, `tools/play_through.sh` plays the whole game as each class by really walking and fighting, and
  prints what went wrong as `[ODD]` lines. A class takes about 2 hours and 2.5 GB, so run at most four. It saves a copy
  after every quest: start again from one with `from=<folder>` instead of from the beginning.
- `tests/trap_scan.gd` looks for places a player can get into and not out of (`-- floors=0,3`; 25 seconds a crypt floor).

## Pictures
- The picture scripts are `tests/*_look.gd`, `*_film.gd`, `*_views.gd` and `*_lineup.gd`; `tools/pictures.sh` alone lists
  them. Look for one that fits before writing another.
- A script that builds only what it shows takes seconds; one that starts the whole game can take ten minutes. While it
  waits, set `root.disable_3d = true` or a small `root.scaling_3d_scale`, as `tests/crypt_views.gd` does.
- One run at a time. Three at once ran out of memory, and so did two of `tests/frame_cost.gd`.
- Milliseconds on a machine without a graphics card say nothing about the owner's. Compare the draw counts from
  `tests/frame_cost.gd`. Real frame rates come only from F10 on the owner's computer.

## Files
- Commit the `.uid` of every new script and the `.import` of every new model, picture or sound. Godot makes them on import.
- "Can't open" lines about FBX and PNG paths during an import are harmless.
- Don't call an art file unused because no script names it: many paths are put together in code.
- After a pull with new art, the owner lets Godot finish importing before pressing F5.
