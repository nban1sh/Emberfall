# The monster book: a Monsters page in the journal
Account: second
Changed: the journal has a Monsters tab. A creature gets a page once the player has beaten one: a turning picture, where
it lives, how many were beaten, and a line on each of its moves. Creatures not beaten yet are only counted, not named.
Files: data/monster_book.json, scripts/monster_book.gd (the count), scripts/monsters_page.gd, scripts/monster_view.gd (all new),
scripts/journal_ui.gd, six lines in scripts/items.gd, tests/monster_book_check.gd. Not main.gd or hud.gd.
Watch out: the save has one new entry, items.beasts (creature type -> number). The owner approved that. Old saves load; bosses
they had beaten are known by their seals and powers, other creatures start at nothing. A new creature type needs an entry
in monster_book.json, and so does a new or renamed move of an old one: monster_book_check fails until it has one.
Left open: the Journal button's tooltip and the help window (hud.gd) don't mention the book yet.
