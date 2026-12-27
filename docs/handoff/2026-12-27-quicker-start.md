# The start no longer rebuilds the bark shader for every tree
Account: second
Changed: the game reaches the title screen about 4 s sooner on a cloud machine without a graphics card. Looks the same.
Files: scripts/art_assets.gd (`_solid_bark`, new `_keep_shader`).
Watch out: Godot throws a material's shader away when the last material using it changes. Changing a property that
alters the shader (transparency, cull mode, a new texture slot) on each loaded file in turn then builds it again every
time, about half a second here. Keep an unchanged copy alive (`_keep_shader`), or change the materials before any is used.
To find such repeats, run with `strace -f -e trace=openat` and count the files opened under `shader_cache`.
Left open: not measured on the GTX 1050 laptop.
