extends RefCounted
## Who has died in the crypt on this trip (Nick, Dec 24: creatures don't come back on a floor the player
## is still busy with). A creature that stands on one of the crypt's own places (barrow.json "spawns")
## stays dead until the trip is over, through dying, taking the stairs and quitting; then the crypt fills
## up again. omens.gd says what a trip is and keeps the list in its trip, so it is in the crypt save:
## trip["dead"] holds a key per creature and trip["sprung"] the ambushes whose creatures all died.
## Bosses also keep their own time to come back (enemies.json "respawn"), however many trips that takes.
##
## combat.gd gives such a creature its key as the third entry of m.spawn and calls on_kill() and stays_down().

const PER_FRAME := 3.0   # milliseconds a frame for filling the crypt while the player is outside

var main
var gone: Array = []     # m.spawn of the dead whose bodies have been cleared away
var dirty := false       # there are deaths the crypt save doesn't know of yet


func setup(main_ref) -> void:
	main = main_ref


## A place's key, from its creature and its tile in barrow.json. Two creatures that share a tile share
## the key, which is then on the list once for each that has died.
static func key(type: String, pt: Array) -> String:
	return "%s@%s,%s" % [type, float(pt[0]), float(pt[1])]


static func key_of(m) -> String:
	return str(m.spawn[2]) if m.spawn.size() > 2 else ""


func on_kill(m) -> void:
	if key_of(m) != "":
		main.omens.trip["dead"].append(key_of(m))
		dirty = true


## combat.gd is clearing this body away: true if nothing takes its place on this trip.
func stays_down(m) -> bool:
	if key_of(m) == "" or not m.dead or not main.omens.trip["dead"].has(key_of(m)):
		return false
	gone.append(m.spawn)
	return true


## Writes new deaths to the crypt save.
func flush() -> void:
	if dirty and main.crypt.deep_loaded:
		dirty = false
		main.omens._save()


# ---------------- ambushes ----------------
func is_sprung(id: String) -> bool:
	return main.omens.trip["sprung"].has(id)


## Every creature of an ambush is dead or gone. It is over for this trip if the player's side killed
## them all; those that only crumbled when the player fell lie in wait again.
func ambush_over(id: String, mobs: Array) -> void:
	if not mobs.is_empty() and mobs.all(func(m): return m.hp <= 0.0) and not is_sprung(id):
		main.omens.trip["sprung"].append(id)
		dirty = true


# ---------------- the crypt fills up again ----------------
## The trip is over: everyone comes back, but a boss only once its own time has passed, unless the player
## reset the dungeon at a waystone (bosses_too). They are put on combat.gd's list of creatures to come;
## tick() lets them in, or fill() all at once.
func refill(bosses_too := false) -> void:
	main.omens.trip["dead"] = []
	main.omens.trip["sprung"] = []
	for ev in main.crypt.events.values():
		if not ev["armed"] and ev["mobs"].all(func(m): return m.dead):
			ev.merge({"armed": true, "mobs": [], "t": 0.0}, true)
	var cb = main.combat
	for m in main.crypt.all_mobs():
		if m.dead and key_of(m) != "" and (bosses_too or not _boss(m) or cb.now > m.respawn_at):
			_take(m)
	for s in gone:
		cb.to_come(s)
	gone = []


func _boss(m) -> bool:
	return bool(main.combat.ed["types"][m.mob_type].get("boss", false))


func fill() -> void:
	main.combat.spawn_rest()


## Every frame while the player is outside.
func tick() -> void:
	if main.combat.any_to_come():
		main.combat.spawn_some(PER_FRAME)
		if not main.combat.any_to_come():
			main.crypt._park(0)


## A character's crypt save has been read: whoever died on the trip it was made in is dead, and
## everyone else is there.
func from_save() -> void:
	dirty = false
	var left := {}
	for k in main.omens.trip["dead"]:
		left[k] = int(left.get(k, 0)) + 1
	var back: Array = []
	for s in gone:
		if int(left.get(s[2], 0)) > 0:
			left[s[2]] -= 1
		else:
			back.append(s)
	for s in back:
		gone.erase(s)
		main.combat.to_come(s)
	if not back.is_empty():
		fill()
	for alive in [false, true]:   # bodies that still lie there count first
		for m in main.crypt.all_mobs():
			var k := key_of(m)
			if k == "" or m.dead == alive or int(left.get(k, 0)) == 0:
				continue
			left[k] -= 1
			if alive:
				_take(m)


## Takes a creature or its body out of the world and remembers its place.
func _take(m) -> void:
	gone.append(m.spawn)
	main.combat.remove(m)
	for lv in main.crypt.parked:
		main.crypt.parked[lv].erase(m)
	m.m["root"].queue_free()
