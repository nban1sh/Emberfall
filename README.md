# Chained Embers (Godot 4)

The game was called Emberfall while it had no name. The repository, the game folder, the save
files (user://emberfall_*.json) and `config/name` in project.godot keep that old name on purpose,
so existing saves still load.

An offline, single-player 3D fantasy RPG for the desktop. What is in the game now:
- **The Thornwatch Woods and Fort Aldmere**, with day and night, eleven landmarks to find, villagers with work, shops, a bank
  and a house of your own.
- **The Barrow of the Stones**, a crypt of fifteen floors for levels 4 to 20, each floor with its own scripted boss.
- **Four classes** (Warrior, Arcanist, Stalker, Cleric), each with a talent tree and two specializations.
- **73 quests**: a main story from the fort to the bottom of the crypt, and side quests beside it.
- **Gear to collect**: armour sets with bonuses, enchantments, and tempering at the Ember Forge.
- **Other adventurers** who hunt the woods; up to two can join your party.

The level cap is 50; what is built so far takes a character to about 20. Sound effects and the real art come included in
`assets/`. `CREDITS.md` says who made what and under which licence.

## Open it
1. Install **Godot 4.8, Standard version** (not .NET) from godotengine.org/download.
2. Start Godot, choose **Import**, and pick `project.godot` in this folder.
3. Press **F5** (or the Play button, top right) to run.

The first open takes several minutes while Godot imports the art. After pulling new art, let Godot finish importing before you
press F5, or the game only half loads.

## Working on it
`CLAUDE.md` has the rules for changing the game, and `docs/handoff/` the design decisions and a note for each pull request.
`GODOT=/path/to/godot tests/run_all.sh` runs every check (`tests/*_check.gd`; import the project first). The `*_sim.gd`
files there play fights to set numbers, and the `*_look.gd` files take pictures.

## Title screen and What's New
The game opens on a title screen that lists what changed since the player last played. Each change is a small file in
`data/whats_new/`; `CLAUDE.md` says how to write one. The game keeps the files already shown in
`user://emberfall_updates_seen.json`. The picture is made by `art-src/title/`.

## Controls
- **W A S D** or arrows: move (relative to the camera). **Q / E**: turn the camera.
- **Mouse drag** (left or right button): look around. Right drag also turns your character.
- **Both mouse buttons**: run forward. **Left click** selects. **Right click** the ground to walk there, or someone far away to walk over to them.
- **R** or **Num Lock**: keep running forward.
- **F** uses whatever is beside you: talk, loot, gather, open a cracked wall, light a brazier, read, break an urn. Clicking works too.
- **Space**: jump. **Shift** (hold): walk instead of run. **Mouse wheel**: zoom.
- **M**: map. **G**: Group Finder. **B**: bags. **C**: character. **J**: journal. **P**: spellbook. **N**: talents. **H**: help. **Esc**: close panels, then the game menu. **F11**: full screen.
- **Ctrl+M**: music on or off. **F10**: a half-minute speed test, which copies its result.
- Every key can be changed in **Settings** (in the game menu), next to mouse speed and the volume of music and effects. The keys
  live in `scripts/keys.gd`: ask it for an action, never for a key, and write `{bags}` in a text where a key's name belongs.
- The game stands still while the game menu, Settings or the help page is open.
- **Graphics** and **Interface Size** are in the game menu. Graphics goes through Low, Medium and High.

### Classes
Pick a class when you make a character. Hover an action-bar button to read what it does.
- **Warrior** (Rage, built by fighting): Sundering Strike, Charge, Pommel Strike, Sweeping Blow, Second Wind.
- **Arcanist** (Mana): Ember Bolt, Frost Lance (slows), Frost Nova (freezes nearby enemies), Blink, Arcane Ward (shield).
- **Stalker** (Energy, refills fast): a one-handed weapon in each hand, the off hand swinging for half damage.
  Sly Cut, Choke Wire (bleed), Low Blow (stun), Ring of Knives, Sidestep.
- **Cleric** (Mana): Smite, Searing Word (burn), Mending Light, Renewal, Bulwark of Light. Heals land on a
  friendly target (click a party frame or an adventurer), otherwise on you.
- Every class learns a sixth ability at level 4 and a seventh at level 5.
- Spells with a cast time show a cast bar and stop if you move or jump.

### Spellbook and action bar
- **P** (or the Spellbook button) lists every ability of your class and specialization, and the healing draught.
- There are two bars of twelve places: one on **1** to **0**, **-** and **=**, and one above it on **Shift** with the same keys.
  Healing Draughts and Homeward Candles can be dragged there from the bags too. Drag an ability from the spellbook onto one, or point at it
  in the spellbook and press the key you want. Dropped on a place in use, it takes that place over.
- Drag things along the bar to move them or trade places; drop one away from the bar to take it off.
  In a fight the bar only moves while the spellbook is open.
- **Reset bar** in the spellbook brings the standard layout back (draught on **6**). The layout is saved with the character.
- A newly learned specialization ability goes on the bar by itself (`scripts/action_bar.gd`).

### Talents
- Every class has its own tree.
- **N** opens the talent window. The tree starts as one trunk: at levels 1, 3, 4, 5 and 6 you take one of two talents.
- At level 7 it splits, and you choose a branch with its own rows at 8, 10, 13 and 16.
- Warrior:
  - **Bulwark** (needs a shield): blocks store Resolve, and Retribution (**9**) spends it all in one blow. Hold the Line (**0**, level 11) blocks everything for a few seconds.
  - **Reaver** (needs a two-handed weapon): hits harder the lower your health is. Reave (**9**) is a slow swing paid for in health, Sever (**0**, level 11) finishes weak enemies.
    Skullcracker and Red Haze take the places of Pommel Strike and Ironclad.
- Arcanist:
  - **Pyre**: fire spells stack Kindling, a burn that leaps on when its bearer dies. Flashover (**9**) sets it all off
    and spreads it, Cinderfall (**0**, level 11) drops a burning rock. Scorch takes the place of Frost Lance.
  - **Rime**: frost spells stack Chill until the enemy freezes solid, and Shatter (**9**) breaks it for big damage.
    Deep Winter (**0**, level 11) freezes everyone near. Ice spells take the places of the fire ones.
- Cleric:
  - **Vigil**: heals and Smite store Radiance, and Daybreak (**9**) spends it to heal friends and burn enemies at once.
    Guardian Light (**0**, level 11) saves its bearer from one killing blow.
  - **Reckoning**: a mace fighter. Swings store Zeal, and Hammerfall (**9**) spends it. Wings of Dawn (**0**, level 11)
    makes you swing faster and heal as you hit. Hallowed Strike takes the place of Smite.
- Stalker:
  - **Gladiator** (needs a weapon in each hand): every automatic hit builds Momentum, which makes you swing faster and
    take less damage, and you wear armor like mail. Twinstrike hits with both weapons, Thumbs Down (level 11) finishes
    weak enemies. Crossguard (strikes back) and Net (holds a target) take the places of Sidestep and Blinding Sand.
  - **Assassin** (needs a dagger in each hand): automatic attacks, Sly Cut and Ring of Knives stack doses of venom.
    Rouse Venom sets them all off at once, Snare Trap (level 11) holds the first enemy to step on it and poisons the
    rest. Caltrops (slow and hurt whoever stands on them) take the place of Blinding Sand.
- Killing the last boss of a crypt section lets you take one of two powers themed on that boss.
- A click only marks a choice (violet edge). **Accept** takes everything marked; closing the window forgets the marks.
- **Reset talents** gives everything back. It is free below level 7 and costs 10 silver a level after that.
- The crypt's Warrior sets have a greatsword for Reavers; bosses drop it in place of the longsword and shield.
- The Stalker's set weapons drop twice, one for each hand: swords for a Gladiator, daggers otherwise. Set armour differs too: a
  Gladiator gets mail (Gravelink, Ironlash, Riftscale, Pyreborn), everyone else leather, with the same stats.
- Every crypt set has weapons (and the Warrior shields) of its own, in the armour's colours: `assets/weapons/sets`, built in code by
  `authoring/build_weapons.py` there. `tests/set_weapons_look.gd` checks them and takes pictures.
- It is all in `data/talents.json`: names, levels, numbers and boss powers. The Arcanist's and Cleric's
  spell effects are in `scripts/caster_talents.gd`.

### Combat
- **Click a creature** or press **Tab** to target it. **Right-click** it to attack.
- The keys on your action bar use your abilities. **Esc** clears your target.
- Wolves attack on sight; boars only fight back. The Alpha dens in the far northwest corner.
- An **elite** is a tougher creature with one to three random powers, a silver name and better loot (`data/elites.json`).
- If you die outdoors, **Release Spirit** returns you to the chapel with half health. In the crypt you wake by the barrow door,
  or at the start of the floor if its boss killed you.

### Other adventurers and your party
- Eight adventurers (two of each role) hunt around the woods. They take their own kills; a creature
  someone else tagged first shows a grey name and gives you nothing.
- **G** (or the Group button) opens the Group Finder. Invite up to two. Companions match your level,
  follow you, attack your target, and Clerics heal. A Warrior companion pulls enemies off you.
- Party frames sit under your own frame; click one to target that companion. Your party is saved.

### Quests
- A yellow **!** over a villager means they have work for you; a yellow **?** means a quest is ready to hand in.
  Start with Captain Vane by the keep. The minimap shows the same marks.
- Talk to the villager to open the quest window, then **Accept** or **Complete**.
- Your active quests show under the minimap, main and side quests apart. A **Next** line and a gold arrow on the maps show the way
  through the main story (`scripts/guide.gd`). The list shrinks in a fight; a setting keeps it open.
- **J** or **L** opens the journal: your quests (you can abandon one there), the lore you have found, every armour set and the
  tips you have seen. Tips are cards that explain a system the first time it matters (`data/lessons.json`).
- **Mendroot** (blue bellflowers with pale twisted roots in the woods; they glow brighter while you need them): press **F** near one or click it to gather. Moving cancels.
- Quest gear suits your class: `item_for` in `data/quests.json` names another piece for a class or an armour weight.
- The quests above ground: Find Your Feet, Kit Inspection, Meat for the Pot, The Steward's Letter, Teeth in the Woods, Mendroot for the Chapel, Tusks for the Forge, Flour Overdue,
  Three Sacks for Pell, The View from the Watchtower, Word from the Lodge, The Thornwatch Alpha, What the Wolves Ran From and
  Before You Go Down. The crypt, the Ember Forge and your house have their own, below.
- Leaves fade out when the camera gets close, so the view stays clear in thick forest.

### Fort Aldmere: bank, house and ways home
- **Bank:** Gerda, in the brick house behind Marta's stall, stores up to 100 things for free. Stored gear keeps its stats, embers,
  enchantment and lock (`scripts/storage.gd`, `scripts/bank_ui.gd`).
- **Your house:** after the first part of the crypt, Captain Vane has the key. Clear it out and it is yours. Osric repairs more of
  it after each later part, and trophies from the bosses go on the walls. Ten wooden figures wear your spare gear and can
  trade outfits with you in one click, and the cellar has a chest that opens the bank. `data/house.json`, `scripts/house.gd`, `scripts/mannequins.gd`.
- **Homeward Candle:** lights a door to the fort from anywhere, and back to the same spot once. Marta and Rikket (crypt floor 7)
  sell them, and crypt monsters sometimes drop one (`scripts/portal.gd`).
- Weapons are put away on your hip or back while you are in the fort (`scripts/sheathe.gd`).

### The Barrow of the Stones (crypt, levels 4 to 20)
- The barrow entrance lies beneath the ruined sanctuary. Walk into its stone doorway to go down;
  walk onto the lit stair in the first hall to climb back out.
- The crypt is fifteen floors in five sections of three, each with its own look and each floor harder than the last:
  the Barrow (monsters level 4 to 7, ends with Morcant the Hollow King, 8), the Gaol of Oaths (8 to 11, the Gaoler, 11),
  the Broken Deep (11 to 14, Skrag, 15), the Buried Court (14 to 17, Queen Ysmere, 18) and the Ember Vault
  (18 to 20, Vhalgrath, 20). Vhalgrath is the demon the first kings chained under Aldmere: a horned, winged brute with the Ember burning in his chest (`art-src/bosses/bosses_demon.py`). The court's floors, marble and candles are made in `art-src/court/`.
- No floor is a straight walk: the way from the stair to the boss winds through the side rooms, two to three times as long
  as the old straight halls, with dead ends and side loops off it. `art-src/crypt-routes/reroute.py` closed the straight
  halls and cut the new ones; the lists in it say where. After it, run `place_braziers.py` and `place_secrets.py`, and raise
  `MAP_VERSION` in `scripts/main.gd` so that characters saved in the crypt wake at the start of their floor.
- **Nothing heals by itself down here.** Use draughts, or stand by a lit brazier: once a trip each, it gives back 40% of your health
  and Mana when you miss that much. The numbers are `crypt_rest` in `data/classes.json`.
- Monsters you kill stay dead until the trip ends.
- Each floor's boss waits behind a sealed door until you have taken a quest that leads to it (`locks` in `data/bosses.json`,
  `scripts/boss_locks.gd`).
- Every floor hides two rooms behind cracked walls that glow: gold for treasure, red for a cursed chest that has to be fought for, pale blue for a ghost with a bargain. Some of the gold ones hide a candle puzzle or a trap
  (`data/secrets.json`, `scripts/crypt_secrets.gd`).
- A section only teaches so much. Experience there drops to a half, then a fifth, then almost nothing around level
  8, 11, 15, 18 and 20 (`xp_sections` in `data/barrow.json`), so the crypt ends at level 20 and later zones have 20 to 50.
- **Levels and power:** a crypt level is worth about two of the old ones. `power_curve` in `data/classes.json` says how
  strong each level is, and stats, monsters, experience and coin are worked out from that power: levels 1 to 4 are as
  before, and levels 4 to 20 carry the strength the old levels 4 to 40 had. Characters saved before this keep their
  strength: on loading, their level becomes the new level of the same power (`_rescale_levels` in `scripts/main.gd`).
- A floor boss may drop a piece of that section's armour set for your class, never one you already have. It is a chance
  (75% for the first two floors, 85% for the third, and a second piece can come with it), every miss adds 20% to the next
  boss's chance in that section, and it always leaves a rare find at least. Most of a set takes about two trips.
  Now and then the piece is a **masterwork**, with one bonus of its own. All these chances are in `data/loot_odds.json`
  (`scripts/loot_odds.gd`), the rarity of other finds in `data/finds.json`. Luck raises chances and never how strong gear is.
  `tests/loot_check.gd` plays many trips and prints what they bring.
- The Hooded Trader by the crypt door has one missing set piece for each section whose last boss you have beaten, at ten
  times its price, and a new one after that boss falls again. Ansgar breaks spare crypt gear down into embers at his forge.
- Each section's monsters are tuned for someone wearing most of the last section's set (`mob_hp`, `mob_dmg` in `level_info`).
- From floor 7 down, monsters that stand alone, in a pair or in a three hit harder than those in big groups (`few_dmg`
  in `level_info`), so every fight costs something. `tests/pull_sim.gd` fights each floor's real groups with every
  specialization to set these numbers.
- Each floor's boss waits in a closed room of its own in front of the stair down. Walk in and the gate shuts; the stair
  opens when the boss falls. Attacks are drawn on the ground before they land, so step out of them, and every boss
  changes how it fights as its health drops (the marks on the bar at the top of the screen). Fall in there and you wake
  at the start of that floor. The fights are written in `data/bosses.json` and run by `scripts/boss_fights.gd`;
  `tests/boss_sim.gd` plays them with every specialization to set the numbers.
- Every marked attack that catches you leaves a wound for 20 seconds: the next one hits harder and healing does less.
  At four wounds the Gaoler drags you in for his Life Sentence, or the Brood Queen's young hatch out of you.
- Brannoc the Gaoler throws a hook that always finds you, hauls you in and holds you for a moment; someone standing at
  his feet gets his boot first. What follows is a Bonebreaker (run) or, later on, a Chain Storm (stay close). The hook
  and the whirling chains are `scripts/chain_lash.gd`.
- A warning in the upper middle of the screen names each marked attack, counts down to it and says what to do
  (`scripts/attack_warning.gd`). It and the edges of the screen turn red while you stand where the blow will land. A
  boss's attacks always show, everything else's only while you are in one. The advice is a move's `hint` in
  `data/bosses.json`, or follows from the shape of its mark.
- The death window says what killed you and why, what you had ready but didn't use, and what did the damage in your last
  ten seconds (`scripts/hurt_log.gd`). A new kind of attack sets `combat.cause` just before it deals its blow.
- Your hits show when the blade or the bolt arrives, and strong ones hold, light up and push their target for a moment
  (`scripts/impact.gd`). The switches are in `data/feel.json`. `tests/feedback_check.gd` checks all of this.
- Braziers start cold. Click one, or press **F** beside it, to light it for good; the more of a floor's braziers burn,
  the further its dark draws back, and lighting them all is worth experience. Every floor has five, spread along the way from
  the stairs to the boss, the first at least 28 tiles' walk from the stairs and none in the boss room (that is lit by fire bowls hung on chains). A cold one glows with
  embers, and the maps show every one you have been near. Braziers still cold when you fight the floor's boss make it stronger in health, damage and armour: each
  one adds 30% (barrow.json `boss_per_cold`), so with none lit it has two and a half times as much of all three. The
  brazier count at the top and the boss bar show it. Every boss has 60% more health and hits 30% harder than its own numbers say (`harder` in `data/bosses.json`). The spots are chosen by
  `art-src/crypt-braziers/place_braziers.py`.
- No two trips are the same: each floor draws a random **omen** the first time a trip gets there, such as corpses that
  burst or stones that fall from the roof. A lit brazier stays lit. The harder the omen, the better the loot luck on
  that floor. Every floor boss you beat adds another tenth, up to a half, until you die or have been out of the crypt
  for 20 seconds. Point at the plate at the top of the screen to read both. The omens and their numbers are in
  `data/omens.json`, run by `scripts/omens.gd`; check them with `tests/omens_check.gd`, and see how much harder one makes
  a floor's fights with `tests/pull_sim.gd -- omen=risen floors=8`.
- Every floor has surprises (`scripts/crypt_surprises.gd`, numbers in `data/surprises.json`): a shrine that takes something
  from you, often health, for power until you leave the floor, two pools of lamp oil to light with **F** under a pack, and floor traps
  that hurt monsters as well. Some floors also hold a hunter that stalks you, slips away twice and shuns lit braziers, or a
  prisoner to walk back to the stairs. None of it adds loot. `tests/surprises_check.gd` checks it,
  `tests/surprises_sim.gd` plays it with every specialization and `tests/surprises_look.gd` takes pictures.
- What lies on the floors and against the walls is scattered by `scripts/crypt_decor.gd`, which has a list for each
  section. Its models come from `art-src/crypt-decor/build_decor.py`, their painted wood, iron and bone from
  `paint_decor.py` beside it (pictures: `tests/crypt_props_look.gd`). Each section's ground is set in `FLOORS` in
  `scripts/crypt_builder.gd`.
- The quests down here come in chains, at least two for each section: one runs down to the section's last boss and one goes on the side.
  Brother Aldous, Captain Vane and Sister Wren start the first two. The first runs by the Ember Forge: Vane sends you to
  Old Ansgar, you light the forge for him, and he tempers your weapon before you can go after Morcant. Below that, four people wait by the stair where
  each section begins: Edda (floor 4), Tobin Marl (floor 7), Sigga (floor 10) and Wenna (floor 13). Each section's last boss quest also gives
  a piece of that section's set you don't have. Quest experience falls off past a section's level like the monsters' does.
- **The last door** (floor 15) shuts Vhalgrath in and opens only to someone blessed at the Forgotten Shrine in the southeast
  woods. Wenna sends you there early on floor 13 ("Four Arches in the Woods"), and the door itself says where to go. **F** at
  the altar gives the blessing, and afterwards the flame takes you back to Wenna or straight to the door. Characters who had
  already killed Vhalgrath have it open. `scripts/shrine.gd` and `scripts/last_door.gd`; `tests/shrine_check.gd` checks both.
- **Sourroot Camp** (floor 7, halfway down, where the Broken Deep waystone sets you down): a few Sourroot goblins who chew a
  bitter root so the Ember can't talk to them in their sleep, and who hate Skrag for it. Three hide tents, a fire and their junk.
  It is safe ground: no monster lives near it, monsters don't notice you inside and give up a chase into it, the hunter
  won't come in and no surprise lands there. Rikket sells healing draughts and buys anything; Snib lets you rest by the
  fire; Grandmother Vosk gives the Sourroot Grudge once you have found Tobin (three quests over floors 7 to 9, levels 11 to
  13: root bundles off the diggers, the orc slavers and the slave pens, the Ember Shrine's braziers and Skrag's cutthroats).
  The camp is `camps` in `data/barrow.json` (its tents and fire are in `props`), the goblins are in `data/npcs.json`
  (`look.monster` gives an NPC a monster's model). `tests/goblin_camp_check.gd` checks it; `tests/goblin_camp_look.gd` takes pictures.

### Tempering
- Old Ansgar's quests light the Ember Forge beside the keep. There a piece of gear can be heated up to three times, for silver and
  embers from the crypt, and each time you pick one of two changes. A risky fourth heat comes with his last quest.
- It is all in `data/tempering.json`; `scripts/tempering.gd` runs it and `tests/tempering_check.gd` checks it.

### Enchantments
- The last quest of each crypt chain teaches your class an enchantment for good: ten in all, for weapon, chest,
  gloves and boots, so you choose which four to wear. Open them from the character sheet (**C**, then Enchantments).
- Place one on the piece you wear in that slot. Moving it is free outside a fight, and selling the piece gives it back.
  Enchanted gear shows a gem in its corner, and an enchanted weapon glows.
- Everything they do is in `data/enchants.json`, with the format explained at its top; `scripts/enchants.gd` runs it.
- The map (**M**) shows the crypt floor you are on. The waystone in the fort's square goes to every waystone you have touched, and
  they all lead back to it (`fort_waystone` in `data/barrow.json`). So does the stone on the closed road south (`waystone` in
  `data/thornwatch_woods.json`), once touched.
- Layout, props and spawns are in `data/barrow.json`; creatures in `enemies.json`.
  With the packs in `assets/monsters`, `assets/dungeon` and `textures/crypt_*`, the crypt uses them; without them it uses code-made art.

### Loot, gear and vendors
- The body of a creature that drops something sparkles in the colour of the best thing on it (`scripts/loot_sparkle.gd`), and
  a rare find or better shows its name. Press **F** near the body or click it. With Auto Loot on (game menu), that takes everything from every body within
  8 m. What you get pops up right of the middle of the screen (`scripts/loot_feed.gd`).
- **B** opens your bags (50 slots) and **C** your character sheet. Click gear in your bags to wear it; hover to see its stats
  and how it compares with what you wear now. Click worn gear on the character sheet to take it off.
- A green arrow marks gear better than yours. **Ctrl-click** locks a piece, so it can't be sold or broken down. **Sort** puts the
  bags in order. At a merchant, epics, relics, set pieces and gear you have worked on are asked about before they are sold, and
  **Sell worse gear** clears out the rest. `tests/qol_check.gd` checks all this, the pause, the crypt map and the keys.
- Gear slots: helm, cloak, chest, bracers, gloves, legs, boots, necklace, two rings, main hand and off hand.
- Armour comes in three weights, shown on its tooltip (red when you can't wear it): **Light** for the Arcanist and Cleric,
  **Medium** for the Stalker (leather or mail), **Heavy** for the Warrior, shields included. Each class wears only its own
  weight; a Reckoning Cleric also wears Heavy, and finds plate with Intellect. Cloaks, necklaces, rings and plain bracers suit
  everyone. `weight` in `data/items.json`, `armor_weight` in `data/classes.json`, `wears` in `data/talents.json`;
  `tests/armor_weights_check.gd` checks it and `tests/armor_weights_look.gd` takes tooltip pictures.
  One set piece over the same piece from the last section is worth about one character level. Every set piece is rare or better,
  and stronger than its numbers in `items.json` by its section's `set_edge` in `data/finds.json`; found gear is measured without it.
  Each section's sets have their own weapon and shield models. Section 1 warriors and
  stalkers wear the Militia armour, and every set's Bracers show on the character. An item's
  `look.models` names a skinned .glb per slot; `assets/characters/authoring/build_militia.py` models
  the Militia ones. `look.fine` does the same for detailed sets that keep a light version for the Low
  graphics preset, such as every crypt set but the Militia (one `build_<set>.py` each, `build_arcanist.py` for all four Arcanist robes, `build_gladiator.py` for all four Gladiator mail sets, with shared tools in `armor_kit.py`). `look.shield_tint` and `look.weapon_tint` darken a pack's shield or weapon. The other body and armour pieces are rounded versions of Polytope's, made by
  `refine_parts.py` in the same folder.
- **Set bonuses**: wearing enough pieces of one set wakes its bonuses, one after another. A crypt section has an armour set for
  each class and a small set shared by all of them:
  - Sections 1, 2, 4 and 5: seven pieces of armour (helm to boots, cloak and bracers), bonuses at 3, 5 and 7. The first is a plain
    strength, the second changes one of your abilities, the third is a power that goes off in a fight.
  - Section 3: five pieces of armour, bonuses at 2, 3 and 5.
  - The Grave-King's Hoard (1): necklace and both rings. The Twin Manacles (2): both rings. The Lurker's Shroud (3): cloak, bracers,
    necklace and rings. The Queen's Jewels (4): necklace and both rings. The Demon's Due (5): weapon and necklace.

  The other weapons and jewellery belong to no set. A tempered piece still counts; a second copy of the same ring doesn't.
  The tooltip of any set piece shows the whole set (worn, in your bags, or not found yet) and its bonuses, and the comparison
  says which bonus a swap would gain or lose. All of it is in `data/armor_sets.json`, format at its top (`bonus_set` in `items.json` says which piece is whose); `scripts/armor_sets.gd`
  runs it, `tests/armor_sets_check.gd` checks it and `tests/armor_sets_look.gd` takes pictures.
- Capes swing with your movement (`scripts/cape_sim.gd`; looseness, breeze and ripple are the numbers at the top).
- What you wear shows on your character: chest and leg colours, helmet or hood, shield colour, sword or axe.
- **6** (or the red flask on the action bar) drinks a Healing Draught: 35% health, 30 second cooldown.
- Hilde the blacksmith is the main gear vendor. She sells common gear from the start, then brings out uncommon pieces at level 3,
  rare at 5 (weapons at 8) and epic at 12, marked up 2, 3 and 4 times (`items.json` vendors, `tiers`), and plain crypt armour for
  each section. Marta the quartermaster keeps common gear and Homeward Candles; Pell Ashby at the farmstead sells draughts.
- The shop window has three pages. **Buy** lists the goods in tabs, shows only gear for your class (press
  **For my class** to see all of it), sorts cheapest first, upgrades first or best first, and says under each
  piece how it compares with what you wear. **Sell** lists your bags, junk first, with **Sell all junk**.
  **Buy back** holds the last 30 things you sold, for what you got. Clicking items in your bags still sells them.
- Levelling: the woods' quests and kills take a new character to about level 4 or 5 before the crypt (its first floor is
  levels 4 to 5). Levels 1 to 8 need more experience than the old curve (`classes.json` xp_to_level `early`), and
  kills outside the crypt give 80% of the usual (`enemies.json` rules `world_xp_mult`).
- Quests also pay coin, and some give gear or draughts. A quest stays open until its reward fits in your bags.
- The Thornwatch Alpha always drops a rare (blue) item.

## Graphics presets
`data/graphics_presets.json` holds Low, Medium and High. Low is for an older machine
(short shadows, no grass, a nearer view distance). Medium is the default. All three draw at full resolution.
Edit the numbers there to tune them; no code changes needed.

## Grass and ground
The meadow's colours are in `data/art.json` under `nature` > `grass_colors`. The ground and the grass share
them, so changing one changes both. `GRASS_MIN` and `GRASS_MAX` at the top of `scripts/world_builder.gd` set
how thick the grass grows, and `grass_distance` in the graphics presets sets how far it is drawn.

## Real art and sound (included)
This download already has the art and sound in `assets/`, sorted one kind per folder.
`assets/README.md` lists every folder and what it is used for. The Output panel at the bottom
of Godot lists what loaded, on lines starting with `[art]`. Sizes, which weapon file each weapon
kind uses, how the weapon sits in the hand and the crypt props are set in `data/art.json`;
which sound plays for what is set in `data/audio.json`.

To add more later, drop files in the matching folder (subfolders are fine) and add a word from
the file name in `data/art.json`. For Poly Haven textures, pick JPG or PNG before you download:
the "Blender" download gives EXR maps that Godot can't open.

### What wasn't used from the asset folder, and why
- The HD and "GameReady" versions of the Fantasy Weapons sample: 12 to 90 MB each (too big to
  pull in here). The 25 low-poly weapons cover the same kinds.
- The `.blend` files: Blender-only, Godot can't open them.
- The EXR normal and roughness maps for the stone textures: their compression is one Godot can't
  read. The colour maps (and the wall's roughness JPG) are used.
- The FBX and Unreal/Unity duplicates of the props kit: the same props as the .obj files used.
- Arcade "bounce", "jump", "laser" and "explosion" sounds: they don't fit a fantasy game.
- The Ranger class is retired: it is off the title screen, and bows no longer drop or sell. Its data stays, so old Ranger
  characters still load. Adding "ranger" to `order` in `data/classes.json` brings it back.

## Folder layout
- `data/` game content as plain JSON: the zone layout, villagers, game settings, graphics presets,
  `enemies.json` (creatures, spawn points, creature rules) and `classes.json` (the classes' stats,
  abilities, experience curve), `adventurers.json` (the other adventurers and companion rules), `quests.json` (all quest text, objectives, rewards and
  gathering nodes) and `items.json` (every item, loot tables, vendors and prices), `barrow.json` (the crypt), and a file
  for each smaller system, named where it is described above. Most explain their format at the top, under `about`.
- `scripts/` engine code (GDScript). It reads the data files and builds everything.
- `assets/` the real art and sound (see `assets/README.md`). `scripts/art_assets.gd` loads them and `data/art.json` tunes them.
- `scenes/boot.tscn` the scene the game starts from. It checks that new art has been imported, then opens `scenes/main.tscn`, the game itself.
- `art-src/` the scripts and files that made our own art and placed things in the crypt. `library/` art packs the game doesn't use now.
- `tests/` the checks, simulations and picture tools. `docs/handoff/` notes between the people and accounts working on the game.

Keeping content in JSON and art in glTF means a later move to another engine (such as
Unreal) reuses all of it; only the scripts would need rewriting.

## Saves
Your character saves every 10 seconds and on quit, to Godot's user folder
(Project > Open User Data Folder). Delete a character from the Help panel.
- **Character slots:** Play on the title screen lists up to six characters. Click one and press Enter World,
  or New Character (or an empty slot) to make another. Delete asks for a second click first.
  Each slot has its own files: `emberfall_slot_N.json` and its crypt progress `emberfall_deep_N.json`.
  Characters from before slots join the list on the next start: `emberfall_save.json` and, when it
  holds a different character, `emberfall_save.json.bak` are each copied into a free slot. The old files
  stay where they are, and a character copied once isn't copied again.
- **Test characters:** turn on "Test character" when making one. It shows as TEST on the list and
  "(Test)" by its name in game, and only it can use **F1** (gain a level), **F2** (100 gold),
  **F3** (attune every waystone and travel to any of them or the fort) and **F4** (take no damage, on or off).
  `tests/character_slots_check.gd` checks slots, the old save's move and the test keys.

## Art style (look update)
- `scripts/stylized.gd` holds the painted look: soft wrap lighting, painted ground with cobbles and pebbles, brick, shingle and plank patterns, and the procedural trees (oak, birch, pine), bushes, rocks, grass clumps and wildflowers.
- Characters are rounder and more heroic, with plate pauldrons, a tabard, boots and bracers.
- Most environment pieces remain procedural, while selected landmarks use editable glTF assets.

## Forgotten Sanctuary
- The standalone environment is `scenes/forgotten_sanctuary.tscn`, built by
  `scripts/forgotten_sanctuary.gd`.
- Its walls, chapels, pillars, tombs and paving are a kit, `assets/ruins/sanctuary/sanctuary_ruins.glb`,
  made by `art-src/ruins/build_ruins.py` in the same painted plum stone as the crypt's entrance
  (`art-src/crypt-entrance`). `LAYOUT` in the script says where each piece stands.
- `overgrown()` in `scripts/world_data.gd` says where paving gives way to grass on the court, and `gloom()`
  how far the darker grass and the crimson and dead trees reach into the woods round it.
- The first model, `assets/ruins/forgotten_sanctuary_expanded.glb` and `assets/ruins/authoring/`, is kept
  but no longer used.
- The game moves the outdoor Barrow doorway farther from the forest boundary, preserves the
  perimeter trees, blends an irregular terrace into the woods, and seats paving stones against
  the terrain. Masonry collisions and the crypt transition remain in place.
- To use the environment in another scene, instantiate
  `res://scenes/forgotten_sanctuary.tscn` and call `build(world_data, world_builder, node)` with
  the Emberfall `WorldData`, `WorldBuilder`, and a `Node3D` parent.
