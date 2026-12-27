# Move Interface
Account: second
Changed: the game menu has "Move Interface". The game pauses and each piece of the screen (you, target, map, quest
list, chat, buttons, action bars, group, loot messages) gets a box to drag. Lock keeps it; Standard Layout undoes it.
Files: scripts/ui_layout.gd (new), hud.gd (menu button, "layout" window, _under_map), tests/ui_layout_check.gd (new).
Places are kept per computer in user://emberfall_layout.json, not in the save.
Watch out: a moved control carries meta "moved" (how far). Code that sets the offsets of one of these pieces again
while playing must count it, as hud._under_map does. A new piece of screen goes in UiLayout.pieces().
Left open: boss bar, cast warnings, banners and speech stay where they are.
