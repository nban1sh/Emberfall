# Hidden body pieces hold no graphics memory
Account: second
Changed: a skinned mesh is untied from its skeleton while it is hidden (itself or a parent) and tied back when it
shows (scripts/lazy_skin.gd). About 160 MB less graphics memory; nothing looks different.
Files: scripts/lazy_skin.gd (new), models.gd, crypt.gd, shield_fit.gd, sheathe.gd.
Watch out: a hidden piece's `mi.skeleton` is empty. Ask `LazySkin.skeleton_of(mi)` instead. Code that makes models
without models.gd can call `LazySkin.watch(root)`. A copy made with duplicate() of a hidden piece would stay untied.
Left open: nothing.
