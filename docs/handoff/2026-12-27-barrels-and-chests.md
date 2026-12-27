# Barrels, crates and chests remade
Account: second
Changed: the barrels, crates and chests from four mixed packs are now one family made for the game, in honey oak above ground
and old brown wood in the crypt. The seven crypt chests are rebuilt with bigger straps, locks and corners. Sizes, opening,
loot and places are as they were. Most pieces have fewer triangles (a crypt chest 1,500 to 3,400, before 4,900 to 8,400).
The barracks, smithy and keep had chest boxes without lids, or lids alone; they are whole chests now.
Files: data/thornwatch_woods.json (only the model names of 7 yard props, nothing moved), keep_builder, house_rooms, fort_square,
hunters_lodge, world_builder, crypt_decor (one more file to load), assets/props/stores, assets/crypt/decor/chests.glb and stores.glb.
Watch out: build with art-src/stores/build_stores.py and art-src/crypt-decor/build_chests.py. The barrel, barrel_broken, crate and
crates in crypt_decor.glb are no longer shown: stores.glb has models of the same names and is loaded after it. A new model in
assets/props/stores needs the "decor" material set to stores.tres in its .import file, as the others have. The replaced pack
models are deleted.
Left open: assets/props/nick/barrel.glb is Nick's own and stays in the repository, but nothing uses it now.
