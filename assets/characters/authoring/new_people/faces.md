# Making faces that don't look like one person

Last updated 2026-12-26. Scripts: `../faces1/builder/` (faces.py, paint.py, build.py, prev.py, sheet.py).

## What the guides say
- Give each face its own head shape first (round, square, long, diamond, heart), then its own type of nose, eyes, brows and mouth: https://blog.unvale.io/how-to-avoid-same-face-syndrome-when-designing-your-ocs/
- Lists of eye, nose, lip, jaw and brow types, and what changes with age: https://design.tutsplus.com/tutorials/human-anatomy-fundamentals-advanced-facial-features--cms-20683
- Young: proportion and balance, only a hint of bone. Full: fat hides bone. Gaunt or old: more bone, looser skin at the jaw, bags and lines: https://www.creativebloq.com/character-design/how-draw-distinctive-facial-types-41619784
- How much real faces vary (means and spread): https://bmcoralhealth.biomedcentral.com/articles/10.1186/s12903-019-0898-y/tables/2

## Our eight
| | Head | Nose | Eyes and brows | Mouth and skin |
|---|---|---|---|---|
| 1 Steady | the approved face | | | |
| 2 Veteran | heavy, with jowls | broad, drooping | hooded, thick low brows | thin, turned down; lines and bags |
| 3 Square | wide jaw and chin | straight, broad | flat heavy brows | wide |
| 4 Lean | diamond, narrow chin | thin | narrow, thin arched brows | small |
| 5 Long | long lower face | long | gentle, high brows | plain |
| 6 Broad | wide, full cheeks | wide, low bridge | set apart, rounded brows | full |
| 7 Young | short, small chin | small | large, short high brows | small; freckles |
| 8 Hawk | cheekbones, pointed chin | hooked, high bridge | tilted up, slanted brows | thin |

## Lessons
- Small pushes on every feature still read as one person. Brows count as much as the head shape, so each face has its own painted sheet.
- Compare them all in one skin and hair colour (`same=1` in zz_face8.gd). Colour hides sameness.
- Draw brows flatter than you want: the head tilts down in the game and they look angrier there.
- Women turn harsh quickly: go easy on hollow cheeks. A nose turned up much looks like a snout.
- Draw the iris round on the finished face, not on the plain one, or narrowed eyes squash it.
- Leave skull, hairline and ears alone, so every hairstyle fits every face. Rebuild beards after a jaw change.

## Second round (scripts now in `../faces2/builder/`)
- Square: forehead, cheekbones and jaw about the same width, with a clear jaw corner: https://thevou.com/?p=93340 . Ours failed when the jaw was wider than the cheeks and a notch showed beside the chin (`mid` fills it).
- Young: rounder head, slightly smaller nose, slightly fuller lips, smooth skin: https://www.drawingforall.net/how-to-draw-a-teenagers-face/ . Bigger eyes alone don't make a man young; full cheeks and a slim neck do.
- Broad: a wide nose and full lips need only about 20 to 30% more than the first face. At 50% they turn into a caricature.
- Eyes: 7% (men) and 10% (women) smaller than on the first head, on every face.
