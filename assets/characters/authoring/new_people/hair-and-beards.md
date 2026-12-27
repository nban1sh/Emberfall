# Hair and beards

## Rules from guides
- Get the outline right first, then add locks. Check it from every side ([80.lv, stylized hair](https://80.lv/articles/guide-sculpting-stylized-hair-in-zbrush/)).
- Too many strands look messy and too few look like clay. Do not repeat the same lock side by side (same guide).
- Think big, medium, small. A bun is a ball with the hair's flow over it. A braid is a tube filled with overlapping
  pieces from alternate sides ([Clip Studio tips](https://tips.clip-studio.com/en-us/articles/5994)).
- Hair grows up and out, so leave space above the skull. Layer simple chunks, then add a few loose strands
  ([hair notes](https://publish.obsidian.md/turtle-brownie/Resources/Resources+Files/Tutorials/Tips+for+Drawing+Hair)).
- Hair tied back follows the hairline exactly, and a tail is thinnest at its band. Long straight hair is flatter on top.
  Curly hair has the most volume ([Tuts+](https://design.tutsplus.com/tutorials/what-you-need-to-consider-when-drawing-hairstyles-from-scratch--cms-23779)).
- Wavy locks end in points and should not run parallel ([Tuts+](https://design.tutsplus.com/tutorials/how-to-draw-hair-step-by-step--cms-28970)).
- Beards: follow the growth direction, thicker and curlier than head hair, about three layers, each lighter than the
  last ([80.lv, hair and beards](https://80.lv/articles/making-hair-and-beards-for-aaa-games/)).

## How ours is built (`hair.py`, `styles.py`)
- `cap()` is the close hair over the skull. `lock()` adds one big carved leaf with a ridge along a drawn line.
- `front()` finds the hairline and `skin()` finds a point on the head, so locks start in the right place.
- `styles.py` holds every style by its number in the game. Try one in clay with `python3 sv.py male hair /tmp/x.jpg 2,5`
  (or `beard`), then build only that one with `python3 build.py new male hair:2,5` (`hair:b6` is beard 6).
- Useful pieces there: `hang()` a lock that falls free, `drawn()` hair pulled to one point, `plait()` a braid, `bun()`,
  `wisp()` a loose lock at the face, `tuft()` a short lock that lifts off, `rows()` for beards.
- The game's list is: 1 Swept back, 2 Tousled, 3 Fringe, 4 Side swept, 5 Topknot, 6 Bob, 7 Ponytail, 8 Braid, 9 Long,
  10 Crest, 11 Shaved sides, 12 Curls. 0 (Shaved) and 13 (Bald) have no model.
- Beards: 1 Full, 2 Goatee, 4 Moustache, 5 Short, 6 Long, 7 Braided, 8 Chops. 3 (Stubble) is only painted.
- Each beard is written eight times, once pushed to fit each face. A beard does not follow an opening jaw yet.
- Hair is on the head bone only, so long tails do not swing yet.

## What went wrong on the way
- Tousled hair made of equal tufts looks like an artichoke, and lifted tips stick out too much for the owner's taste. What
  works: three layers of slim locks from the crown, each layer shorter, close to the head, each bent its own way.
- Curls made as separate balls or spirals were "crazy". What works: the same three layers, but each lock runs in an S and
  its round tip tucks under. Hair grows outward from the crown and curls flow into each other
  ([Games Artist](https://gamesartist.co.uk/curly-hair-ls/)). Both use `layer()` in `styles.py`.
- A front lock more than about 1 cm off the forehead looks like the peak of a cap from the side.
- A lock whose last two control points fold back crumples at the tip.
- The woman's old high ponytail was number 1 for a while. It is now 7, and 1 is loose hair thrown back.
