# Party members earn and keep their own gear
Account: second
Changed: each companion in the party gets their own roll from kills and chests (set pieces from bosses too),
wears upgrades and keeps them. Their strength is their own gear levels, never under half the player's.
Group Finder has a Gear button per adventurer.
Files: new scripts/party_gear.gd; party.gd; finds.gd (`wearer`); items.gd. Save format: items now holds
"party_gear" {adventurer: {slot: item id}}; old saves load with none. main.gd untouched.
Watch out: rolled pieces companions wear are kept in the save's "finds" through party.gear.held().
PRs 244 and 245 are merged into this branch; the checks were re-run after.
Left open: their appearance does not change with their gear.
