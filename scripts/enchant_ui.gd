extends RefCounted
## The enchantment window, opened from the character sheet: the class's ten enchantments by the
## slot they go in, what each does, and a button to place it on the piece worn there.

const KEY := "enchants"
const W := 620.0
const H := 850.0

var hud
var en
var list: VBoxContainer


func setup(hud_ref, en_ref) -> void:
	hud = hud_ref
	en = en_ref
	var box: VBoxContainer = hud._panel(KEY, "Enchantments", W, H)
	var about: Label = hud._wrap("Powers for your gear. Crypt quests teach them for good. Press Place to put one on the piece you're wearing: it does nothing until then. Each piece holds one, and moving them is free whenever you aren't fighting.", 14, hud.DIM)
	about.custom_minimum_size = Vector2(W - 60.0, 0)
	box.add_child(about)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)


func toggle() -> void:
	hud.toggle_panel(KEY)
	refresh()


func refresh() -> void:
	if en.main.P == null or not hud.panels[KEY].visible:
		return
	# on a small screen or with a large interface the window shrinks and scrolls
	var h := minf(H, hud.game_box.size.y - 40.0)
	hud._place(hud.panels[KEY], 0.5, 0.5, 0.5, 0.5, -W / 2.0, -h / 2.0, W / 2.0, h / 2.0)
	hud._clear(list)
	var mine: Array = en.of_class()
	if mine.is_empty():
		list.add_child(hud._wrap("There are no enchantments for the %s yet." % en.main.combat.class_name_text(), 16))
	for slot in en.data["slots"]:
		var here := mine.filter(func(e): return e["slot"] == slot)
		if here.is_empty():
			continue
		var worn := str(en.main.items.equip.get(slot, ""))
		var row := HBoxContainer.new()
		list.add_child(row)
		row.add_child(hud._label(str(en.data["slots"][slot]), 17, hud.GOLD, true))
		row.add_child(hud._label("   " + ("nothing worn" if worn == "" else str(en.main.items.item(worn)["name"])), 14,
			hud.DIM if worn == "" else en.main.items.rarity_color(worn)))
		for e in here:
			list.add_child(_line(e, worn))


func _line(e: Dictionary, worn: String) -> Control:
	var id := str(e["id"])
	var known: bool = en.is_known(e)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(46, 46)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.modulate = Color.WHITE if known else Color(0.4, 0.4, 0.4)
	pic.draw.connect(func(): hud.draw_glyph(pic, e["icon"]))
	row.add_child(pic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(hud._label(str(e["name"]), 16, Color(str(e["color"])) if known else hud.DIM))
	var what: Label = hud._wrap(str(e["desc"]), 13, hud.INK if known else hud.DIM)
	what.custom_minimum_size = Vector2(350, 0)
	col.add_child(what)
	var on := str(en.placed.get(id, ""))
	if not known:
		var q: Dictionary = en.main.qs.by_id[str(e["quest"])]
		col.add_child(hud._label("Taught by the quest " + str(q["title"]), 13, hud.DIM))
		return row
	if on != "" and on != worn:
		col.add_child(hud._label("On your " + str(en.main.items.item(on)["name"]) + ", which you aren't wearing", 13, hud.GOLD))
	var b: Button
	if on != "" and on == worn:
		b = hud._button("Take off", en.take_off.bind(id))
		hud.mark(b)
	else:
		b = hud._button("Place", en.place.bind(id))
		b.disabled = worn == ""
	b.custom_minimum_size = Vector2(110, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	return row
