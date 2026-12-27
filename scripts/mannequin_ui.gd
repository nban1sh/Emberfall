extends RefCounted
## The window of one figure in the player's house, beside the bags: what it wears, one button to change
## places with it, and one for each set the player could dress it in (mannequins.gd).

const LEAVE := 3.6          # metres from the figure at which the window closes

var key := "mannequin"    # its panel in the hud
var hud
var it
var man                     # mannequins.gd
var i := 0                  # which figure
var at := Vector2.ZERO      # where it stands
var grid: GridContainer
var sets_box: VBoxContainer
var swap_btn: Button
var strip_btn: Button
var note: Label


func setup(hud_ref, man_ref) -> void:
	hud = hud_ref
	man = man_ref
	it = man.it
	var box: VBoxContainer = hud._panel(key, "Wooden Figure", 420, 470)
	hud._place(hud.panels[key], 0.5, 0.5, 0.5, 0.5, -600, -260, -180, 210)
	box.add_theme_constant_override("separation", 8)
	swap_btn = hud._button("", swap)
	swap_btn.custom_minimum_size = Vector2(0, 42)
	swap_btn.add_theme_font_size_override("font_size", 17)
	box.add_child(swap_btn)
	note = hud._wrap("", 12, hud.DIM)
	note.custom_minimum_size = Vector2(370, 0)
	box.add_child(note)
	grid = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	sets_box = VBoxContainer.new()
	box.add_child(sets_box)
	strip_btn = hud._button("Take everything off", strip)
	box.add_child(strip_btn)
	var hint: Label = hud._wrap("Gear that glows in your bags fits this figure. Click it to put it on, or click something here to take it back. It keeps its stats, embers and enchantment, and still counts as yours.", 12, hud.DIM)
	hint.custom_minimum_size = Vector2(370, 0)
	box.add_child(hint)


func is_open() -> bool:
	return hud.panels[key].visible


func open(n: int, where: Vector2) -> void:
	i = n
	at = where
	hud.close_dialog()
	if it.ui.vendor_visible():
		it.ui.close_vendor()   # a click in the bags must mean one thing
	if it.main.bank_ui.is_open():
		hud.close_panel(it.main.bank_ui.KEY)
	if not is_open():
		hud.toggle_panel(key)
	hud.panels["bags"].visible = true
	it.ui.refresh()


func close() -> void:
	if is_open():
		hud.close_panel(key)


## Whether a piece in the bags should glow: the window is open and the figure could wear it.
func wants(id: String) -> bool:
	return is_open() and id != "" and man.wants(i, id)


## A few times a second (house.gd): closes behind a player who has walked off.
func check_range() -> void:
	if is_open() and (it.main.P.dead or Vector2(it.main.P.x, it.main.P.z).distance_to(at) > LEAVE):
		close()


func _busy() -> bool:
	if it.main.combat.in_fight():
		hud.error("Not while you are fighting")
		return true
	return false


# ---------------- what the player does ----------------
func swap() -> void:
	if _busy():
		return
	var theirs: Dictionary = man.worn(i)
	if theirs.is_empty() and it.equip.is_empty():
		hud.error("You aren't wearing anything to give it.")
		return
	var left: int = theirs.values().filter(func(id): return it.can_equip(id) != "").size()
	var n: int = man.swap(i)
	if n <= 0:
		hud.error("Your bags are full." if n < 0 else ("You can't wear any of that." if not theirs.is_empty() else "You aren't wearing any of the %s set." % man.set_for(i)))
		return
	it.main.sfx("ui_bag")
	if left > 0:
		hud.chat("sys", "You can't wear %s of its pieces, so the figure keeps %s." % ["one" if left == 1 else str(left), "it" if left == 1 else "them"])


func strip() -> void:
	if man.worn(i).is_empty():
		return
	if not man.strip(i):
		hud.error("Your bags are full.")
	it.main.sfx("ui_bag")


func dress(set_name: String) -> void:
	if man.dress(i, set_name) > 0:
		it.main.sfx("ui_bag")


## A click on bag slot b while the window is open (items.gd use_bag).
func put(b: int) -> void:
	var err: String = man.put(i, b)
	if err != "":
		hud.error(err)
	else:
		it.main.sfx("ui_bag")
	it.ui.refresh()


func take(place: String, j: int = -1) -> void:
	if not man.worn(i).has(place):
		return
	if man.take(i, place, j):
		it.main.sfx("ui_bag")
	else:
		hud.error("Your bags are full.")


## Whether what was picked up here is still in its place.
func still_there(q: Dictionary) -> bool:
	return is_open() and q.has("figure") and str(man.worn(i).get(q["figure"], "")) == str(q["id"])


# ---------------- drawing ----------------
func refresh() -> void:
	if not is_open():
		return
	var on: Dictionary = man.worn(i)
	var free: bool = man.any_gear()
	swap_btn.text = "Swap with what you're wearing" if not on.is_empty() else "Give it everything you're wearing" if free else "Give it the pieces you're wearing"
	swap_btn.disabled = on.is_empty() and man.gives(i).is_empty()
	if free:
		note.text = "It takes your whole outfit, weapon and all." if on.is_empty() else "You put on all of this, and the figure takes what you had in those places."
	else:
		note.text = "This figure is for the %s set and wears nothing else." % man.set_for(i)
		if not on.is_empty():
			note.text += " If you swap, you put on all of this, and what it can't take goes to your bags."
	strip_btn.disabled = on.is_empty()
	hud._clear(grid)
	for place in man.places:
		var id := str(on.get(place, ""))
		var b: Button = it.ui._slot_button(id, take.bind(place), 1, "bank")
		if id == "":
			b.set_meta("ghost", {"feet": "boots", "mainhand": "sword", "offhand": "shield"}.get(it.slot_kind(place), it.slot_kind(place)))
		b.set_drag_forwarding(
			func(_at): return null if id == "" else it.ui.pick_up(b, {"figure": place, "id": id}),
			func(_at, q): return q is Dictionary and q.has("bag"),
			func(_at, q): if it.ui._still_there(q): put(int(q["bag"])))
		grid.add_child(b)
	hud._clear(sets_box)
	var sets: Dictionary = man.sets_at_hand(i)
	var names: Array = sets.keys().filter(func(nm): return sets[nm] >= (2 if free else 1))
	names.sort_custom(func(a, b): return sets[a] > sets[b])
	if not names.is_empty():
		sets_box.add_child(hud._label("Dress it from your bags and the bank", 14, hud.GOLD))
	for nm in names.slice(0, 3):
		sets_box.add_child(hud._button("%s (%d piece%s)" % [nm, sets[nm], "" if sets[nm] == 1 else "s"], dress.bind(nm)))
