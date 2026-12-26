# Nothing is drawn behind solid walls
Account: second
Changed: in the crypt and near the fort, Godot's occlusion culling leaves out what stands wholly behind rock, the
fort's stone walls and its closed houses. The seal check in the crypt goes through all creatures once, not once for
each sealed stair (2.5 ms twice a second, everywhere in the game).
Files: scripts/crypt_cave.gd (_core), crypt_builder.gd, crypt.gd, fort_square.gd (_core, hides), speed_test.gd,
tests/frame_cost.gd (new "floor=" option), tests/crypt_hidden_check.gd (new).
Watch out: what hides things are sheets that are never drawn, inside the rock and the walls. If a stone wall or a
closed house of the fort gets a window or an opening to see through, leave out its _core call. In the crypt, new
wall looks in crypt_cave.gd LOOKS with deep hollows may need a CORE_IN of their own; crypt_hidden_check tells.
crypt.gd sets the viewport's use_occlusion_culling every frame, so change `leave_out` there, not the viewport.
Godot also leaves out what is further off than the camera's `far`, measured slantwise, so far ground went missing at the
screen's edge. fort_square.gd _keep_far therefore exempts everything over 90 m from the square. In the crypt `far` (170 m)
is longer than any view (150 m); keep it so.
Left open: how much it helps on the GTX 1050. The F10 speed test now has a line for it ("skipping what walls hide").
Deep in the woods there are no walls to hide behind, so only the stutter fix reaches there.
