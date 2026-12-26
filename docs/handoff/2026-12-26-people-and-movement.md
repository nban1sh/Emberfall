# Better-looking people and movement with weight
Account: second
Changed: skin, hair, faces and moves of everyone on the human body, townspeople too. Elisabeth picked this from
before-and-after pictures and a clip, then asked for shorter faces and rounder jaws. No damage, speed or timing of a hit changed.
- Skin has a light of its own (`PEOPLE` in char_look.gdshaderinc): no steps, warm at the shadow's edge. Fair skin is toned down.
- Hair (`STRANDS`): a soft sheen broken up by the strands. The hairline sits lower.
- Heads, beards, hair and bare bodies are rebuilt by build_people.py. `EVERY` in people_sculpt.py is what each face gets,
  `CALM` how much of its own numbers still count. The neck and body share their edge and shading (`seam_shade`).
- scripts/weight_modifier.gd (new): leaning, jolts, breathing, and the pace of a swing made standing still.
- The sword, dual and holy sets have `idle` at ease and `idle_ready` for a fight. Guard stays up 5 seconds after a blow (`READY_S`).
Files: scripts/models.gd, scripts/art_assets.gd, data/art.json (anim_sets), the people shaders and assets/characters/people.
tests/sheathe_play_check.gd now tells the class's own moves by the walk, since the idle at ease is shared.
Watch out: a new set of moves with a wide fighting stance needs `idle_ready` as well. A COLOR in a shader can go just below
zero at an edge: clamp it before pow(), or it leaves black specks.
tests/faces_look.gd and tests/moves_film.gd (new) take the pictures.
Polearms go by `fighting` alone, never by `READY_S`: their hold has to change at the same moment.
Left open: polearm strokes, and swings on the run, keep their old even pace.
