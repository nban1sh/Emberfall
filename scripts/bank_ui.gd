extends RefCounted
## The strongroom's window, beside the bags: three shelves (gear, materials, the rest) of what the player
## has left there (storage.gd). Opened by its keeper or at the big chest in the fort.

const KEY := "bank"
const SHELVES := [["gear", "Gear"], ["materials", "Materials"], ["other", "Other"]]
const REACH := 3.0          # metres from the chest at which it can be opened
const LEAVE := 7.0          # and at which the window closes again
const NPC := "gerda"       # its keeper (data/npcs.json)

var hud
var it
var st                      # items.storage
var shelf := "gear"
var chest := Vector2.ZERO   # where the big chest stands, in metres
var at := Vector2.ZERO      # the chest the window was opened at
var tabs: HBoxContainer
var grid: GridContainer
var room: Label
var tag: Label3D


func setup(hud_ref, items_ref) -> void:
	hud = hud_ref
	it = items_ref
	st = it.storage
	var wd = it.main.wd
	var sr: Array = wd.d["courtyard"]["strongroom"]
	var p: Vector3 = wd.tw(float(sr[0]), float(sr[1]))
	chest = Vector2(p.x, p.z)
	at = chest
	var box: VBoxContainer = hud._panel(KEY, "The Strongroom", 620, 540)
	hud._place(hud.panels[KEY], 0.5, 0.5, 0.5, 0.5, -650, -290, -30, 250)
	tabs = HBoxContainer.new()
	box.add_child(tabs)
	grid = GridContainer.new()
	grid.columns = 10
	grid.custom_minimum_size = Vector2(556, 332)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	var row := HBoxContainer.new()
	box.add_child(row)
	room = hud._label("", 15, hud.DIM)
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(room)
	var mats: Button = hud._button("Store materials", store_materials)
	mats.tooltip_text = "Puts every ember and other crafting material in your bags into the strongroom."
	row.add_child(mats)
	var sort: Button = hud._button("Sort", func():
		st.sort_box(st.shelf_box(shelf))
		it.main.sfx("ui_bag"))
	row.add_child(sort)
	var hint: Label = hud._wrap("Click something in your bags to store it, or something here to take it back. Shift-click moves one from a stack, and you can drag things too. Everything goes to its own shelf. Gear keeps its stats, embers, enchantment and lock.", 12, hud.DIM)
	hint.custom_minimum_size = Vector2(540, 0)
	box.add_child(hint)
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.0035
	tag.outline_size = 10
	tag.modulate = Color("#ffe6b8")
	tag.no_depth_test = true
	tag.visible = false
	it.main.add_child(tag)
	tag.position = Vector3(p.x, wd.ground_y(p.x, p.z) + 1.75, p.z)


func is_open() -> bool:
	return hud.panels[KEY].visible


func open() -> void:
	at = chest
	_show()


## Opens it at another chest that leads to the same shelves: the one in the player's cellar.
func open_from(where: Vector2) -> void:
	at = where
	_show()


func _show() -> void:
	hud.close_dialog()
	it.main.house.ui.close()
	if it.ui.vendor_visible():
		it.ui.close_vendor()   # a click in the bags must mean one thing
	if not is_open():
		hud.toggle_panel(KEY)
	hud.panels["bags"].visible = true
	it.ui.refresh()


func _far() -> float:
	return Vector2(it.main.P.x, it.main.P.z).distance_to(at)


## Opens the chest when the player stands at it (main.gd interact). Nearer the keeper, it's a talk.
func use() -> bool:
	at = chest if not is_open() else at
	if _far() > REACH or is_open():
		return false
	for e in it.main.ents:
		if e.kind == "npc" and Vector2(e.x - it.main.P.x, e.z - it.main.P.z).length() < _far():
			return false
	open()
	return true


## A few times a second (quests.gd): the words over the chest, and closing the window behind the player.
func check_range() -> void:
	if not is_open():
		at = chest
	var far := _far()
	tag.visible = far < REACH + 1.0 and not is_open()
	if tag.visible:
		tag.text = "Strongroom\n" + it.main.keys.fill("[{interact}] Open your chest")
	if is_open() and (far > LEAVE or it.main.P.dead):
		hud.close_panel(KEY)


# ---------------- moving things ----------------
func _amount() -> int:
	return 1 if Input.is_key_pressed(KEY_SHIFT) else 0


## A click on bag slot i while the window is open (items.gd use_bag).
func store(i: int, n: int = _amount(), j: int = -1) -> void:
	var s = it.bags[i]
	if s == null:
		return
	var id := str(s["id"])
	var to: String = st.shelf_of(id)
	if to != shelf:
		j = -1
	var all := n <= 0
	var had := int(s["n"])
	shelf = to   # so that the player sees where it went
	var went: int = st.deposit(i, n, j)
	if went == 0 or (all and went < had):
		hud.error("That shelf is full.")
	if went > 0:
		it.main.sfx("ui_bag")
	it.ui.refresh()


## Slot i of a shelf goes to the bags.
func take(nm: String, i: int, n: int = _amount(), j: int = -1) -> void:
	var s = st.slots(nm)[i]
	if s == null:
		return
	var had := int(s["n"])
	var went: int = st.move(nm, i, "bags", j, n)
	if went == 0 or (n <= 0 and went < had):
		hud.error("Your bags are full.")
	if went > 0:
		it.main.sfx("ui_bag")


func store_materials() -> void:
	var has: bool = it.bags.any(func(s): return s != null and st.shelf_of(str(s["id"])) == "materials")
	if not has:
		hud.error("You carry no materials.")
		return
	shelf = "materials"
	var went: int = st.deposit_materials()
	if went > 0:
		it.main.sfx("ui_bag")
		hud.chat("loot", "You store %d material%s." % [went, "" if went == 1 else "s"])
	if it.bags.any(func(s): return s != null and st.shelf_of(str(s["id"])) == "materials"):
		hud.error("That shelf is full.")
	it.ui.refresh()


## Whether what was picked up from a shelf is still in its slot.
func still_there(d: Dictionary) -> bool:
	var s = st.slots(str(d["box"]))[int(d["slot"])]
	return is_open() and s != null and str(s["id"]) == str(d["id"])


func _drop(d: Dictionary, i: int) -> void:
	if d.has("bag"):
		if it.ui._still_there(d):
			store(int(d["bag"]), 0, i)
	elif still_there(d) and st.move(str(d["box"]), int(d["slot"]), st.shelf_box(shelf), i) > 0:
		it.main.sfx("ui_bag")


# ---------------- drawing ----------------
func refresh() -> void:
	if not is_open():
		return
	hud._clear(tabs)
	for t in SHELVES:
		var key := str(t[0])
		var full: int = st.slots(st.shelf_box(key)).size() - st.free_slots(st.shelf_box(key))
		var b: Button = hud._button("%s (%d)" % [t[1], full], func():
			shelf = key
			refresh())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if key == shelf:
			hud.mark(b)
		tabs.add_child(b)
	hud._clear(grid)
	var nm: String = st.shelf_box(shelf)
	var list: Array = st.slots(nm)
	for i in list.size():
		var s = list[i]
		var id := "" if s == null else str(s["id"])
		var b: Button = it.ui._slot_button(id, func(): take(nm, i), 0 if s == null else int(s["n"]), "bank")
		b.set_drag_forwarding(
			func(_at): return null if id == "" else it.ui.pick_up(b, {"box": nm, "slot": i, "id": id}),
			func(_at, d): return d is Dictionary and (d.has("bag") or d.has("box")),
			func(_at, d): _drop(d, i))
		grid.add_child(b)
	room.text = "%d of %d places free" % [st.free_slots(nm), list.size()]
