# Bigger two-handed weapons
Account: second
Changed: two-handed swords, axes, halberds, hammers and spears are drawn wider, thicker and longer past the hands. The handles stay
as they were, so grips and moves are the same. The Throneguard Greatsword and nine rare and epic two-handers have new models, made
in code. Looks only: damage, speed and reach are untouched. The owner asked for all of it.
Files: `data/items.json` (only `look.weapon_model` of eight items), `scripts/art_assets.gd` (`_two_hand_size`), `data/art.json`
(weapons `two_hand_size`, and five more under `edge_either`), `assets/weapons/sets/` and its `authoring/build_weapons.py`.
Watch out: a two-handed item's `weapon_length` is its model's length before this. A new two-hander gets the size by itself; list its
file under `as_is` if it is made at full size. It goes by the look's `two_hand`, so guards' halberds, staffs and the bosses' own weapons
keep their size.
Left open: nothing.
