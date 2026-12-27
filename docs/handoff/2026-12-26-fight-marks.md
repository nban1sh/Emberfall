# Redrawn fight effects (no more plain shapes)
Account: second
Changed: stun streaks (the owner found stars too cartoonish), slow chain, target ring, click marker, warning/omen/vault/elite circles, slam warning, bolts,
level-up, loot beam, trap edges, chips, drops, stones, thrown knives and the thrown cleaver are redrawn.
Files: scripts/fight_marks.gd (new, `combat.marks`), shaders danger_mark / ground_ring / stun_stars. scripts/main.gd
(click marker only). combat, elites, omens, crypt_rooms, boss_fights, items, spell_fx, strike_fx, attack_fx.
tests/fight_marks_look.gd takes pictures of all of them.
Watch out: `_ground_ring`, `_level_pillar`, `bolt_mesh`, `_status_marks` and `MARK_CODE` are gone. A circle from
`elites.disc()` now has a ShaderMaterial: set its "k" (0 to 1) as the time runs out, not albedo_color.
Looks only; no timing, sizes of danger areas or numbers changed.
Left open: nothing.
