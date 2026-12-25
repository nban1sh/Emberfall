extends RefCounted
## What a quest pays, as pictures: each item in its slot with its name in the colour of its rarity and
## its tooltip, then coin, experience and anything the quest teaches or opens. Used by the talk window
## (hud.gd), for a quest on offer and one being handed in.

const PIC := Vector2(52, 52)
const XP := Color("#c9a7ff")


## handing_in: a set piece is shown as the very piece the player is about to get. Before that it is a
## question mark, since finding pieces on the way can change which one it will be.
static func build(hud, q: Dictionary, handing_in: bool) -> Control:
	var it = hud.main.items
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	var given = it.quest_item(q)
	if given is Array and it.defs.has(str(given[0])):
		_item(hud, grid, str(given[0]), int(given[1]))
	if q.has("set_piece"):
		var sec := int(q["set_piece"])
		var piece: String = it.missing_piece(sec, str(q["id"]))
		if piece == "":
			_coins(hud, grid, it.full_set_pay(sec), "You have the whole set")
		elif handing_in:
			_item(hud, grid, piece, 1)
		else:
			var tip := "A piece of this part of the crypt's armor set that you don't have yet."
			_cell(hud, grid, _pic(hud, func(c): _letters(c, "?", 30, hud.GOLD)), "Set piece", hud.GOLD, "One you don't have", tip)
	var en: Dictionary = hud.main.enchants.from_quest(str(q["id"]))
	if not en.is_empty():
		_cell(hud, grid, _pic(hud, func(c): hud.draw_glyph(c, en["icon"]), false), str(en["name"]), Color(str(en["color"])),
			"%s enchantment" % hud.main.enchants.slot_name(en),
			"%s\nYou learn it for good, and place it on your %s from your character sheet." % [en["desc"], hud.main.enchants.piece_name(en)])
	var opens: String = hud.main.tempering.opened_by(str(q["id"]))
	if opens != "":
		_cell(hud, grid, _pic(hud, _art.bind(_ember(hud, str(q["id"])))), "Ember Forge", Color("#ff9d4a"),
			"Unlocks " + opens.trim_suffix(" at the Ember Forge"), "Ansgar can use this to temper your gear.")
	if int(q.get("money", 0)) > 0:
		_coins(hud, grid, int(q["money"]), "")
	var xp: int = hud.main.qs.xp_of(q)
	if xp > 0:
		_cell(hud, grid, _pic(hud, func(c): _letters(c, "XP", 20, XP)), "%d experience" % xp, XP)
	return grid


static func _item(hud, grid: Control, id: String, n: int) -> void:
	var it = hud.main.items
	var d: Dictionary = it.item(id)
	var note := str(it.data["slots"].get(str(d.get("slot", "")), ""))
	if d.has("weight"):
		note += ", " + str(it.weight_name(str(d["weight"]))).to_lower()
	var slot: Button = hud.main.inv_ui._slot_button(id, func(): pass, n)
	var words := _cell(hud, grid, slot, str(d["name"]) + (" x%d" % n if n > 1 else ""), it.rarity_color(id), note)
	hud.main.inv_ui.hook_tip(words, id)


static func _coins(hud, grid: Control, m: int, note: String) -> void:
	_cell(hud, grid, _pic(hud, _art.bind(hud.painting("coins", "gear"))), hud.main.items.money_text(m), Color("#ffd24a"), note)


## One reward: its picture, and its name over a short note. Returns the words.
static func _cell(hud, grid: Control, pic: Control, title: String, col: Color, note: String = "", tip: String = "") -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(185, PIC.y)
	row.add_theme_constant_override("separation", 8)
	row.tooltip_text = tip
	grid.add_child(row)
	row.add_child(pic)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", -2)
	row.add_child(words)
	var parts := [hud._wrap(title, 15, col)]
	if note != "":
		parts.append(hud._wrap(note, 12, hud.DIM))
	for l in parts:
		l.custom_minimum_size = Vector2(125, 0)
		words.add_child(l)
	return words


static func _pic(hud, draw: Callable, framed: bool = true) -> Control:
	var c := Control.new()
	c.custom_minimum_size = PIC
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.draw.connect(func():
		if framed:
			c.draw_style_box(hud.main.inv_ui.slot_art, Rect2(Vector2.ZERO, PIC))
		draw.call(c))
	return c


static func _art(c: Control, tex: Texture2D) -> void:
	if tex != null:
		c.draw_texture_rect(tex, Rect2(Vector2.ZERO, PIC).grow(-6.0), false)


static func _letters(c: Control, text: String, size: int, col: Color) -> void:
	var f := ThemeDB.fallback_font
	var at := Vector2(0, PIC.y / 2.0 + size * 0.36)
	c.draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_CENTER, PIC.x, size, 4, Color.BLACK)
	c.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_CENTER, PIC.x, size, col)


## The painting of the ember a quest opens the forge to; the hottest one for the fourth heat.
static func _ember(hud, quest: String) -> Texture2D:
	var all: Array = hud.main.tempering.data["embers"]
	var e: Dictionary = all[-1]
	for x in all:
		if str(x["quest"]) == quest:
			e = x
	var icon: Array = hud.main.items.item(str(e["item"])).get("icon", [])
	return hud.painting(str(icon[2]), "gear") if icon.size() > 2 else null
