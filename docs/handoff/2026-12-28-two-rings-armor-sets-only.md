# Both rings in the compare, and armor sets only
Account: second
Changed: The five small sets (Grave-King's Hoard, Twin Manacles, Lurker's Shroud, Queen's Jewels, Demon's Due) are gone; the owner asked for armor sets only. Their items keep name and stats. A ring's tooltip compares with both worn rings, and a ring can be dragged from the bags onto either ring slot.
Files: `data/items.json` (only removed `bonus_set` lines), `data/armor_sets.json`, `scripts/inventory_ui.gd`, `scripts/items.gd` (`equip_from_bag` takes a slot), `scripts/sets_page.gd`
Watch out: Every section now has one set per class. Don't give jewelry or weapons a `bonus_set` again without asking the owner.
Left open: Removing the bonuses makes a fully geared character a bit weaker (the lost ones included a few damage and damage-taken effects). Nothing was retuned.
