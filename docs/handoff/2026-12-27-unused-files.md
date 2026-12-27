# Unused files removed
Account: second
Changed: about 50 MB of files nothing loaded are gone: four Polytope ground, sky and leaf textures, the old leaf-litter
ground, three nature textures, the dire wolf pack's preview picture, and the unused models in props/stylized-armory,
props/farm and props/rpg-free. Nothing looks or plays differently.
Files: assets/ only (and one table row in assets/README.md).
Watch out: if you wanted one of those props, take it back from git history (git checkout <commit>^ -- <file>).
Also removed, the owner chose all of them: the first sanctuary model and its sources (assets/ruins/forgotten_sanctuary_expanded*,
ruins/mossback, ruins/authoring), library/ (art packs the game didn't use) and docs/pr/ (old pull request pictures).
All of it is still in git history. About 285 MB of files in total.
Also: the face paint and mask sheets in assets/characters/people now import at half size (size_limit 1024), about 65 MB
less graphics memory. The owner compared close-ups and saw no difference. The builder's PNGs are unchanged; if new face
sheets are added, set the same limit in their .import files.
