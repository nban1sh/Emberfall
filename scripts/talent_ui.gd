extends RefCounted
## The talent window (N): one tree that starts as a trunk, a choice of two on every row, and splits
## into the two specializations; the boss powers stand beside it. Also the small meter over the
## experience bar: what the specialization stores (Resolve, Radiance, Zeal), the Kindling or Chill on
## the target, or a Reaver's Blood Price.

const TREE_W := 800.0
const ROW_H := 62.0
const NODE := 50.0
const APART := 38.0          # from the middle of a row to the middle of each of its two talents
const HEAD_H := 146.0        # the box that introduces a specialization
const HEAD_W := 384.0
const DARK := Color("#4a3d2a")
const FADED := Color("#8a7e6a")
const OPEN := Color("#5fd06a")

var hud
var tal
var box: VBoxContainer
var body: HBoxContainer
var head: Label
var respec_btn: Button
var menu_btn: Button
var meter: Control
var _meter_seen := ""


func setup(hud_ref, tal_ref) -> void:
	hud = hud_ref
	tal = tal_ref
	box = hud._panel("talents", "Talents (N)", 1240, 880)
	var row := HBoxContainer.new()
	box.add_child(row)
	head = hud._label("", 15, hud.DIM)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(head)
	respec_btn = hud._button("Reset talents", func(): tal.respec())
	row.add_child(respec_btn)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	body = HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	scroll.add_child(body)
	menu_btn = hud._button("Talents", toggle)
	menu_btn.tooltip_text = "Talents (N)"
	hud.menu_grid.add_child(menu_btn)
	meter = Control.new()
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud._place(meter, 0.5, 1, 0.5, 1, -165, -126, 165, -106)
	meter.draw.connect(_draw_meter)
	hud.game_box.add_child(meter)
	hud.game_box.move_child(meter, 0)   # under the windows, like the bars


func toggle() -> void:
	hud.toggle_panel("talents")
	refresh()


func refresh() -> void:
	var n: int = tal.waiting()
	menu_btn.text = "Talents (%d)" % n if n > 0 else "Talents"
	menu_btn.add_theme_color_override("font_color", hud.GOLD if n > 0 else hud.INK)
	if not hud.panels["talents"].visible or tal.main.P == null:
		return
	hud._clear(body)
	var t: Dictionary = tal.tree()
	respec_btn.visible = not t.is_empty()
	if t.is_empty():
		head.text = ""
		body.add_child(hud._wrap("The %s has no talents yet." % tal.main.combat.class_name_text(), 17))
		return
	var cost: int = tal.respec_cost()
	respec_btn.text = "Reset talents (%s)" % ("free" if cost == 0 else tal.main.items.money_text(cost))
	respec_btn.disabled = tal.picks.is_empty() and tal.spec == "" and tal.powers.is_empty()
	head.text = "Take one talent on each row as you level. Hover to read what they do."
	# on a small screen or with a large interface the window shrinks and scrolls
	var h := minf(880.0, hud.game_box.size.y - 40.0)
	hud._place(hud.panels["talents"], 0.5, 0.5, 0.5, 0.5, -620, -h / 2.0, 620, h / 2.0)
	_tree(t)
	body.add_child(VSeparator.new())
	_powers(t)


## Lays out the trunk, the fork and both branches, with the lines between them drawn behind.
func _tree(t: Dictionary) -> void:
	var trunk: Array = t["trunk"]
	var ids: Array = t["specs"].keys()
	var fork_y := trunk.size() * ROW_H + 26.0
	var rows_y := fork_y + HEAD_H + 10.0
	var most := 0
	for id in ids:
		most = maxi(most, t["specs"][id]["rows"].size())
	var c := Control.new()
	c.custom_minimum_size = Vector2(TREE_W, rows_y + most * ROW_H)
	body.add_child(c)
	var mid := TREE_W / 2.0
	var lines: Array = []   # [from, to, already walked]
	_rows(c, lines, trunk, mid, 0.0, true)
	var last := (trunk.size() - 0.5) * ROW_H
	var turn := fork_y - 13.0
	for i in ids.size():
		var id := str(ids[i])
		var sd: Dictionary = t["specs"][id]
		var x := TREE_W * (i + 0.5) / ids.size()
		var mine: bool = tal.spec == id
		lines.append([Vector2(mid, last), Vector2(mid, turn), mine])
		lines.append([Vector2(mid, turn), Vector2(x, turn), mine])
		lines.append([Vector2(x, turn), Vector2(x, rows_y + ROW_H / 2.0), mine])
		_spec_box(c, id, sd, Vector2(x - HEAD_W / 2.0, fork_y), int(t["spec_level"]))
		_rows(c, lines, sd["rows"], x, rows_y, mine)
	c.draw.connect(func():
		for walked in [false, true]:   # the walked path last, so it lies on top
			for l in lines:
				if l[2] == walked:
					c.draw_line(l[0], l[1], hud.GOLD if walked else DARK, 3.0))


## One stretch of rows going down from y, each a choice of two. mine: the player can walk it.
func _rows(c: Control, lines: Array, rows: Array, x: float, y: float, mine: bool) -> void:
	for i in rows.size():
		var r: Dictionary = rows[i]
		var cy := y + ROW_H * (i + 0.5)
		var got: String = tal.picked_on(r) if mine else ""
		var open: bool = mine and tal.main.P.lv >= int(r["level"])
		if i > 0:
			lines.append([Vector2(x, cy - ROW_H), Vector2(x, cy), got != ""])
		for k in 2:
			var o: Dictionary = r["options"][k]
			var side := -1.0 if k == 0 else 1.0
			var id := str(o["id"])
			var have := got == id
			var lit: bool = have or (open and got == "")
			var why := "Click to take this talent"
			if have:
				why = "Yours"
			elif not mine:
				why = "Belongs to a specialization you haven't chosen"
			elif not open:
				why = "Opens at level %d" % int(r["level"])
			elif got != "":
				why = "You took the other one. Reset your talents to change it"
			var b := _icon_button(o, why, have, lit)
			b.position = Vector2(x + side * APART - NODE / 2.0, cy - NODE / 2.0)
			if mine:
				b.pressed.connect(tal.pick.bind(r, id))
			c.add_child(b)
			lines.append([Vector2(x, cy), Vector2(x + side * (APART - NODE / 2.0), cy), have])
			var l: Label = hud._label(str(o["name"]), 14, _name_col(have, lit))
			l.size = Vector2(135, 22)
			l.position = Vector2(x + APART + NODE / 2.0 + 8.0 if k == 1 else x - APART - NODE / 2.0 - 143.0, cy - 12.0)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if k == 1 else HORIZONTAL_ALIGNMENT_RIGHT
			c.add_child(l)
		if not open:
			var lv: Label = hud._label("Level %d" % int(r["level"]), 12, Color("#c98a4a") if mine or tal.spec == "" else FADED)
			lv.position = Vector2(x + APART + NODE / 2.0 + 8.0, cy + 6.0)
			c.add_child(lv)


## The box at the head of a branch: what the specialization is, and the button that chooses it.
func _spec_box(c: Control, id: String, sd: Dictionary, at: Vector2, need_lv: int) -> void:
	var mine: bool = tal.spec == id
	var other: bool = tal.spec != "" and not mine
	var col := Color(str(sd["color"]))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", hud._sb(Color("#0f0b08"), DARK if other else col, 6, 2 if mine else 1, 8.0))
	p.position = at
	p.size = Vector2(HEAD_W, HEAD_H)
	if other:
		p.modulate = Color(0.6, 0.6, 0.6)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var nm: Label = hud._label(str(sd["name"]), 19, col, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	if tal.spec == "":
		if tal.main.P.lv >= need_lv:
			top.add_child(hud._button("Become a " + str(sd["name"]), tal.choose_spec.bind(id)))
		else:
			top.add_child(hud._label("Level %d" % need_lv, 13, Color("#c98a4a")))
	elif mine and not tal.gear_ok():
		top.add_child(hud._label("Needs a " + tal.needs_text(str(sd["needs"])), 13, Color("#ff6a5a")))
	var names: Array = []
	var ab: Dictionary = tal.tree()["abilities"]
	for aid in sd["add"] + sd.get("replace", {}).values():
		names.append(str(ab[aid]["name"]))
	for txt in [sd["passive"], "New abilities: " + ", ".join(names) + "."]:
		var l: Label = hud._wrap(str(txt), 13, hud.DIM)
		l.custom_minimum_size = Vector2(HEAD_W - 20.0, 0)
		v.add_child(l)


func _name_col(have: bool, lit: bool) -> Color:
	return hud.GOLD if have else (hud.INK if lit else FADED)


## The button of a talent or power: its picture, dark when it can't be had, gold-edged once taken.
func _icon_button(o: Dictionary, why: String, have: bool, lit: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(NODE, NODE)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "%s\n%s\n\n%s" % [o["name"], o["desc"], why]
	var border: Color = hud.GOLD if have else (OPEN if lit else DARK)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, hud._sb(Color("#0f0b08"), Color.WHITE if st == "hover" else border, 6, 2, 0.0))
	b.draw.connect(func():
		hud.draw_glyph(b, o["icon"])
		if not lit:
			b.draw_rect(Rect2(3, 3, b.size.x - 6, b.size.y - 6), Color(0.05, 0.05, 0.05, 0.72)))
	return b


func _powers(t: Dictionary) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	body.add_child(v)
	v.add_child(hud._label("Powers of the crypt", 20, hud.GOLD, true))
	var how: Label = hud._wrap("Kill a section's last boss, then take one of its two powers.", 13, hud.DIM)
	how.custom_minimum_size = Vector2(350, 0)
	v.add_child(how)
	for b in t["boss_powers"]:
		var boss := str(b["boss"])
		var open: bool = tal.slain.has(boss)
		var got := str(tal.powers.get(boss, ""))
		v.add_child(hud._label(str(b["name"]), 15, hud.INK if open else FADED, true))
		v.add_child(hud._label(str(b["where"]) + ("" if open else "  (not beaten yet)"), 12, hud.DIM))
		var row := HBoxContainer.new()
		v.add_child(row)
		for o in b["options"]:
			var id := str(o["id"])
			var have := got == id
			var lit := have or (open and got == "")
			var why := "Click to take this power"
			if have:
				why = "Yours"
			elif not open:
				why = "Beat %s to unlock this" % b["name"]
			elif got != "":
				why = "You took the other one. Reset your talents to change it"
			var cell := VBoxContainer.new()
			cell.custom_minimum_size = Vector2(172, 0)
			cell.add_theme_constant_override("separation", 1)
			row.add_child(cell)
			var bt := _icon_button(o, why, have, lit)
			bt.pressed.connect(tal.choose_power.bind(boss, id))
			cell.add_child(bt)
			var l: Label = hud._label(str(o["name"]), 13, _name_col(have, lit))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(l)


# ---------------- the meter ----------------
## Called every frame; redraws only when what it shows has changed.
func update_meter() -> void:
	var now := ""
	if tal.gear_ok():
		now = "%s/%d/%d/%d" % [str(_pips()), roundi(tal.blood_bonus() * 100.0), tal.momentum(), tal.main.combat.venom_on(tal.main.P.target)]
	if now != _meter_seen:
		_meter_seen = now
		meter.queue_redraw()


## [how many are lit, how many there are] on the meter; none for a specialization without.
func _pips() -> Array:
	var mx := int(tal.mod("max_resolve"))
	return [tal.resolve, mx] if mx > 0 else tal.casters.pips()


func _draw_meter() -> void:
	if not tal.gear_ok():
		return
	var col := Color(str(tal.spec_data()["color"]))
	var w := meter.size.x
	var pips := _pips()
	var mx: int = pips[1]
	if mx > 0:
		var gap := 6.0
		var pw := 30.0
		var x := (w - mx * pw - (mx - 1) * gap) / 2.0
		for i in mx:
			var r := Rect2(x + i * (pw + gap), 4, pw, 12)
			meter.draw_rect(r, Color(0, 0, 0, 0.6))
			if i < int(pips[0]):
				meter.draw_rect(r.grow(-1.0), col)
			meter.draw_rect(r, hud.LINE, false, 1.0)
	elif tal.mod("blood_price") > 0.0:
		_meter_bar(tal.blood_bonus() / tal.mod("blood_price"), "Blood Price +%d%%" % roundi(tal.blood_bonus() * 100.0), col)
	elif tal.mod("max_momentum") > 0.0:
		_meter_bar(tal.momentum() / tal.mod("max_momentum"), "Momentum %d" % tal.momentum(), col)
	elif tal.mod("max_venom") > 0.0:
		var doses: int = tal.main.combat.venom_on(tal.main.P.target)
		_meter_bar(doses / tal.mod("max_venom"), "Venom on target %d" % doses, col)


## A bar filled to k (0 to 1) with txt on it.
func _meter_bar(k: float, txt: String, col: Color) -> void:
	var f := ThemeDB.fallback_font
	var w := meter.size.x
	var r2 := Rect2(65, 2, w - 130, 15)
	meter.draw_rect(r2, Color(0, 0, 0, 0.6))
	meter.draw_rect(Rect2(r2.position, Vector2(r2.size.x * k, r2.size.y)), col)
	meter.draw_rect(r2, hud.LINE, false, 1.0)
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var at := Vector2((w - tw) / 2.0, 14)
	meter.draw_string_outline(f, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.9))
	meter.draw_string(f, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
