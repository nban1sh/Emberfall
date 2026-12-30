# Hilde sells a small shelf that changes after every crypt trip
Account: main
Changed: Hilde's list of some 270 goods is now ten rolled pieces (six weapons) for the player's class and level, new after ten
kills in the crypt or a new level. Her weapons beat the last section boss's and lose to the next one's.
Files: scripts/smith_shelf.gd (new), data/items.json (her "shelf" numbers, greeting and notes only), scripts/items.gd (adds
"shelf" to the items save; older saves get one), scripts/finds.gd, scripts/loot_odds.gd (passed), scripts/tempering.gd,
scripts/inventory_ui.gd, tests (smith_shelf_check is new; smith_stock, economy, shop_look follow the shelf)
Watch out: she makes nothing past a section's levels until its last boss is beaten. Her pieces are records like found gear, with
"shelf" set to the level they were made for; Ansgar gets no embers from them. Her list in items.json is now the pool she draws from.
The strength on the smith<n>_ armour only counts for pieces bought before this.
Left open: relics from section 2 on are still measured by the sets as written, so their plain numbers can fall behind her steel (their
power comes on top). Fights were not simulated with gear from the shelf.
