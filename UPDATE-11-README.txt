Emberfall update 11: lighting and shadows

Install updates 7, 8, 9 and 10 first. Then:
1. Close Emberfall and Godot.
2. Unzip this file into Documents\Emberfall\game (the folder that holds project.godot).
   If Windows asks, choose "Replace the files in the destination".
3. Open the project in Godot 4.8 and press Play. The first start re-imports two leaf textures.

What is new
- Daylight: clearer air in the day (the noon haze is thinner), a warmer, stronger sun and less
  flat blue fill light, so shadows under trees and buildings read and colours look less washed out.
  On Forward+ the sun's shadow edges soften with distance.
- Torchlight: torches and crypt lamps flicker like real flames, with the odd dip as if a draught
  caught them. The 4 torches nearest you cast shadows (off on the Low preset).
- The fern, clover and flower leaves no longer hide white at their edges. This is the likely cause
  of the white flares in the forest on High; please check it on your PC.
- The character lighting has a guard against a maths error that can paint pixels black. This is
  a guess at the black models on Low; please check it on your PC too.

Settings
- data/lighting.json: sun, sky light, fog and colour grade by time of day; torch flicker and how
  many torches cast shadows; a lighting mood for each part of the crypt.
