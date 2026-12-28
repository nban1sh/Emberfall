# Stables built onto the inn; the chapel moves to the old stable spot
Account: second
Changed: the owner asked (Dec 28), with a picture of a paper-model stables. The Banked Fire has a three-bay
stable range on its west end with a railed straw yard and five horses, a front-facing timbered gable and an
outside stair. The "stable" building is gone from the map. The chapel now stands where it did, door facing west.
Files: data/thornwatch_woods.json (buildings, the inn, a lane, a few props), npcs.json, surprises.json,
classes.json (release_point), scripts/stables.gd (new), fort_square.gd, chapel_builder.gd (door_side), fort checks.
Watch out: the inn moved 1 tile north and the chapel is at x 138, to keep gaps open. The half doors and yard
rails are jumped, so nobody can be shut in. The horses are now placed in scripts/stables.gd (_horses), not
world_builder.gd. The stables are part of a house ("stables": true), not a building of kind "stable". Horses are only
placed; their models and movement were not touched.
Left open: speed on the GTX 1050 is not measured.
