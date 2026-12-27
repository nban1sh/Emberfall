# Two new draughts and side goals in the crypt
Account: second
Changed: the owner approved both, with their numbers, on Dec 26.
- Stoneskin Draught (25% less damage for 12 s) and Emberfire Draught (15% more damage for 20 s), 10 silver each at Pell,
  Marta and Rikket. They share the Healing Draught's 30 s wait.
- Each floor offers one side goal a trip: the boss without a marked attack wounding you, the boss without a draught, or
  everything on the floor killed. It pays coins (21 silver on floor 1 to 123 on floor 15) and one of the new draughts.
  No gear and no loot luck, on purpose.
Files: data/items.json (reserved: two items and three shop lists), scripts/items.gd, scripts/omens.gd, scripts/hurt_log.gd,
scripts/inventory_ui.gd (one line), data/status_effects.json. New: scripts/crypt_goals.gd, data/crypt_goals.json,
tests/crypt_goals_check.gd. main.gd, hud.gd and the save format are untouched.
Watch out:
- An item with "use": "draught" and a "buff" is all another draught of this kind needs. items.is_draught() is true for all.
- The crypt save's "trip" has a new key, "goals". Older saves load without it.
- "Untouched" reads the boss fight's st["struck"], which boss_sim.gd used alone before.
- A floor whose creatures give no experience any more offers no goal. Sealed bosses are left out of the draw and the count.
Left open: when the wait is over, only the Healing Draught's place on the bar flashes (hud.gd, left alone).
