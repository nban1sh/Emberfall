extends RefCounted
## The action bar: which ability, or usable item, sits on which of the twenty-four places of its two
## bars. hud.gd draws them, spellbook_ui.gd lists everything that can go on it. Each ability has one place at most, and
## the layout is kept in the character's save.

const ROW := 12      # places on each bar
const SIZE := 24     # the first bar's twelve, then the second's
const POTION := "potion"
const POTION_SLOT := 5   # the sixth place, between the first five abilities and the rest

var main
# What each slot holds: the potion, another usable item by its id, an ability or "". An ability that a specialization swaps for
# another (Pommel Strike for Skullcracker) is kept under the first one's id, so the new one takes over its place.
var slots: Array = []
var known: Dictionary = {}   # abilities that have had a place; one the player took off stays off


## The slot that an action of keys.gd stands for ("slot1" is 0), or -1.
func slot_for_action(act: String) -> int:
	return int(act.trim_prefix("slot")) - 1 if act.begins_with("slot") else -1


## The key of slot i, as the player reads it.
func key_name(i: int) -> String:
	return main.keys.name_of("slot%d" % (i + 1))


func _init() -> void:
	reset()


## Back to the standard layout. The abilities take their places at the next sync().
func reset() -> void:
	slots = []
	slots.resize(SIZE)
	slots.fill("")
	slots[POTION_SLOT] = POTION
	known = {}


func to_save() -> Dictionary:
	return {"slots": slots, "known": known.keys()}


## Reads a save. One from before the bar could be changed gets the standard layout, and one from
## before there were two bars keeps its first and has the second one empty.
func from_save(sv) -> void:
	reset()
	if not (sv is Dictionary and sv.get("slots") is Array and sv.get("known") is Array):
		return
	slots.fill("")
	for i in mini(SIZE, sv["slots"].size()):
		var id := str(sv["slots"][i])
		if not slots.has(id):
			slots[i] = id
	for id in sv["known"]:
		known[str(id)] = true


## Whether this is something from the bags: the potion, or anything else in items.json with a "use".
func is_item(id: String) -> bool:
	return id == POTION or main.items.item(id).has("use")


## The item in items.json behind a slot's id.
func item_of(id: String) -> String:
	return main.items.potion_id() if id == POTION else id


## The usable items that can be put on the bar, the potion first.
func usable() -> Array:
	var out: Array = [POTION]
	for id in main.items.defs:
		var use := str(main.items.defs[id].get("use", ""))
		if use == "mana" and main.combat.res_kind() != "mana":
			continue   # a class with no mana can't drink it
		if use != "" and id != main.items.potion_id():
			out.append(str(id))
	return out


## The id an ability is kept under.
func _home(id: String) -> String:
	return str(main.combat.abil.get(id, {}).get("base", id))


## Matches the bar to the abilities the player has now: drops those that are gone, places new ones.
func sync() -> void:
	var homes: Array = main.combat.kit.map(func(id): return _home(str(id)))
	for id in known.keys():
		if not homes.has(id):
			known.erase(id)
	for i in SIZE:
		if not is_item(slots[i]) and not homes.has(slots[i]):
			slots[i] = ""
	for i in homes.size():
		var id: String = homes[i]
		if known.has(id) or slots.has(id):
			known[id] = true
			continue
		var at := i if i < POTION_SLOT else i + 1
		if at >= SIZE or slots[at] != "":
			at = slots.find("")
		if at >= 0:
			slots[at] = id
		known[id] = true


## What slot i holds now: an ability id, an item's id (POTION for the draught) or "".
func at(i: int) -> String:
	for id in main.combat.kit:
		if _home(str(id)) == slots[i]:
			return str(id)
	return slots[i] if is_item(slots[i]) else ""


## The slot an ability or item sits on, or -1.
func slot_of(id: String) -> int:
	return slots.find(_home(id))


## Puts an ability or item on slot i. Moved from another slot, it trades places with what was
## there; fresh from the spellbook, it takes the place over.
func put(id: String, i: int) -> void:
	var from := slot_of(id)
	if from == i:
		return
	if from >= 0:
		slots[from] = slots[i]
	slots[i] = _home(id)
	_changed()


func remove(i: int) -> void:
	slots[i] = ""
	_changed()


func restore_default() -> void:
	reset()
	sync()
	_changed()


func _changed() -> void:
	main.sfx("ui_open")
	main.hud.refresh_bar()
	main._save()


## A key or click on slot i.
func use(i: int) -> void:
	if main.get_tree().paused:
		return
	var id := at(i)
	if id == POTION:
		main.items.drink_potion()
	elif is_item(id):
		main.items.use_item(id)
	elif id != "":
		main.use_ability(id)
