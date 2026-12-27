# Honey stone for the fort, softer woods
Account: second
Changed: the keep, chapel, bank, smithy and the two town houses with stone ground floors wear chunky honey-colored blocks
in the manner of the crypt's entrance. Bark is lighter and grass a little calmer. The owner picked both from pictures.
Files: scripts/stone_blocks.gd (new: lays the blocks), world_builder.gd (_kit_building), keep_builder.gd (keep_hall),
fort_square.gd (_house), art_assets.gd (_solid_bark), data/art.json (nature: bark_light, grass_colors). No reserved shared
file, no save or map change.
Watch out: the blocks are a skin up to 0.36 m thick on the outside of the kit's walls. Anything hung on a stone wall there
must stand out further. They throw no shadow (the walls behind do) and turn into flat blocks past 45 m. The bark and grass
colors also reach everything else that uses them. The far-off tree pictures (art-src/far-trees) still show the old bark.
Drawing cost in the fort on Medium (tests/frame_cost.gd): 1.29 to 1.34 million triangles with shadows, draws unchanged.
Left open: the fort's outer walls and towers keep their mossy grey stone. Speed on the GTX 1050 is not measured. The keep's
porch roof comes through the wall into the great hall; it did before this too.
