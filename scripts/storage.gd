extends RefCounted
## Boxes: places other than the bags where the player leaves things, such as the strongroom in the fort.
## Each box is a row of slots like items.bags (null or {"id", "n"}) with a name; "bags" stands for the
## bags themselves. They are saved in the character's own save together with the bags, in one write, so
## nothing can be lost or doubled between the two. Every way in or out goes through move().
##
## A new place (a mannequin, a wardrobe): add_box("mannequin_1", 10, "in your house", accepts) once,
## then move("bags", i, "mannequin_1") and back. accepts(id) -> bool says what may go in.

const BANK := {"gear": 60, "materials": 20, "other": 20}     # the strongroom's shelves, and slots on each

var items
var boxes := {}   # name -> {"slots": Array, "size": int, "accepts": Callable}
var _kept := {}   # boxes in the save which nobody has added yet: they are kept as they are


func setup(items_ref) -> void:
	items = items_ref
	for shelf in BANK:
		add_box(shelf_box(shelf), BANK[shelf], "in the bank", func(id): return shelf_of(id) == shelf)


## Makes a place known. What the save holds for it is put in at once.
func add_box(nm: String, size: int, where: String, accepts := Callable()) -> void:
	if boxes.has(nm):
		return
	boxes[nm] = {"slots": [], "size": size, "accepts": accepts}
	_fill(nm, _kept.get(nm, []))
	_kept.erase(nm)
	# counted as the player's own by the set drops and the save (items.gd stores)
	items.stores[nm] = {"where": where, "ids": _ids.bind(nm)}


func slots(nm: String) -> Array:
	return items.bags if nm == "bags" else boxes[nm]["slots"]


func free_slots(nm: String) -> int:
	return slots(nm).count(null)


func takes(nm: String, id: String) -> bool:
	if nm == "bags":
		return true
	var f: Callable = boxes[nm]["accepts"]
	return not f.is_valid() or bool(f.call(id))


# ---------------- moving ----------------
## Moves what is in slot i of one box to another, n of it or (0) the whole stack, and returns how many
## went. With j it goes to that slot, filling up a stack of the same thing or changing places with
## whatever is there; without, or when it can't, it joins its like and then takes the first free slot.
## What doesn't fit stays where it was.
func move(from: String, i: int, to: String, j: int = -1, n: int = 0) -> int:
	var src := slots(from)
	var dst := slots(to)
	if i < 0 or i >= src.size() or src[i] == null or (from == to and (j < 0 or i == j)):
		return 0
	var a: Dictionary = src[i]
	var id := str(a["id"])
	var have := int(a["n"])
	var want := have if n <= 0 else mini(n, have)
	if not takes(to, id):
		return 0
	var mx: int = items.stack_max(id)
	var left := want
	var order: Array = []
	if j >= 0 and j < dst.size():
		var b = dst[j]
		if b != null and str(b["id"]) != id and want == have and takes(from, str(b["id"])):
			src[i] = b
			dst[j] = a
			return _done(want)
		order.append(j)
	if from != to:
		order.append_array(range(dst.size()).filter(func(k): return dst[k] != null))
		order.append_array(range(dst.size()).filter(func(k): return dst[k] == null))
	for k in order:
		if left <= 0:
			break
		var put := 0
		if dst[k] == null:
			put = mini(left, maxi(1, mx))
			dst[k] = {"id": id, "n": put}
		elif str(dst[k]["id"]) == id:
			put = clampi(mx - int(dst[k]["n"]), 0, left)
			dst[k]["n"] = int(dst[k]["n"]) + put
		left -= put
	var went := want - left
	a["n"] = have - went
	if int(a["n"]) <= 0:
		src[i] = null
	return _done(went)


func _done(went: int) -> int:
	if went > 0:
		items._changed()
	return went


# ---------------- the strongroom ----------------
## The shelf a thing belongs on.
func shelf_of(id: String) -> String:
	var d: Dictionary = items.item(id)
	if d.has("slot"):
		return "gear"
	return "other" if d.has("use") or str(d.get("rarity", "")) == "poor" else "materials"


func shelf_box(shelf: String) -> String:
	return "bank_" + shelf


## Bag slot i goes into the strongroom, on its own shelf (at slot j, if that is given).
func deposit(i: int, n: int = 0, j: int = -1) -> int:
	if i < 0 or i >= items.bags.size() or items.bags[i] == null:
		return 0
	return move("bags", i, shelf_box(shelf_of(str(items.bags[i]["id"]))), j, n)


## Every crafting material in the bags goes into the strongroom. Returns how many went.
func deposit_materials() -> int:
	var went := 0
	for i in items.bags.size():
		var s = items.bags[i]
		if s != null and shelf_of(str(s["id"])) == "materials":
			went += deposit(i)
	return went


## Puts one box in the order the bags are sorted in.
func sort_box(nm: String) -> void:
	var s := slots(nm)
	var in_order: Array = items.in_order(s)
	for i in s.size():
		s[i] = in_order[i] if i < in_order.size() else null
	items._changed()


# ---------------- saving ----------------
func _ids(nm: String) -> Array:
	return slots(nm).filter(func(s): return s != null).map(func(s): return s["id"])


func reset() -> void:
	_kept = {}
	for nm in boxes:
		_fill(nm, [])


func to_save() -> Dictionary:
	var out := _kept.duplicate(true)
	for nm in boxes:
		var list: Array = slots(nm).map(func(s): return null if s == null else [s["id"], s["n"]])
		while not list.is_empty() and list[-1] == null:
			list.pop_back()
		out[nm] = list
	return out


## After finds.gd has read its records: a rolled piece is only known by them.
func from_save(sv) -> void:
	reset()
	if not (sv is Dictionary):
		return
	for nm in sv:
		if boxes.has(str(nm)):
			_fill(str(nm), sv[nm])
		elif sv[nm] is Array:
			_kept[str(nm)] = sv[nm]


## The ids in boxes nobody has added yet, whose records must stay in the save too.
func kept_ids() -> Array:
	var out: Array = []
	for nm in _kept:
		for s in _kept[nm]:
			if s is Array and s.size() == 2:
				out.append(str(s[0]))
	return out


func _fill(nm: String, list) -> void:
	var out: Array = []
	if list is Array:
		for s in list:
			out.append({"id": str(s[0]), "n": maxi(1, int(s[1]))} if s is Array and s.size() == 2 and items.known(str(s[0])) else null)
	# a box that has been made smaller still holds all that was in it
	out.resize(maxi(int(boxes[nm]["size"]), out.size()))
	boxes[nm]["slots"] = out
