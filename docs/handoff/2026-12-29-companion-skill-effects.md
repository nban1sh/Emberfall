# Companions' skills drawn like the player's moves
Account: second
Changed: a companion's skill draws the player's effect of the same id. No camera shake or blade tint from theirs.
Guard effects (Ironclad, Sidestep) now show on companions too.
Files: scripts/strike_fx.gd (play_for, "by"), scripts/warrior_fx.gd, scripts/party_moves.gd, tests/party_moves_look.gd
Watch out: a move in data/adventurers.json draws whatever classes.json has under the same class and id.
Left open: not seen on a real graphics card.
