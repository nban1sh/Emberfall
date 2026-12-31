# Art and code the game never used
Account: main
Changed: 132 MB of art out of assets/: 17 weapon models that no item, person or monster names (katana, falchion, bone club and
the like), and from the modular dungeon pack its brick walls, tile floor and tableware. Four unused variables and one unused function are gone.
Nothing looks or plays differently.
Files: assets/weapons, assets/dungeon/modular; omens.gd, goblin_moves.gd, fort_wins.gd, crypt_secrets.gd, art_assets.gd.
How it was found: every *_check.gd ran with its opened files recorded, and none opened these; nothing in data, scripts or tests names
them, and no word in data/art.json finds them first.
Watch out: a file that only a word search finds (weapons, dungeon, nature, characters) looks unused to a text search. Record what is opened
before removing any. To get one back: git checkout d3f4f0a -- <path and its .import>.
Left open: the Mixamo people nobody wears now (knight, paladin, guard, brute, vampire, warrok) stay, as art.json says they are for later.
