# Fallen party members
Account: second
Changed: the owner decided (2026-12-28): a fallen party member stays down until you help them up (use key
beside them, hold still 4 s) or the fight ends; up at half health. No more 30 s timer in your party, no
permanent death, gear is never lost and they still get their loot roll while down. Fallen people (you too)
now play the death clip and lie still.
Files: new scripts/party_revive.gd; party.gd; party_gear.gd; data/adventurers.json (revive_* numbers).
Small main.gd change: interact() tries party.pick_up first, and the player's death pose.
Watch out: a companion who is `dead` and `in_party` is no longer revived by `respawn_at`.
Left open: the Help page (hud.gd) doesn't mention it; a message and the label above the body do.
