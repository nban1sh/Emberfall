extends RefCounted
## The ten wooden figures in the player's house. Each wears up to one piece in every place the player has
## one. What it wears is a box of its own in items.storage, one slot for each place in slot_order, so it is
## saved with the bags and counts as the player's.

const COUNT := 10
const HANDS := ["mainhand", "offhand"]

var main
var it
var st
var places: Array = []      # the gear places, in the order of a box's slots


func setup(main_ref) -> void:
	main = main_ref
	it = main.items
	st = it.storage
	places = it.data["slot_order"]
	for i in range(1, COUNT + 1):
		st.add_box(box(i), places.size(), "on a figure in your house", func(id): return it.item(id).has("slot"))


func box(i: int) -> String:
	return "mannequin_%d" % i


## What figure i wears: place -> item id.
func worn(i: int) -> Dictionary:
	var out := {}
	var s: Array = st.slots(box(i))
	for k in places.size():
		if s[k] != null:
			out[places[k]] = str(s[k]["id"])
	return out


func any_dressed() -> bool:
	return range(1, COUNT + 1).any(func(i): return not worn(i).is_empty())


func _two_hand(id: String) -> bool:
	return id != "" and bool(it.item(id).get("two_hand", false))


# ---------------- one piece ----------------
## The place on figure i that a piece would go: an empty finger first, and a second blade in the off
## hand only for a class that fights with two.
func place_for(i: int, id: String) -> String:
	var sl := str(it.item(id).get("slot", ""))
	var on := worn(i)
	if sl == "ring":
		return "ring2" if on.has("ring1") and not on.has("ring2") else "ring1"
	if sl == "mainhand" and on.has("mainhand") and not on.has("offhand") and it.can_off_hand(id) and it.can_off_hand(str(on["mainhand"])):
		return "offhand"
	return sl


## Bag slot b goes onto figure i, and what was in its place comes back to the bags. "" or what is wrong.
func put(i: int, b: int) -> String:
	var s = it.bags[b]
	if s == null:
		return ""
	var id := str(s["id"])
	if not it.item(id).has("slot"):
		return "A figure can only wear gear."
	return _put(i, "bags", b, place_for(i, id))


func _put(i: int, from: String, b: int, place: String) -> String:
	var id := str(st.slots(from)[b]["id"])
	var on := worn(i)
	if str(on.get(place, "")) == id:
		return "It is wearing one of those already."
	# a two-handed weapon and something in the other hand don't go together
	var clash := ""
	if place == "mainhand" and _two_hand(id) and on.has("offhand"):
		clash = "offhand"
	elif place == "offhand" and _two_hand(str(on.get("mainhand", ""))):
		clash = "mainhand"
	if clash != "" and st.move(box(i), places.find(clash), "bags") == 0:
		return "Your bags are full."
	st.move(from, b, box(i), places.find(place))
	return ""


## The piece in one place comes back to the bags. False when there is no room. With j it goes to that bag
## slot: gear there that belongs in the same place goes onto the figure, and for anything else the piece
## takes a free slot, so that nothing ends up where it can't be worn.
func take(i: int, place: String, j: int = -1) -> bool:
	if j >= 0 and it.bags[j] != null:
		if _fits(i, place, str(it.bags[j]["id"])) and _put(i, "bags", j, place) == "":
			return true
		j = -1
	return st.move(box(i), places.find(place), "bags", j) > 0


## Whether a piece can go in that place on figure i.
func _fits(i: int, place: String, id: String) -> bool:
	if str(it.item(id).get("slot", "")) == it.slot_kind(place):
		return true
	return place == "offhand" and it.can_off_hand(id) and it.can_off_hand(str(worn(i).get("mainhand", "")))


## Everything comes back to the bags. False when some of it had no room.
func strip(i: int) -> bool:
	for place in worn(i):
		if not take(i, place):
			return false
	return true


# ---------------- a whole set in one go ----------------
## Changes places between what the player wears and what figure i wears, all at once, so that nothing
## needs room in the bags. An empty figure takes everything. Otherwise only the places where it has
## something the player can wear change; the hands always change together. Returns how many pieces moved.
func swap(i: int) -> int:
	var theirs := worn(i)
	var mine: Dictionary = it.equip
	var change: Array = []
	if theirs.is_empty():
		change = mine.keys()
	else:
		for place in theirs:
			if not place in HANDS and it.can_equip(theirs[place]) == "":
				change.append(place)
		if _hands_fit(theirs):
			change.append_array(HANDS)
	if change.is_empty():
		return 0
	var had: Array = main.sets.on
	var slots: Array = st.slots(box(i))
	var n := 0
	for place in change:
		var a := str(mine.get(place, ""))
		var b := str(theirs.get(place, ""))
		if a == "" and b == "":
			continue
		n += 1
		slots[places.find(place)] = null if a == "" else {"id": a, "n": 1}
		if b == "":
			mine.erase(place)
		else:
			mine[place] = b
	it._refresh_stats()
	main.refresh_gear_look()
	main.sets.tell(had)
	it._changed()
	return n


## Whether what the figure holds can all go into the player's hands. A figure with no weapon keeps its
## shield, or the player would end up unarmed.
func _hands_fit(theirs: Dictionary) -> bool:
	if not theirs.has("mainhand"):
		return false
	for place in HANDS:
		var id := str(theirs.get(place, ""))
		if id == "":
			continue
		if it.can_equip(id) != "":
			return false
		if place == "offhand" and it.item(id).has("dmg") and not it.can_off_hand(id):
			return false
	return true


## The sets of which the player carries or stores pieces a figure could wear: name -> how many places they
## fill. Rings, and the blades of a class that fights with two, fill up to two.
func sets_at_hand() -> Dictionary:
	var out := {}
	for q in _loose():
		var nm := str(it.item(q["id"]).get("set", ""))
		if nm != "":
			if not out.has(nm):
				out[nm] = {}
			var sl := str(it.item(q["id"])["slot"])
			var most := 2 if sl == "ring" or it.can_off_hand(q["id"]) else 1
			out[nm][sl] = mini(most, int(out[nm].get(sl, 0)) + 1)
	for nm in out.keys():
		out[nm] = out[nm].values().reduce(func(a, b): return a + b, 0)
	return out


## Gear in the bags and in the bank.
func _loose() -> Array:
	var out: Array = []
	for nm in ["bags", st.shelf_box("gear")]:
		var s: Array = st.slots(nm)
		for k in s.size():
			if s[k] != null and it.item(str(s[k]["id"])).has("slot"):
				out.append({"from": nm, "k": k, "id": str(s[k]["id"])})
	return out


## Puts every piece of a set the player carries or stores onto figure i, the best of each. What it wore
## there goes where the new piece came from. The second of two like rings only goes on when there is no
## other, for a set counts them once. Returns how many pieces it got.
func dress(i: int, set_name: String) -> int:
	var n := 0
	for place in places:
		var best := {}
		for q in _loose():
			var item: Dictionary = it.item(q["id"])
			if str(item.get("set", "")) != set_name or not _fits(i, place, q["id"]):
				continue
			if best.is_empty() or _better(i, place, q["id"], best["id"]):
				best = q
		if best.is_empty():
			continue
		var on := worn(i)
		var now := str(on.get(place, ""))
		if now != "" and str(it.item(now).get("set", "")) == set_name and not _better(i, place, best["id"], now):
			continue
		if place == "offhand" and _two_hand(str(on.get("mainhand", ""))):
			continue
		if _put(i, best["from"], best["k"], place) == "":
			n += 1
	return n


## Whether piece a is the better one for that place than b: not a copy of the ring on the other hand, then
## the one worth more.
func _better(i: int, place: String, a: String, b: String) -> bool:
	var other := str(worn(i).get({"ring1": "ring2", "ring2": "ring1"}.get(place, ""), ""))
	if other != "":
		var twin: String = it.set_log.base_of(other)
		var a_like: bool = it.set_log.base_of(a) == twin
		var b_like: bool = it.set_log.base_of(b) == twin
		if a_like != b_like:
			return b_like
	return it._worth(it.item(a)) > it._worth(it.item(b))
