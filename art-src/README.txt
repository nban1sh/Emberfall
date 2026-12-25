Nick's own Blender files (source art). Godot skips this folder (.gdignore).
Exports go under assets/: barrel.blend -> assets/props/nick/barrel.glb (glTF binary, +Y up, origin at the base).
ground/paint_ground.py paints the outdoor grass and earth textures (assets/textures/meadow, dirt, ground_noise.png).
keep/paint_keep.py paints the fort's stone, wood, plaster and roofs (assets/textures/keep_wall, painted) and paints over the village kit's textures.
crypt-paint/paint_crypt.py paints the crypt's stone, rock, earth and ash (assets/textures/crypt_wall, crypt_floor, assets/crypt/textures).
crypt-routes/reroute.py closes the crypt's straight halls and cuts winding ones, in data/barrow.json. Then run crypt-braziers/place_braziers.py and crypt-secrets/place_secrets.py.
