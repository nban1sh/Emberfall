extends RefCounted
## The two weapon racks in the cellar of the player's house. Each holds any five weapons and two shields, whatever
## the class or the level, and shows them (house_rooms.gd hang). Like a figure's gear (mannequins.gd), what hangs on
## one is a box of its own in items.storage, one slot for each place, so it is saved with the bags and counts as
## the player's. The first WEAPONS places are for weapons and the rest for shields.

const COUNT := 2
const WEAPONS := 5
const SHIELDS := 2

var it
var st


func setup(main_ref) -> void:
	it = main_ref.items
	st = it.storage
	for i in range(1, COUNT + 1):
		st.add_box(box(i), WEAPONS + SHIELDS, "on a weapon rack in your house", func(id): return kind(id) != "")


func box(i: int) -> String:
	return "weapon_rack_%d" % i


## "weapon", "shield", or "" for what doesn't belong on a rack.
func kind(id: String) -> String:
	var d: Dictionary = it.item(id)
	if d.has("dmg") and d.has("slot"):
		return "weapon"
	return "shield" if str(d.get("slot", "")) == "offhand" else ""


func kind_of(place: int) -> String:
	return "weapon" if place < WEAPONS else "shield"


## What hangs on rack i: an item id for each place, "" where there is nothing.
func on(i: int) -> Array:
	return st.slots(box(i)).map(func(s): return "" if s == null else str(s["id"]))


func is_bare(i: int) -> bool:
	return on(i).all(func(id): return id == "")


## The first free place on rack i for a thing, or -1.
func place_for(i: int, id: String) -> int:
	var now := on(i)
	for k in WEAPONS + SHIELDS:
		if now[k] == "" and kind_of(k) == kind(id):
			return k
	return -1


## Whether a thing in the bags could go on rack i as it stands: what glows there.
func wants(i: int, id: String) -> bool:
	return kind(id) != "" and place_for(i, id) >= 0


## Bag slot b goes on rack i: in that place, changing with what hangs there, or in the first free one. "" or what
## is wrong.
func put(i: int, b: int, place: int = -1) -> String:
	var s = it.bags[b]
	if s == null:
		return ""
	var id := str(s["id"])
	var what := kind(id)
	if what == "":
		return "Only weapons and shields go on the rack."
	if place < 0 or kind_of(place) != what:
		place = place_for(i, id)
		if place < 0:
			return "There's no room for another %s on this rack." % what
	if on(i)[place] != id:   # one just like it hangs there already
		st.move("bags", b, box(i), place)
	return ""


## What hangs in a place comes back to the bags. False when there is no room. With j it goes to that bag slot,
## changing with what is there if that can hang in its place, and otherwise to a free one.
func take(i: int, place: int, j: int = -1) -> bool:
	if j >= 0 and it.bags[j] != null and kind(str(it.bags[j]["id"])) != kind_of(place):
		j = -1
	return st.move(box(i), place, "bags", j) > 0


## Everything comes back to the bags. False when some of it had no room.
func strip(i: int) -> bool:
	var now := on(i)
	for k in now.size():
		if now[k] != "" and not take(i, k):
			return false
	return true
