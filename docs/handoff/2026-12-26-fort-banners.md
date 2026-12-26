# The fort reacts to beaten bosses
Account: second
Changed: a banner hangs over the fort's square for each part of the crypt whose last boss is dead, and 20 people in
the fort have a line about the newest win they know of. They say it first, then in turn with their own lines.
Files: data/fort_wins.json (banners, poles, lines), scripts/fort_wins.gd, assets/shaders/fort_banner.gdshader, and four
lines in scripts/house.gd, which sets it up and ticks it. No reserved shared file and no save change: it all follows
from `house.slain`.
Watch out: the lines are added to each person's `lines` while the game runs (own ones kept in the meta "own_lines"), so
data/npcs.json stays the place for what they normally say. After loading a save people start with their win line again.
The two poles block the way only while they stand; a guard's round passes 2 m from the left one.
Left open: the owner picked the banners from pictures. The wording of the lines is waiting for the owner's yes.
