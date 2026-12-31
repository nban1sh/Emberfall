# A robot that plays the whole game, and what it found
Account: main
Changed: tests/playthrough.gd plays a new character through every quest, floor and boss by really walking, talking, fighting and loading. tools/play_through.sh runs it for all classes. Bugs it found are fixed and held by tests/robot_finds_check.gd.
tests/trap_scan.gd looks for places to get stuck in: none on 15 floors, in the fort or the woods.
Files: scripts/crypt.gd (_save_deep, reset_dungeon), scripts/items.gd (on_kill), docs/working-fast.md
Watch out: crypt.gd _save_deep now always writes the trip under way. items.gd on_kill is also how chests and urns are filled; those no longer count as kills.
Left open, for the owner: ordinary crypt chests fill again every time the game is loaded, so quitting and loading farms them (the code says this is meant). A boss whose own waiting time has passed is back after loading, in the middle of a trip too.
The robot leaves the puzzles of the hidden rooms alone; crypt_hidden_check covers those.
Memory in use grows by about 10 MB with every load and 70 MB with every five floors cleared. Nobody will notice in an evening; not looked into.
All four classes finished all 73 quests with no script error. The robot fell about 37 times as an Arcanist, 8 as a Stalker and hardly ever as a Warrior or Cleric. It plays an Arcanist plainly and stands close, so that is a hint and not a measurement. The Arcanist's harder stretches and last three floors were played unkillable (god=1).
