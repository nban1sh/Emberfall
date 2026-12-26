# Four more omens and four more shrine bargains
Account: second
Changed: new omens grudge, heavy_tread, grave_goods, pale_light (data/omens.json); new bargains stone_vow, dry_cup,
robbers_share, borrowed_breath (data/surprises.json). Two bargains cost something other than health.
Files: scripts/omens.gd, scripts/crypt_surprises.gd, one line each in scripts/talents.gd, caster_talents.gd and crypt.gd.
None of the reserved files.
Watch out: a bargain may now have "cost" (words), "buff" (goes on the player's effect) and "rescue". Traps and burning oil
now let a rescue (Guardian Light or the Borrowed Breath) save the player, as other blows did already.
Left open: nothing. The owner approved the numbers on 2026-12-26 (tested with pull_sim and boss_sim).
