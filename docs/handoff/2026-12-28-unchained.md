# Unchained: faster on a swept crypt floor
Account: second
Changed: with nothing of a crypt floor's own left alive, the player has the "unchained" buff (+25% movement)
while on that floor. Worked out from the trip's dead (no save change). Companions match the player's speed.
Files: scripts/crypt_goals.gd, data/crypt_goals.json, scripts/combat.gd speed_mult (buffs may now carry
"stride"), scripts/party.gd (follow speed), data/status_effects.json. No big shared file.
Watch out: speed_mult is also used by monsters; a "stride" buff on one would speed it up too.
Left open: nothing.
