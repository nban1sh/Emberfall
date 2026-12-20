longbow.glb: English-style longbow, 1.82 m tall, about 1,800 vertices, wood + leather grip + horn nocks + string.
- Grip centre is at the origin. Bow stands along Godot +Y. The string side faces Godot -Z (toward the archer when the archer faces +Z... rotate to suit the hand bone).
- Blend shape "Draw" (0 to 1): 0 = braced at rest (string about 15 cm from grip), 1 = full draw (string pulled about 70 cm back, limbs bent, tips come in). Animate it from the shoot animation.
- Materials: LongbowWood, LongbowLeather, LongbowHorn, LongbowString (textures packed in the GLB).
arrow.glb: 0.85 m arrow with steel broadhead and three red fletches. Nock at the origin, point along Godot +Y. Swap the ArrowFletch colour for other arrow types.
Both are plain meshes (no rig). Parent to the hand bone; at full draw the nock sits at the string point (Draw = 1 puts it 0.70 m from the grip along the string side).
