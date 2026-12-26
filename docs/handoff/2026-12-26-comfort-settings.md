# Comfort settings: camera shake and danger colors
Account: second
Changed: Settings has a camera shake switch and three sets of danger colors (standard, red-green, blue-yellow).
Standard looks as before. Both are kept in the settings file, not in the saves.
Files: scripts/comfort.gd (new), scripts/main.gd (four lines, the owner asked for this: a preload, shake(),
_load_settings, _save_settings), scripts/settings_ui.gd, attack_warning.gd, boss_fights.gd, combat.gd, elites.gd, omens.gd.
Watch out: anything new that marks danger on the ground should take its color from `Comfort.ground(own_color)`, and
safe spots from `Comfort.color("safe")`. Shake the camera only through main.shake(), or the switch won't stop it.
Merged with main (171, 174): one conflict at the top of scripts/combat.gd, where both sides added a preload. Both are kept.
Left open: the dots on the small map (scripts/hud.gd) still use the usual red and yellow.
