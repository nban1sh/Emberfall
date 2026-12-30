# A bounty board in the fort, and side quests in turquoise
Account: main
Changed: the owner approved both, with their numbers, on Dec 30. The notice board in the square offers three crypt contracts, one taken
at a time: a named elite that is only there for its contract, or something lost to bring back. Pay is twice the floor's side goal (42 to
246 silver), collected at the board. No experience or gear for it. New ones after each crypt trip. Every quest that isn't main story
(quests.gd is_main) is turquoise in the log, the tracker, on both maps, in the talk window and over heads; the story stays gold.
Files: new scripts/bounties.gd, bounty_ui.gd, data/bounties.json, tests/bounties_check.gd. Touched: main.gd (setup, save key
"bounties", interact), hud.gd (colours), quests.gd, combat.gd (two lines), crypt.gd, omens.gd, guide.gd, hover_tip.gd, journal_ui.gd, lessons.
Watch out:
- The contract under way is a quest with the id "bounty" in qs.by_id and main.quests, but it is not in qs.list. qs.active() adds it.
- m.ex["bounty"] keeps the hunted elite from coming back once dead. It has no spawn key, so side goals and Unchained don't count it.
- A person's mark is worked out in npc_marks() only; npc_mark() asks it.
Left open: the hunted elites are as strong as any elite with that floor's most powers. The fights were not simulated.
