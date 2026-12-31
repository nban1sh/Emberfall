# Design decisions (the owner's)
Changed by the owner only. The main account keeps this page up to date.

## The game
- Offline single-player RPG with the feel of a classic online RPG. Everything original, including move names.
- 3D, desktop first, Godot 4.
- Art: stylized, smooth and clear. The chunky low-poly dungeon look is not ruled out. Crypt reference: chunky
  bevelled carved stone, painted edge highlights, violet and teal light, pointed arches, warm skulls.
- Art direction, "fire in the dark" (2026-12-26): a warm, safe world above, a cold violet crypt below, fire linking them.
  Fort: honey stone, terracotta, deep blue. Woods: green with ember-orange leaves. Crypt: violet stone and pale bone.
  Strong orange is for fire and moments of power. Painted, not photographed: broad strokes, little fine detail.
  Emblem: a flame in a ring of chain. Names and titles in Cinzel, longer text in the plain letters.
- Free assets only, otherwise made in code or in Blender. No ice theme.
- Two factions: the Allied Powers (humans, halflings, dwarves, elves) and the Wild Tribes (orcs, trolls,
  minotaurs, imps). Only humans can be picked at launch.
- Classes: Warrior, Arcanist, Stalker, Cleric. The Ranger stays hidden. The Druid comes later.

## The crypt
- It is the main loop: delving deeper, in the manner of the first Diablo. The crypt comes before outdoor work.
- Level cap 50, not reached by the end of the crypt. Each section gives limited experience and needs most of
  the previous section's set. One level is worth about one piece of gear.
- Set pieces come from minibosses and the final boss, are at least blue, and are a little better than random
  blues. Collecting a set must not take so long that players give up on it.
- Bosses are much stronger than ordinary monsters. Ordinary ones stay fun to kill in numbers.
- Five braziers a floor, none right by the stairs. Unlit ones strengthen the boss. None in boss rooms.
- Monsters do not come back on a floor the player is working through.

## Keep
- The starting area keeps its layout and feel (its colors may follow the art direction). The music stays as it is.
- At least 30 frames a second on the target PC without lowering how anything looks.

## On hold
The Druid, and everything past floor 15 (endless floors, the mountain zone with the dwarves). Don't start or
suggest them.

The 17 weapon models in art-src/weapons-for-later/ (crystal greatsword, elven leaf blade, reaper's scythe and others) are saved
for what comes after the crypt. Don't put them in the game before then.
