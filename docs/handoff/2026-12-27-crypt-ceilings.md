# Real ceilings in the crypt
Account: second
Changed: the ceilings drew as pure black, so roots, chains and stalactites hung from nothing. Built floors (1 to 6, 10 to 15)
now have pointed vaults in stone bays with ribs; the caves (7 to 9, Sourroot too) have lumpy, ledged rock. The owner
picked both from pictures.
Files: `scripts/crypt_cave.gd` (`_bays`, `_vault_h`, `_rock_h`, `_ribs`), `scripts/crypt_builder.gd` (`ROOF`, `_roof_mat`, `_rib_mat`),
`assets/shaders/crypt_roof.gdshader` (new). No map, balance or save change.
Watch out: bays come from the "rooms" in `data/barrow.json` and run through its "pillars", so a new room is vaulted by itself.
`ceil_h()` is still the one place that says how high the roof is. Nothing of the roof hangs lower than 5.7 m; the camera
stops at 5.5. Walls are built taller, to meet the vaults. "ceil" in `WALLS` and `LOOKS` only counts now if the wall textures are missing.
Speed: drawn in software (no graphics card), floor 1's big hall costs about 1% more with the usual camera, and 30% more
with the camera tilted up at the vault. A floor's shell takes about 0.5 s longer to work out, on a worker thread.
Left open: the owner's laptop hasn't been measured (F10).
