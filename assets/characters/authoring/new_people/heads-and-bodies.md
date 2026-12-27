# Heads and bodies: what we learned

## Start from real anatomy
Heads built from formulas failed four times ("alien looking", "lumpy"). Real shapes pushed gently toward the game's
style worked on the first try. Do not go back to building a face from balls and curves.

## Faces
- Eyes too big, puffy or high cheeks and sharp angles were each turned down. Small, plain features read better.
- All eight faces share one mesh, so one painted sheet and one set of expressions fits all of them.
- A smile that only pulls the mouth corners up looks creepy. The cheeks and lower eyelids must move a little too.
- Closed headgear uses a `Masked` shape that draws nose, lips and chin in.

## Bodies
- Turned down: arms too big, neck too long, calves too big, a sunken chest, a bust like two balls.
- The bust should slope down from the collarbone and be fullest low. The numbers are in `BUST` in `bodybase.py`.
- Sizes are tables along each limb (`G` in `bodybase.py`). Change one number, build, look, repeat.
- Underclothes follow the hips' bones, or one leg line stretches longer than the other.
- Build the head again after changing anything near the neck.

## Traps
- A build box that is too shallow cuts the chest off flat. Its front edge is at -18 cm.
- When slimming a mesh by weights, never let all weights be equal, or it tears.

- Lips that touch leave thin walls of skin between them, which stretch into red threads when the jaw opens. `web` in
  `face_moves.py` takes them out, and the dark pocket hides the gap. Look at the open mouth from the side too.
- Too narrow a change from arm to chest weights folds the armpit into a dark nick. The numbers are `PIT` in `build.py`.
- Paint the edge of cloth as a distance, not as a mask: the shader can then draw a clean line at any size.

## Tattoos and scars
The ink and scar sheets are shared by all eight faces of a sex, one drawing per colour channel. When the eyes move on the
painted sheet, the eye band (`ink_a`, red) and the eye scar (`scars`, red) must move with them. The new heads needed 8
pixels down for men and 11 up for women on the 1024 by 512 sheets.
