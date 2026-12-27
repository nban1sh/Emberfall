# Steady lights in the fort
Account: second
Changed: Torch shadows and the lamps inside the fort's buildings fade in and out over 0.6 s. They used to snap as
the player walked, about once every 5 m, which looked like flickering from far back. Still at most four shadows.
Files: scripts/torch_shadows.gd (new, taken out of main.gd), scripts/main.gd (_torch_shadows, and two lines in
_animate_props; the owner asked for this fix), scripts/fort_square.gd (tick), tests/steady_lights_check.gd (new)
Watch out: `fort.tick` now needs the frame's time. A lamp's "share" meta (0 to 1) scales its light. Don't set
shadow_enabled on torches yourself; torch_shadows.gd does it.
Left open: nothing.
