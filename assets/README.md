# Emberfall art and sound

Everything the game loads from outside the code lives here, one kind per folder.
Anything missing is fine: the game falls back to its own code-made art, or stays silent.
Which file is used for what is set in ../data/art.json (models, textures) and ../data/audio.json (sounds).

| Folder | What's in it | Used for |
|---|---|---|
| characters/ | Quaternius Universal Base Character (male), skin, eyes, hair | the hero and all humans |
| outfits/ | Quaternius Ranger outfit | clothing on the base body |
| animations/ | Quaternius Universal Animation Library | walk, run, attack, cast, idle, death |
| nature/ | Quaternius Stylized Nature trees, bushes, rocks | Thornwatch Woods |
| textures/meadow, dirt, ground_noise.png | Painted for Emberfall by `art-src/ground/paint_ground.py` | outdoor grass and earth; the noise places the colour patches and the wind |
| textures/keep_wall, painted | Painted for Emberfall by `art-src/keep/paint_keep.py` | castle stone, cobbles, planks, shingles and plaster on everything built outdoors |
| buildings/village/T_* | Quaternius textures (CC0) painted over by the same script | the village kit's houses, the keep and their roofs |
| textures/path, rock, wall | Poly Haven path, rock, castle wall | ploughed field, cliffs, Thornwatch walls and cobbles |
| textures/ground | Poly Haven leaf litter | not used now (it was the outdoor ground until December 22) |
| textures/crypt_wall | Poly Haven stone_brick_wall_001 (colour + roughness) | Barrow crypt walls |
| textures/crypt_floor | Poly Haven stone_tiles_02 (colour) | Barrow crypt floors |
| weapons/ | 25 low-poly fantasy weapons (polyy.ai, CC0) | the weapon in the hero's and NPCs' hands, picked by name words in art.json |
| weapons/sets/ | 28 crypt set weapons and shields, and the guards' halberd and two shields, made for Emberfall by `authoring/build_weapons.py` | held at the origin at real size, colours in the mesh; an item names one in look.weapon_model or look.shield_model |
| characters/uniforms/ | what the fort's guards and the rangers wear, made for Emberfall by `characters/authoring/build_uniforms.py` | one mesh plus headgear; an NPC wears one with look.uniform in data/npcs.json, set up in data/art.json characters.modular.uniforms |
| dungeon/props/ | Quaternius Fantasy Props MegaKit, 12 pieces (.obj) + 5 textures | crypt decoration: wall torches, wall lanterns, vases, pots, rubble, weapon racks, shelves, a table with a scroll and potion |
| audio/combat | swing, hit and death sounds | fighting |
| audio/sfx | footsteps, coin, magic, teleport, level-up, hurt, game over, whoosh | world and spell sounds |
| audio/ui | blip, confirm, cancel | panels, quests, error messages |
| vfx/portal | BinbunVFX portal effect (Godot shaders + scene) | the glowing barrow door and crypt exit, on Godot 4.5 or newer. On 4.3/4.4 the game draws its own similar swirl instead |
| monsters/ | (empty) | rigged monster models, if you add some |

## Adding more
- Weapons: drop a .glb in weapons/ and add a word from its file name to a weapon kind in art.json.
- Props: drop a .glb, .gltf or Quaternius-style .obj (with its T_*_BaseColor.png beside it) in dungeon/, then add a word for it under "dungeon" in art.json.
- Sounds: drop a .wav or .ogg in audio/ and list it under an event in data/audio.json.

## Not used, and why
See the notes at the end of the main README.
