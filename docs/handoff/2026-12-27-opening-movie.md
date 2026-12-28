# The opening movie
Account: second
Changed: the owner asked for this (Dec 27). After character creation the game plays about 40 seconds: words on black,
the player's own character riding up the forest road, a flight over the trees and the fort, the crypt's door at dusk,
and back to the player. Any key or click skips it. Only a character just made sees it.
Files: scripts/opening.gd (the whole movie), scripts/ride_pose.gd (sitting on a horse), scripts/main.gd (var movie: while
it is set, _process runs the movie in place of the game and _save does nothing; _tick_others is taken out of _process),
scripts/hud.gd (starts it after start_new), data/audio.json (hoof, chapel_bell), assets/audio/opening/bell.ogg
(built by art-src/opening/bell.py), tests/opening_check.gd.
Watch out: start_new does not play it, the button in character creation does, so checks are not held up. The flight goes
by tiles (FLIGHT and ROAD in opening.gd): if the road, the gate or the keep moves, or trees are planted along the south
road, look at it again. The saddle, blanket and reins are made in opening.gd and follow the horse's "spine.1" bone.
Left open: how fast the flight over the woods runs on the owner's laptop.
