# New starting outfits for the four classes
Account: second
Changed: the six pieces new characters start in have models of their own instead of the plain pack clothes. The owner
picked this from pictures. Names, stats, prices and icons are unchanged.
Files: data/items.json (only the `look` of recruit_tunic, recruit_trousers, scuffed_boots, novice_robe, acolyte_robe
and shadow_jerkin), data/art.json (one word in people.hide_beard), assets/characters/starters and its script
authoring/build_starters.py, tests/starters_look.gd for pictures.
Watch out: trousers and boots take their colours from whatever is on the chest, so a chest piece must name all nine.
The Shadowed Jerkin brings the rangers' hood in the helmet slot, as it brought a hood before.
Left open: the owner also wants the body, face, lighting and movement improved. That comes as a pull request of its own.
