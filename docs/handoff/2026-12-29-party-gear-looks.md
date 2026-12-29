# Companions' gear shows on them; right-click a frame to see it
Account: second
Changed: earned gear is drawn on each adventurer (own face and clothes stay where nothing is worn). Right-click a
party frame opens their gear list.
Files: main.gd (the gear part of `look_in` is now `dress_in` and `fit_moves`, same behavior for the player);
party_gear.gd (`look_of`, `redress`); party.gd.
Watch out: an adventurer's model is rebuilt when their gear changes, so don't keep references into e.m.
Left open: nothing.
Also fixed: `preview_look` did not accept the background that hud.gd passes (since 055014e), so the figure in
character creation stopped updating. PR 255 is merged in.
