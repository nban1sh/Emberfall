# Daytime shadows shimmering in town
Account: second
Changed: the sun and moon now turn in 1 degree steps (one every 3.3 s) and rest between them; colour and brightness still change smoothly.
Files: scripts/day_night.gd, data/lighting.json (sun_shadow.step_degrees). None of the big shared files.
Watch out: a shadow map redrawn from a slightly new angle every frame moves every shadow edge. Don't go back to turning the sun each frame.
Left open: not tried on a real graphics card.
