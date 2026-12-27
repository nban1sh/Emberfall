extends RefCounted
## The five wooden figures in the player's house. Each wears up to one piece in every place the player has
## one. What it wears is a box of its own in items.storage, one slot for each place in slot_order, so it is
## saved with the bags and counts as the player's.
##
## Each figure is for the armour set of one part of the crypt, figure 1 for the first, and takes nothing else
## (set_for). A Stalker has two sets in each part, one for either specialization, and the figure takes the one of
## the specialization they have now. Until Hilde has given the house away it takes any gear, as she asks for "a
## helmet or an old coat". What a figure wore before stays on it until the player takes it off.
##
## There used to be ten. What an old save has on the other five goes to the bank, or the bags (clear_out).

const COUNT := 5
const ONCE := 10
const HANDS := ["mainhand", "offhand"]

var main
var it
var st
var places: Array = []      # the gear places, in the order of a box's slots
var _sets := {}             # crypt section -> the set there for _for
var _for := []              # class and specialization


func setup(main_ref) -> void:
	main = main_ref
	it = main.items
	st = it.storage
	places = it.data["slot_order"]
	for i in range(1, ONCE + 1):
		st.add_box(box(i), places.size(), "on a figure in your house" if i <= COUNT else "in your house", func(id): return it.item(id).has("slot"))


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


## Gear on the figures that are gone goes to the bank, or to the bags when that is full. What fits in neither
## waits for the next time. Returns [how many went to the bank, to the bags, are left].
func clear_out() -> Array:
	var n := [0, 0, 0]
	for i in range(COUNT + 1, ONCE + 1):
		var s: Array = st.slots(box(i))
		for k in s.size():
			if s[k] == null:
				continue
			if st.move(box(i), k, st.shelf_box("gear")) > 0:
				n[0] += 1
			elif st.move(box(i), k, "bags") > 0:
				n[1] += 1
			else:
				n[2] += 1
	return n


func any_dressed() -> bool:
	return range(1, COUNT + 1).any(func(i): return not worn(i).is_empty())


func _two_hand(id: String) -> bool:
	return id != "" and bool(it.item(id).get("two_hand", false))


# ---------------- what it may wear ----------------
## Whether the figures still take anything: before the house is the player's.
func any_gear() -> bool:
	return not main.house._done(main.house.cfg["given"])


## The set figure i is for: the one for the player's class, and specialization, in that part of the crypt.
func set_for(i: int) -> String:
	var now := [str(main.p_class), str(main.talents.spec)]
	if _for != now:
		_for = now
		_sets = {}
		for id in it.defs:
			var d: Dictionary = it.defs[id]
			if d.has("set") and str(d["piece"]) == "chest" and now[0] in d["classes"] and (not d.has("specs") or now[1] in d["specs"]):
				_sets[int(d["section"])] = str(d["set"])
	return _sets.get(i, "")


## Whether a piece belongs to the set figure i is for. A Stalker's two sets share some pieces under two names.
func in_set(i: int, id: String) -> bool:
	var nm := set_for(i)
	if not it.item(id).has("set"):
		return false
	return str(it.item(id)["set"]) == nm or it.twins(it.set_log.base_of(id)).any(func(o): return str(it.defs[o]["set"]) == nm)


## Why figure i won't wear a piece, or "".
func why_not(i: int, id: String) -> String:
	if not it.item(id).has("slot"):
		return "A figure can only wear gear."
	return "" if any_gear() or in_set(i, id) else "This figure only takes the %s set." % set_for(i)


## Whether a piece could go on figure i as it stands: what glows in the bags.
func wants(i: int, id: String) -> bool:
	return why_not(i, id) == "" and str(worn(i).get(place_for(i, id), "")) != id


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
	return _put(i, "bags", b, place_for(i, id))


func _put(i: int, from: String, b: int, place: String) -> String:
	var id := str(st.slots(from)[b]["id"])
	var no := why_not(i, id)
	if no != "":
		return no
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
## Changes places between what the player wears and what figure i wears, all at once. An empty figure takes
## everything it may wear. Otherwise only the places where it has something the player can wear change; the
## hands always change together. What the player had on there and the figure doesn't take goes to the bags,
## and nothing at all changes when they have no room for it. Returns how many pieces moved, or -1 for no room.
func swap(i: int) -> int:
	var theirs := worn(i)
	var mine: Dictionary = it.equip
	var change: Array = []
	if theirs.is_empty():
		change = gives(i)
	else:
		for place in theirs:
			if not place in HANDS and it.can_equip(theirs[place]) == "":
				change.append(place)
		if _hands_fit(theirs):
			change.append_array(HANDS)
	if change.is_empty():
		return 0
	var loose: Array = change.filter(func(place): return mine.has(place) and why_not(i, str(mine[place])) != "")
	if loose.size() > it.free_slots():
		return -1
	var had: Array = main.sets.on
	var slots: Array = st.slots(box(i))
	var n := 0
	for place in change:
		var a := str(mine.get(place, ""))
		var b := str(theirs.get(place, ""))
		if a == "" and b == "":
			continue
		n += 1
		if place in loose:
			it.bags[it.bags.find(null)] = {"id": a, "n": 1}
			a = ""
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


## The places where the player wears something that figure i takes.
func gives(i: int) -> Array:
	return it.equip.keys().filter(func(place): return why_not(i, str(it.equip[place])) == "")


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


## The sets of which the player carries or stores pieces figure i could wear: name -> how many places they
## fill. Rings, and the blades of a class that fights with two, fill up to two.
func sets_at_hand(i: int) -> Dictionary:
	var out := {}
	for q in _loose():
		var nm := str(it.item(q["id"]).get("set", ""))
		if not any_gear():
			nm = set_for(i) if in_set(i, q["id"]) else ""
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
			if not _of(i, q["id"], set_name) or not _fits(i, place, q["id"]):
				continue
			if best.is_empty() or _better(i, place, q["id"], best["id"]):
				best = q
		if best.is_empty():
			continue
		var on := worn(i)
		var now := str(on.get(place, ""))
		if now != "" and _of(i, now, set_name) and not _better(i, place, best["id"], now):
			continue
		if place == "offhand" and _two_hand(str(on.get("mainhand", ""))):
			continue
		if _put(i, best["from"], best["k"], place) == "":
			n += 1
	return n


## Whether a piece counts as one of that set on figure i.
func _of(i: int, id: String, set_name: String) -> bool:
	return str(it.item(id).get("set", "")) == set_name or set_name == set_for(i) and in_set(i, id)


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
