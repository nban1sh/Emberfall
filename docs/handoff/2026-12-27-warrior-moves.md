# The Warrior's moves drawn anew
Account: second
Changed: all 12 Warrior looks (hot blade paths, cuts, torn dust, embers, broken glowing paving, iron plates, crest
shield, red haze). Looks only: damage, timing and areas are as they were. The ribbon behind every class's blade is
now a smooth curve instead of flat corners, and Charge no longer flashes a long white beam.
Files: scripts/warrior_fx.gd (new, `combat.strikes.war`), shaders war_*, style 4 in spell_ground, strike_fx.gd.
Small touches: combat.gd (the Warrior's hit sparks, charge_lands moved to `strikes.war`), spell_fx.gd (one aura color).
Watch out: the Warrior's looks are no longer in strike_fx.gd, which asks `war.play()` first.
Left open: not yet seen on a real graphics card.
