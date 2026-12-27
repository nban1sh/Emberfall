extends "res://scripts/mannequin_ui.gd"
## The window of a weapon rack in the player's house, beside the bags: its places, and what hangs in them
## (weapon_racks.gd, which is man here). It opens, closes and shines like the window of a figure.

var shields: GridContainer


func setup(hud_ref, racks_ref) -> void:
	key = "weapon_rack"
	hud = hud_ref
	man = racks_ref
	it = man.it
	var box: VBoxContainer = hud._panel(key, "Weapon Rack", 420, 330)
	hud._place(hud.panels[key], 0.5, 0.5, 0.5, 0.5, -600, -190, -180, 140)
	box.add_theme_constant_override("separation", 8)
	box.add_child(hud._label("Weapons", 14, hud.GOLD))
	grid = _row(box)
	box.add_child(hud._label("Shields", 14, hud.GOLD))
	shields = _row(box)
	strip_btn = hud._button("Take everything down", strip)
	box.add_child(strip_btn)
	var hint: Label = hud._wrap("Click a weapon or shield in your bags to hang it up, or click something here to take it back. Any kind will do, even one you can't use. It keeps its stats, embers and enchantment, and still counts as yours.", 12, hud.DIM)
	hint.custom_minimum_size = Vector2(370, 0)
	box.add_child(hint)


func _row(box: VBoxContainer) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 6)
	box.add_child(g)
	return g


func strip() -> void:
	if man.is_bare(i):
		return
	if not man.strip(i):
		hud.error("Your bags are full.")
	it.main.sfx("ui_bag")


## Bag slot b goes on the rack, in that place if it is given.
func put(b: int, place: int = -1) -> void:
	var err: String = man.put(i, b, place)
	if err != "":
		hud.error(err)
	else:
		it.main.sfx("ui_bag")
	it.ui.refresh()


func take(place: String, j: int = -1) -> void:
	if man.on(i)[int(place)] == "":
		return
	if man.take(i, int(place), j):
		it.main.sfx("ui_bag")
	else:
		hud.error("Your bags are full.")


func still_there(q: Dictionary) -> bool:
	return is_open() and q.has("figure") and man.on(i)[int(q["figure"])] == str(q["id"])


func refresh() -> void:
	if not is_open():
		return
	strip_btn.disabled = man.is_bare(i)
	hud._clear(grid)
	hud._clear(shields)
	var on: Array = man.on(i)
	for k in on.size():
		var id: String = on[k]
		var b: Button = it.ui._slot_button(id, take.bind(str(k)), 1, "bank")
		if id == "":
			b.set_meta("ghost", "sword" if man.kind_of(i, k) == "weapon" else "shield")
		b.set_drag_forwarding(
			func(_at): return null if id == "" else it.ui.pick_up(b, {"figure": str(k), "id": id}),
			func(_at, q): return q is Dictionary and q.has("bag"),
			func(_at, q): if it.ui._still_there(q): put(int(q["bag"]), k))
		(grid if man.kind_of(i, k) == "weapon" else shields).add_child(b)
