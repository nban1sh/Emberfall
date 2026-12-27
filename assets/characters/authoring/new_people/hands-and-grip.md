# Hands and grip: what we learned

## What a good fist looks like
- The joints bend about 85, 110 and 65 degrees ([Orthobullets](https://www.orthobullets.com/hand/6008/physical-exam-of-the-hand?hideLeftMenu=true)).
- The knuckles make one even curve with the middle one highest, and the fist is a box, not a ball ([Proko](https://proko.com/course-lesson/drawing-a-perfect-fist-hands-in-action/notes)).
- The thumb starts low near the wrist ([Tuts+](https://design.tutsplus.com/tutorials/human-anatomy-fundamentals-how-to-draw-hands--cms-21440)), bends, and lies across the middle of the first two fingers.
- The wrist is about two thirds of the hand's width ([measurements](https://pmc.ncbi.nlm.nih.gov/articles/PMC10308009/table/T1)).

## Why bending bones was not enough
Bending the finger bones alone gave crooked fingers and uneven knuckles, because real flesh changes shape too. The hands
now carry two extra shapes, `Fist_L` and `Fist_R`. The game's `bare_fist.gd` bends the bones and switches the shape on.
- The directions in `DIRS` (`bare_fist.gd`) must equal `ANG`, `LEAN` and `THUMB` (`fistshape.py`).
- `finish()` works the shape out from the weights and normals in the finished file. Without it the fingers look dented.
- The little finger shares the ring finger's bones.

## Holding a weapon
- Handles are 17 to 87 mm thick, so one fixed hand depth cannot fit them all. The handle rests on the palm's skin, and
  each finger joint closes until it touches.
- One-handed swords must be shown with the one-handed moves. The "guard" moves use both hands.
- A shield is measured from the forearm only. Counting knuckle skin pushed it 15 to 19 mm off the arm.
