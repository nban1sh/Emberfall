# Trees fade instead of pushing the camera in
Account: second
Changed: trees between the camera and the player fade out (their shadows stay). The camera only comes in for rocks, walls, buildings, the ground and ceilings.
Files: scripts/tree_fade.gd (new), scripts/main.gd (camera only; the canopy index is gone), tests/tree_fade_check.gd
Watch out: a faded tree is taken out of its MultiMesh (scale zero) and drawn as two MeshInstance3D children of it until the view clears. Call main.tree_fade.reset() before keeping or reading a forest MultiMesh. Tree tiles (TR) no longer stop the camera.
Left open: nothing.
