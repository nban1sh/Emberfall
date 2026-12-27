# Pictures and checks

Always judge a change in the game, not only in the quick clay view: light, weights and normals differ. Pictures go to `/tmp/work/out`.

| Picture | Run in `/tmp/work` |
|---|---|
| Standing, with a sword, starting outfits | `bash draw.sh bso` |
| Eight faces | `bash f8.sh NAME sex=female expr=Smile_01` |
| Hairstyles from three sides | `bash h12.sh NAME /tmp/game sex=male list=1,2,3` |
| Beards | `bash h12.sh NAME /tmp/game sex=male mode=beard list=1,2` |
| Fists from six sides | `bash fist.sh NAME kind=none` |
| Hands on a handle | `bash grip.sh /tmp/game NAME role=1 at=2` |

Without the package `mesa-vulkan-drivers` the colours come out badly wrong.

## The game's own checks to run after changing people
`sword_grip_check`, `weapon_edge_check`, `sheathe_check` and `shield_hold_check` in `tests/`. The first three guard the
hands and weapons, the last one the arms. `polearm_check` showed 9 failures in the old test copy before this work too.
