extends RefCounted
## The tempering window, opened by talking to the ember-smith: your gear on the left; on the right the
## chosen piece, the embers it can be heated with, and the two changes a heat offers.

const KEY := "temper"
const W := 940.0
const H := 720.0
const RIGHT := 540.0

var hud
var tp
var smith = null
var chosen := ""       # item id
var fuel := 1          # the ember picked for the next heat
var sure := ""         # the piece whose "Break it down" was clicked once
var gear: VBoxContainer
var side: VBoxContainer


func setup(hud_ref, tp_ref) -> void:
	hud = hud_ref
	tp = tp_ref
	var box: VBoxContainer = hud._panel(KEY, "The Ember Forge", W, H)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	gear = _scroll(row, false)
	side = _scroll(row, true)
	side.custom_minimum_size.x = RIGHT


func _scroll(into: Control, wide: bool) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
	into.add_child(s)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	s.add_child(v)
	return v


func open(npc) -> void:
	smith = npc
	if not hud.panels[KEY].visible:
		hud.toggle_panel(KEY)
	refresh()


## Closes the window when the player walks off.
func check_range() -> void:
	if not hud.panels[KEY].visible or smith == null:
		return
	if Vector2(smith.x - tp.main.P.x, smith.z - tp.main.P.z).length() > 7.0:
		hud.close_panel(KEY)


## The gear that can be tempered: what is worn first, then what is in the bags.
func _pieces() -> Array:
	var it = tp.main.items
	var out: Array = []
	for slot in it.data["slot_order"]:
		if it.equip.has(slot):
			out.append(str(it.equip[slot]))
	for s in it.bags:
		if s != null and it.item(s["id"]).has("slot"):
			out.append(str(s["id"]))
	return out


func refresh() -> void:
	if tp.main.P == null or not hud.panels[KEY].visible:
		return
	var h := minf(H, hud.game_box.size.y - 40.0)
	hud._place(hud.panels[KEY], 0.5, 0.5, 0.5, 0.5, -W / 2.0, -h / 2.0, W / 2.0, h / 2.0)
	hud._clear(gear)
	hud._clear(side)
	var it = tp.main.items
	var all := _pieces()
	if not chosen in all:
		chosen = "" if all.is_empty() else str(all[0])
		# a heat that still waits for a choice comes first
		for id in all:
			if not tp.offer_of(id).is_empty():
				chosen = id
				break
	var worn: int = it.equip.size()
	for i in all.size():
		if i == 0 or i == worn:
			gear.add_child(hud._label("Worn" if i < worn else "In your bags", 16, hud.GOLD, true))
		gear.add_child(_gear_line(str(all[i]), i < worn))
	if chosen == "":
		side.add_child(hud._wrap("You have no gear to heat.", 16))
		return
	_piece()


func _gear_line(id: String, worn: bool) -> Control:
	var it = tp.main.items
	var row := HBoxContainer.new()
	row.add_child(it.ui._slot_button(id, _choose.bind(id), 1, "worn" if worn else ""))
	var b: Button = hud._button(str(it.item(id)["name"]), _choose.bind(id))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", it.rarity_color(id))
	if id == chosen:
		hud.mark(b)
	row.add_child(b)
	return row


func _choose(id: String) -> void:
	chosen = id
	sure = ""
	tp.main.sfx("ui_ok")
	refresh()


func _text(s: String, size: int = 14, col = null) -> Label:
	var l: Label = hud._wrap(s, size, hud.INK if col == null else col)
	l.custom_minimum_size = Vector2(RIGHT - 30.0, 0)
	return l


func _piece() -> void:
	var it = tp.main.items
	var d: Dictionary = it.item(chosen)
	var had: Array = tp.list_of(chosen)
	side.add_child(_text(str(d["name"]), 20, it.rarity_color(chosen)))
	var most := int(tp.data["max_heats"])
	side.add_child(hud._label("Not tempered yet" if had.is_empty() else ("Heated %d of %d times" % [mini(had.size(), most), most]
		+ (", and once more at a risk" if tp.finished(chosen) else "")), 14, hud.DIM))
	for c in d.get("tempers", []):
		side.add_child(_change(c, Callable()))
	side.add_child(HSeparator.new())
	var o: Dictionary = tp.offer_of(chosen)
	if not o.is_empty():
		_offer(o)
	elif tp.finished(chosen):
		side.add_child(_text("The metal has nothing more to give. It is what you made it."))
	else:
		_fuel()
	_scrap()


## Breaking a spare piece down for its embers. It asks twice, because nothing brings the piece back.
func _scrap() -> void:
	var it = tp.main.items
	var got: Array = tp.scrap_of(chosen)
	if got.is_empty() or it.count(chosen) < 1:
		return
	side.add_child(HSeparator.new())
	if it.is_locked(chosen):
		side.add_child(_text("You have locked this piece, so Ansgar won't break it down. Ctrl-click it in your bags to unlock it.", 13, hud.DIM))
		return
	side.add_child(_text("Or have Ansgar break it down. The piece is gone for good, and you get %d %s." % [int(got[1]), it.item(got[0])["name"]], 13, hud.DIM))
	side.add_child(hud._button("Yes, destroy it" if sure == chosen else "Break it down", func():
		if sure != chosen:
			sure = chosen
		else:
			sure = ""
			tp.scrap(chosen)
		refresh()))


## Two changes to pick from.
func _offer(o: Dictionary) -> void:
	side.add_child(hud._label("The metal is hot. Pick one:", 17, hud.GOLD, true))
	for id in o["of"]:
		side.add_child(_change(tp.by_id[str(id)], func(): tp.pick(chosen, str(id))))
	if int(o["ember"]) == 0:
		side.add_child(_text("Both come with a flaw, and it stays. You can also let the piece cool as it was. The embers are spent either way.", 13, hud.DIM))
		side.add_child(hud._button("Let it cool", func(): tp.pick(chosen, "")))


func _change(c: Dictionary, take: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(46, 46)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.draw.connect(func(): hud.draw_glyph(pic, c["icon"]))
	row.add_child(pic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(hud._label(str(c["name"]), 16, Color(str(c["color"]))))
	var wide := RIGHT - (210.0 if take.is_valid() else 90.0)
	for line in [[str(c["desc"]), hud.INK], [str(c.get("flaw", "")), Color("#ff6a5a")]]:
		if line[0] != "":
			var l: Label = hud._wrap(line[0], 13, line[1])
			l.custom_minimum_size = Vector2(wide, 0)
			col.add_child(l)
	if take.is_valid():
		var b: Button = hud._button("Choose", take)
		hud.mark(b)
		b.custom_minimum_size = Vector2(100, 38)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	return row


## What the next heat takes, and the button.
func _fuel() -> void:
	var it = tp.main.items
	var risky: bool = tp.risky_next(chosen)
	if risky:
		side.add_child(hud._label("The fourth heat", 17, hud.GOLD, true))
		side.add_child(_text("One ember of every kind. It offers two strong changes, and each has a flaw that stays on the piece. It never breaks it." if tp.risky_known()
			else "Three heats are all it can take, for now. Ansgar speaks of a fourth, once every ember burns here."))
		if not tp.risky_known():
			return
	else:
		side.add_child(hud._label("Heat it with", 17, hud.GOLD, true))
		if not tp.ember_known(fuel):
			fuel = 1
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	side.add_child(row)
	for e in tp.data["embers"]:
		row.add_child(_ember(e, risky))
	if not risky:
		var e: Dictionary = tp.ember(fuel)
		side.add_child(_text("The %s Ember %s. You will be offered two changes and pick one. A piece takes the same ember twice at most." % [e["name"], e["what"]], 13, hud.DIM))
	var price: Array = tp.embers_needed(chosen, fuel).map(func(n): return "%d %s" % [int(n[1]), it.item(str(n[0]))["name"]])
	if tp.is_gift(chosen):
		side.add_child(_text("Cost: %s. Ansgar won't take any money for this one." % ", ".join(price)))
	else:
		side.add_child(_text("Cost: %s and %s.  You have %s." % [it.money_text(tp.cost(chosen)), "one of each ember" if risky else ", ".join(price), it.money_text(it.money)]))
	var no: String = tp.why_not(chosen, fuel)
	var b: Button = hud._button("Risk the fourth heat" if risky else "Heat it", _heat)
	b.custom_minimum_size = Vector2(0, 42)
	b.disabled = no != ""
	if no == "":
		hud.mark(b)
	side.add_child(b)
	if no != "":
		side.add_child(_text(no + ".", 13, Color("#ff9a7a")))


func _ember(e: Dictionary, risky: bool) -> Control:
	var n := int(e["n"])
	var known: bool = tp.ember_known(n)
	var id := str(e["item"])
	var b: Button = hud._button("", _set_fuel.bind(n))
	b.custom_minimum_size = Vector2(120, 104)
	b.disabled = not known or risky
	if known and not risky and n == fuel:
		hud.mark(b)
	b.draw.connect(func():
		var font := ThemeDB.fallback_font
		var ink := Color(str(e["color"])) if known else Color(0.45, 0.42, 0.4)
		if known:
			tp.main.items.ui.draw_icon(b, Rect2(36, 10, 48, 48), id)
		else:
			b.draw_circle(Vector2(60, 34), 16.0, Color(0, 0, 0, 0.5))
		b.draw_string(font, Vector2(0, 76), str(e["name"]), HORIZONTAL_ALIGNMENT_CENTER, 120, 15, ink)
		b.draw_string(font, Vector2(0, 94), "you have %d" % tp.main.items.count(id) if known else "not found yet", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(0.75, 0.7, 0.62)))
	return b


func _set_fuel(n: int) -> void:
	fuel = n
	refresh()


func _heat() -> void:
	var id: String = tp.heat(chosen, fuel)
	if id != "":
		chosen = id
		tp.main.forge.flare()
	refresh()
