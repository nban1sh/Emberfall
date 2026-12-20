EMBERFALL UPDATE 6 (install AFTER update 5)

Install
1. Install update 5 first and check it runs.
2. Close Godot. Unzip emberfall-update-6.zip into Documents\Emberfall\game and let it replace files.
3. Open the project in Godot 4.8 and press Play. No new art to import.

What changed
- Old Pell, the woodcutter, now holds the farm axe from the Props Tools Fencing pack while he chops.
- Two women work the farm: Mara Aldmere (planting) and Elsie (watering). They use Polytope's free
  female body in plain cloth clothes. The male farmers are unchanged.
- Mountains now ring the map beyond the forest, with grass at the foot, bare rock above and pale
  tops on the tallest. They are scenery only: you can't walk to them. On the Low graphics setting
  the far ones may be cut off by the shorter view distance.
- Goats and chickens no longer stand frozen. Chickens peck, turn and hop a step; goats graze,
  turn and shuffle about the pen.
- The Dire Wolf now falls when it dies: its legs slow, it tips onto its side and settles with a
  small rock, instead of freezing mid-stride and rolling over.

Files in this update
scripts/world_builder.gd, scripts/main.gd, scripts/models.gd, scripts/art_assets.gd,
data/art.json, data/npcs.json

Still to do
- Boar: waiting for a free boar model download.
- Goats and chickens have no real animation clips; this is code-made motion.
