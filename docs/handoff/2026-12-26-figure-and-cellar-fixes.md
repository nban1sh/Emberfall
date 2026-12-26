# Four small fixes: the wooden figures and the cellar chest
Account: second
Changed: dressing a figure in a set fills both hands for a Stalker and prefers two different rings; gear can be
dragged off a figure into the bags; the bank window closes when the player leaves the cellar.
Files: scripts/mannequins.gd, scripts/house.gd, scripts/inventory_ui.gd, tests/house_check.gd. Also the eight
.gd.uid files that Godot makes on import and main was missing.
Watch out: a figure's box takes any gear in any slot. Take pieces off with mannequins.gd take(), never with
storage.move() to a chosen bag slot: that can put greaves in the helmet's place, and they are lost on loading.
Left open: nothing.
