# The other three classes' moves drawn anew
Account: second
Changed: all 38 looks of the Arcanist, Cleric and Stalker, in the manner of the Warrior's. Looks only: damage, timing
and areas are as they were. Most used one plain tube of light. Shields that soak up damage are now panes of blue
glass (Arcanist) or golden scales (Cleric), also on companions. Hit sparks take the color of the player's class.
Files: scripts/light_fx.gd (Cleric) and scripts/shade_fx.gd (Stalker), both new and held by `combat.strikes`; the
Arcanist's stay in spell_fx.gd. Shaders light_*, ward_shell, arcane_rift, fire_pillar; strike_ward and spell_flames
rewritten; spell_ground style 0 (frost) redrawn and style 5 (seal of light) added; spell_ice has "veins" for real ice.
Small touch in combat.gd: impact_fx.
Watch out: the seal has the ring of chain from the emblem. spell_flames is also the burning oil in the crypt.
spell_beam stays for loot and level-ups. tests/spells_look.gd no longer counts the crypt's own fires as leftovers.
Left open: not yet seen on a real graphics card.
