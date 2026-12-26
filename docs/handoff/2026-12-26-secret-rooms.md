# New kinds of hidden rooms
Account: second
Changed: 15 of the crypt's 30 hidden rooms are something new. Each section has one candle puzzle and one trapped vault
(both were treasure rooms) and one ghost with a bargain (was a cursed chest). No room moved and no room id changed.
Files: data/secrets.json, scripts/crypt_secrets.gd, scripts/crypt_rooms.gd (new), art-src/crypt-secrets/place_secrets.py,
data/lessons.json (the hidden rooms tip), tests/secrets_check.gd. In scripts/hud.gd, one sentence in
the Help page text about pale blue walls (the owner agreed to it).
Watch out:
- A room's id ("treasure_5", "cursed_7") no longer says what is in it: ask its "kind". Saves hold the ids.
- The crypt save's "uncursed" list now means "this room's chest has been won", for all four sealed kinds.
- The puzzle chests' loot tables (puzzle_1 to puzzle_5) are made from secret_1 to secret_5 when the game starts
  (crypt_rooms.gd setup), so they aren't in items.json.
- Run place_secrets.py with `--keep`. Without it the rooms move, because the floors have changed since it was last run.
- Merging main after PR 180 met one conflict, in data/lessons.json: the hidden rooms tip is from this branch and the
  shrine tip under it from PR 180.
