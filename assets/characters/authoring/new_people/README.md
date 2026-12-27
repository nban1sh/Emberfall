# Making people for Chained Embers: the toolkit

Everything needed to rebuild or change the human models: heads, hair, beards, bodies and hands.
Read this first, then the guide for the part you are working on.

- [heads-and-bodies.md](heads-and-bodies.md): what makes a head or body look right, and what did not
- [hands-and-grip.md](hands-and-grip.md): fists, wrists, and holding weapons and shields
- [hair-and-beards.md](hair-and-beards.md): hair rules from guides, and how our hair is built
- [pictures-and-checks.md](pictures-and-checks.md): seeing the result in the game, and testing it

## Setup

1. Unpack a copy of the game somewhere outside the repository and import it with Godot (about 10 minutes).
2. Run `bash setup.sh /path/to/that/copy`. It installs what is missing and lays the scripts out in `/tmp/work`.
   It was tested on a machine that already had the Python packages; the install line has not been tried on an empty one.
3. The drawing scripts expect Godot at `/tmp/dl/godot`.
4. Setup keeps the copy's people models in `/tmp/people_old`. The builder reads the first head from there, so it must
   hold the ORIGINAL models from before this work, not the new ones.

Then `cd /tmp/work` and:

| To do | Run |
|---|---|
| Build everything for one sex | `python3 build.py new male` (or `female`) |
| Build one part | `python3 build.py new male hair` (or `head`, `body`) |
| Put the result in the game copy | `bash put.sh` |

## What each script does

| Script | Job |
|---|---|
| `build.py` | Runs it all and writes the models under the game's own file names |
| `base.py`, `head.py`, `paint.py` | The first face, and the painted sheets for skin, lips and brows |
| `faces.py` | Faces 2 to 8, made by pushing the first one |
| `face_moves.py` | Smile, anger, blink, open jaw and raised brows |
| `hair.py`, `styles.py` | Hairstyles and beards by their number in the game |
| `sv.py` | Quick clay pictures of hairstyles and beards |
| `bodybase.py`, `body.py` | Pose and size the body, add underclothes, join it to neck and hands |
| `packhand.py`, `handfit.py`, `fistshape.py` | The hands and the closed fist |
| `sdf.py`, `ml.py` | Small helpers: smooth shapes, fewer triangles |
| `view.py`, `fv.py`, `cmpv.py` | Quick clay pictures without starting the game |
| `pull.py`, `pull2.py`, `pullb.py` | Take the source shapes out of Blender's file |

## Rules that must not be broken

- The numbers of faces, hairstyles and beards are saved with every character. Never reorder them.
- Keep the game's skeleton, the neck line and the sheet layout, or the armour stops fitting.
- Use no source that needs a credit. The base shapes are Blender's Human Base Meshes 1.4.1, which are CC0.
- Never copy the sold character pack from the first reference pictures.
