# Party clicking, stuck companion, shooting through walls, Holy Nova
Account: second
Changed: companions are clicked by their whole body (like monsters); they walk with detour.gd and are brought to you if left behind; they only shoot what they can see in the crypt; Holy Nova heals the party within 8 yards.
Files: scripts/party.gd, scripts/main.gd (a few lines in _click), scripts/hover_tip.gd, data/classes.json, tests/party_follow_check.gd
Watch out: another second-account thread is changing how companions gear up, also in party.gd.
Left open: monsters still notice you through crypt walls (distance only); not changed, it would alter difficulty.
