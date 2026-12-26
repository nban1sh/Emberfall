extends RefCounted
## What the player did on a crypt trip, and the small card that says so when they come out: floors seen and
## cleared, bosses beaten, creatures slain and the best piece of gear found.
##
## The count is trip["tally"] in omens.gd, so it lives as long as the trip does and is in the crypt save.
## omens.gd calls killed(), entered(), left(), clear() and tick(); items.gd calls found() for all the player gets.
##
## The card stops nothing and takes no clicks but the one on its X. It waits while the player fights, talks,
## has a window open or lies dead, and goes away by itself. Leaving again with nothing new done shows nothing.

const STAY := 14.0       # seconds on screen
const FADE := 0.4
const WIDE := 330.0

var main
var left_s := 0.0        # seconds the card still has to show, 0 for none
var box: PanelContainer
var _rows: VBoxContainer


func _init(main_ref) -> void:
	main = main_ref


# ---------------- counting ----------------
func _tally() -> Dictionary:
	var trip: Dictionary = main.omens.trip
	if not trip.get("tally") is Dictionary or trip["tally"].is_empty():
		trip["tally"] = {"floors": [], "slain": 0, "bosses": [], "best": {}, "told": ""}
	return trip["tally"]


func entered(fl: int) -> void:
	clear()
	var floors: Array = _tally()["floors"]
	if not floors.any(func(n): return int(n) == fl):   # read back from the save as floats
		floors.append(fl)


## The player has killed t.
func killed(t) -> void:
	if not _counts() or t.ex.get("risen", false):
		return
	var d: Dictionary = main.combat.ed["types"].get(t.mob_type, {})
	if d.get("object", false):
		return
	var y := _tally()
	y["slain"] = int(y["slain"]) + 1
	main.crypt.fallen.dirty = true   # the kill may have been saved before it got here
	if d.get("boss", false) and not d.get("echo", false) and not t.ex.get("echo", false):
		y["bosses"].append(str(d.get("name", t.name)))


## The player got an item. Only gear can be the best find: the rarer first, then the one from deeper down.
## Its name and colour are kept too, as the piece may be sold before the trip is over.
func found(id: String) -> void:
	var d: Dictionary = main.items.item(id)
	if not _counts() or not d.has("slot"):
		return
	var y := _tally()
	var rarity := str(d.get("rarity", "common"))
	var new := {"id": id, "name": str(d["name"]), "rarity": rarity, "worth": main.items._worth(d)}
	if y["best"].is_empty() or _beats(new, y["best"]):
		y["best"] = new
		main.crypt.fallen.dirty = true


func _beats(a: Dictionary, b: Dictionary) -> bool:
	var order: Array = main.items.data["rarity"].keys()
	var by: int = order.find(a["rarity"]) - order.find(b["rarity"])
	return by > 0 or by == 0 and float(a["worth"]) > float(b["worth"])


func _counts() -> bool:
	return main.omens.trip["on"] and main.omens.floor_n > 0


## How many of the trip's floors have none of their own creatures left.
func cleared() -> int:
	var busy := {}
	for m in main.crypt.all_mobs():
		if not m.dead and main.crypt.fallen.key_of(m) != "":
			busy[main.wd.crypt_level(m.hx / main.wd.C - main.wd.CT0)] = true
	return _tally()["floors"].filter(func(n): return not busy.has(int(n))).size()


# ---------------- the card ----------------
## The player has come out of the crypt.
func left() -> void:
	if not main.omens.trip["on"]:
		return
	var y := _tally()
	if int(y["slain"]) == 0 and y["best"].is_empty():
		return
	var done := "%d %s" % [int(y["slain"]), y["best"].get("id", "")]
	if done == str(y["told"]):
		return
	y["told"] = done
	main.omens._save()
	_fill(lines(), y["best"])
	left_s = STAY


## What the card says: [what, how much] for each line but the find.
func lines() -> Array:
	var y := _tally()
	var all := cleared()
	var out := [["Floors visited", str(y["floors"].size())]]
	if all > 0:
		out.append(["Floors cleared", str(all)])
	if not y["bosses"].is_empty():
		out.append(["Bosses beaten", str(y["bosses"].size())])
	out.append(["Creatures slain", str(int(y["slain"]))])
	return out


func clear() -> void:
	left_s = 0.0
	if box != null:
		box.visible = false


## Whether the card has to wait: it never shows in a fight, nor over a window or a talk.
func _wait() -> bool:
	return main.P.dead or main.combat.in_fight() or main.hud.any_panel_open() or main.hud.dialog_open()


## Every frame, from omens.gd.
func tick(dt: float) -> void:
	if left_s <= 0.0:
		return
	box.visible = not _wait()
	if not box.visible:
		return
	box.offset_top = 0.0      # as tall as its lines need, which is only known once they are laid out
	box.offset_bottom = 0.0
	left_s -= dt
	box.modulate.a = clampf(minf(left_s, STAY - left_s) / FADE, 0.0, 1.0)
	if left_s <= 0.0:
		clear()


func _fill(rows: Array, best: Dictionary) -> void:
	if box == null:
		_build()
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var hud = main.hud
	for r in rows:
		var row := _row(_rows)
		var what: Label = hud._label(r[0], 16, hud.DIM)
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(what)
		row.add_child(hud._label(r[1], 17, hud.INK))
	if not best.is_empty():
		_rows.add_child(hud._label("Best find", 16, hud.DIM))
		var row := _row(_rows)
		row.add_theme_constant_override("separation", 10)
		var id := str(best["id"])
		if not main.items.known(id):
			id = id.get_slice("~", 0)   # sold and forgotten: the plain kind it was made from
		var pic := Control.new()
		pic.custom_minimum_size = Vector2(40, 40)
		pic.draw.connect(func(): main.items.ui.draw_icon(pic, Rect2(Vector2.ZERO, pic.size), id))
		row.add_child(pic)
		var col := Color(str(main.items.data["rarity"].get(str(best["rarity"]), {}).get("color", "#ffffff")))
		var nm: Label = hud._label(str(best["name"]), 17, col, true)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.custom_minimum_size = Vector2(WIDE - 90.0, 0)   # or it first wraps at every letter
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(nm)
	_unclickable(_rows)


func _row(into: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	into.add_child(row)
	return row


## Clicks and the mouse wheel go through to the world.
func _unclickable(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		if k is Control and not k is Button:
			_unclickable(k)


func _build() -> void:
	var hud = main.hud
	box = PanelContainer.new()
	box.name = "TripSummary"
	box.add_theme_stylebox_override("panel", hud.UiSkin.new("tip"))
	hud._place(box, 0, 0.5, 0, 0.5, 20, 0, 20 + WIDE, 0)
	box.custom_minimum_size = Vector2(WIDE, 0)
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.visible = false
	var v := VBoxContainer.new()
	box.add_child(v)
	hud.window_head(v, "Crypt Trip", clear)
	_rows = VBoxContainer.new()
	v.add_child(_rows)
	_unclickable(box)
	hud.game_box.add_child(box)
