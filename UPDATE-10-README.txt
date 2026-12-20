Emberfall update 10

Install updates 7, 8 and 9 first. Then:
1. Close Emberfall and Godot.
2. Unzip this file into Documents\Emberfall\game (the folder that holds project.godot).
   If Windows asks, choose "Replace the files in the destination".
3. Open the project in Godot 4.8 and press Play.

What is new
- Quests: open objectives show as gold circles on the minimap and the big map (where to hunt,
  gather or go), and a gold ? marks the person to hand a finished quest in to.
- Forest fights: boars charge and gore, wolves bite to make you bleed, and the Thornwatch Alpha
  slams the ground (step out of the red ring) and howls for wolves at half health.
- Weapons sit in a closed fist: the handle runs through the hand, the thumb curls over the index
  finger, axes are held on the handle with the blade facing out, and the Rusty Dirks and
  Whisper Blades are no longer upside down. Bows keep their upright hold.
- Grass and ground: softer, fuller grass that grows in patches with drier yellow spots, flower
  drifts of one colour, fallen twigs and leaves under trees, and far grass sinks away at the
  edge of the grass distance instead of popping.
- The pond is deep blue-green instead of pale white.

Settings in data files
- data/art.json "weapons": grip_along, grip_palm_m, grip_tilt_deg (where the handle sits in the
  fist), fist_thumb_* (the thumb), kinds.axe.head_x (axe blade direction).
- data/art.json "nature" "grass_colors": root, tip and dry colours of the grass.
- data/items.json look "weapon_flip": true turns a weapon that is held by the wrong end.
