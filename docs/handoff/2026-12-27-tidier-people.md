# Three flaws on the people
Account: second
Changed: the armpit no longer folds into a dark nick when an arm reaches forward (arm and chest share their skin weights
over a wider area). The hem of the underclothes is now drawn from the distance to it, so it is a clean line. An open mouth
has a dark pocket and a row of teeth instead of red threads between the lips.
Files: assets/characters/people (heads, bare bodies, painted sheets), assets/characters/polytope/pt_armor.gdshader, builder
in assets/characters/authoring/new_people (build.py, body.py, face_moves.py).
Watch out: the blue channel of body_*_paint.png is now the distance to the hem (half is the edge, full is 1 cm inside),
not a plain mask. It must go together with this version of pt_armor.gdshader.
Left open: nothing in the game opens a mouth yet, so that fix only shows once expressions are played.
