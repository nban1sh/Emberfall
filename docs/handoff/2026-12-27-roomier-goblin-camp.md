# Sourroot Camp made roomier, its stuck children and jumping names fixed
Account: second
Changed: the camp's cave on floor 7 has 135 tiles of floor instead of 85 (the gate, the tunnel and the waystone stay). Same goblins, same quests, no monsters moved. People on a round (npcs.json patrols) wait behind someone walking the same way, so they no longer end up inside each other. Stacked names keep their order until one is clearly nearer, slide to a new height, and are measured from where they belong. A waystone's name keeps its size on the screen too (`NameTags.steady`).
Files: `scripts/main.gd` (small: `walkers`, `WALK_GAP`, `_behind_walker`), `scripts/name_tags.gd`, `scripts/crypt.gd` (one line), `art-src/sourroot/dress_camp.py`, and from it `data/barrow.json` (halls, coffins, props, camps), `data/npcs.json`.
Watch out: change the camp in `dress_camp.py` and run it, not in `barrow.json`. All floor from before is still floor, so the map version is unchanged; a save where something stands now is moved to the nearest open ground on loading.
Left open: nothing.
