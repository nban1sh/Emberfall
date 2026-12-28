# Where the player comes from, and the dead at the ruins
Account: second
Changed: the owner chose this (Dec 27). Captain Vane asked the capital for a platoon because of wolves, Brother
Aldous wrote that the dead are stirring, and the capital sent only the player. The words of the first quests build
toward the crypt. Quest ids, goals and rewards are the same, so saves are not touched. Three skeletons (level 3, 60%
health) climb out of the ground the first time "What the Wolves Ran From" brings the player to the Forgotten Sanctuary.
Files: data/quests.json (words, "class_line" on welcome, "rise" on north_hill), data/npcs.json (two greetings),
scripts/quests.gd (text_of, _rise), scripts/combat.gd (grow_in, taken out of _respawn). One line each in scripts/hud.gd
and scripts/journal_ui.gd (they show a quest's text through text_of) and scripts/main.gd (the first chat line).
Numbers: the owner asked for two or three. In tests/forest_sim.gd fights at level 3 in usual gear every class won 12
of 12 alone, losing 31 to 49% of its health (two wolves: 27 to 48%). At full health the Arcanist lost 4 of 12.
Watch out: show a quest's text with qs.text_of(q), not q["text"], or {class} shows up in it. The risen skeletons
are not in the save: leaving the game in the middle of that fight ends it.
Left open: a short opening movie for new characters (riding in, a flight over the woods and the fort to the crypt).
The owner wants to see still pictures first.
