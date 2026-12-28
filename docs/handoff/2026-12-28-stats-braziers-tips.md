# Stats explained, braziers introduced, tips moved to the middle
Account: second
Changed: the character sheet says what each gear stat gives and every line has a tooltip; the brazier tip is rewritten (new id `braziers`, so everyone sees it once more); tip cards and the crypt's key prompts sit low in the middle of the screen.
Files: scripts/inventory_ui.gd, scripts/lessons.gd, scripts/crypt.gd (prompt label only), data/lessons.json, scripts/hud.gd (big shared file: two lines added to the Help text).
Watch out: stat_about/_per_point repeat the sums in items.gd apply_stats and combat.gd's armor formula. Change both together.
Left open: nothing.
