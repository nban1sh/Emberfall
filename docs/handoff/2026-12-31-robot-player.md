# A robot that plays the whole game, and what it found
Account: main
Changed: tests/playthrough.gd plays a new character through every quest, floor and boss by really walking, talking, fighting and loading. tools/play_through.sh runs it for all classes. Bugs it found are fixed and held by tests/robot_finds_check.gd.
Files: scripts/crypt.gd, scripts/items.gd
Watch out: crypt.gd _save_deep now always writes the trip under way. items.gd on_kill is also how chests and urns are filled; those no longer count as kills.
Left open: under way
