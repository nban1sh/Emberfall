The Buried Court: crypt floors 10 to 12, between the Broken Deep and the Ember Vault. Godot skips this folder.

build_floors.py     Lays out the three floors and writes them into data/barrow.json. Run it as often as you
                    like: it takes its own floors out first and leaves the others alone. On the map they
                    lie past the vault (tiles 1200 to 1479), so nothing older has moved. Then run
                    art-src/crypt-routes/reroute.py (it writes the halls straight, that bends them),
                    art-src/crypt-braziers/place_braziers.py and art-src/crypt-secrets/place_secrets.py.
paint_court.py      Paints the marble, wall and wax textures (numpy, scipy, Pillow) into assets/crypt/textures.
build_wax.py        Models the candles, wax, banners, the seated dead and the throne (pip install bpy) into
                    assets/crypt/decor/court_decor.glb, with the brushes in art-src/crypt-decor/shapes.py.

Colours and sizes live with the other parts of the crypt: FLOORS and WALLS in scripts/crypt_builder.gd,
LOOKS in crypt_cave.gd, PAINT, WALL, GROUND and HANG in crypt_decor.gd, crypt_moods in data/lighting.json.
