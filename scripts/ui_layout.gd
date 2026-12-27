extends Control
## Moving the pieces of the screen around (game menu, "Move Interface"). While this is up the game is
## paused and every piece has a box over it that can be dragged. What is stored is how far each piece was
## moved from its usual place, in interface units, in a file of its own. The usual anchors stay, so a piece
## still follows its corner of the window, and it is pulled back on screen when the window is too small.

const PANEL := "layout"
const PATH := "user://emberfall_layout.json"
const EDGE := 4.0   # a moved piece stays at least this far inside the window

var hud
var moves: Dictionary = {}   # piece id -> Vector2, where the player put it
var _boxes: Dictionary = {}  # piece id -> the box that drags it
var _drag := ""


func setup(hud_ref) -> void:
	hud = hud_ref
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # nothing underneath is clicked while pieces are loose
	visible = false
	hud.game_box.add_child(self)
	hud.panels[PANEL] = self
	_load()
	_build()
	visibility_changed.connect(_on_shown)
	hud.ui_root.resized.connect(apply_all, CONNECT_DEFERRED)
	apply_all.call_deferred()   # once the party frames and the rest exist


## id, the name on the box, the controls that move together, and the box's usual rectangle.
func pieces() -> Array:
	var screen: Vector2 = hud.ui_root.size
	var list: Array = [
		_piece("player", "You", [hud.pf_box], _grown(hud.pf_box, 46, 0, 0, 34)),
		_piece("target", "Target", [hud.tf_box], _grown(hud.tf_box, 0, 0, 46, 34)),
		_piece("map", "Map", [hud.mini.get_parent().get_parent()]),
		_piece("quests", "Quest list", [hud.tracker, hud.tracker_line], Rect2(screen.x - hud.TRACKER_W - 12.0, maxf(262.0, _base(hud.mini.get_parent().get_parent()).end.y + 8.0), hud.TRACKER_W, 200.0)),
		_piece("chat", "Chat", [hud.chat_log.get_parent()]),
		_piece("menu", "Buttons", [hud.menu_grid]),
	]
	var bars: Array = [hud.bar_row, hud.xp_bar, hud.cast_bar]
	var talents = hud.main.talent_ui
	if talents != null and talents.meter != null:
		bars.append(talents.meter)
	list.append(_piece("bars", "Action bars", bars))
	var party = hud.main.party
	if party != null and not party.frames.is_empty():
		var group: Array = party.frames + party.rows
		var r := _base(party.frames[0]).merge(_base(party.frames[-1])).grow_individual(36, 0, 0, 16)
		list.append(_piece("group", "Group", group, r))
	if hud.loot_feed != null:
		var lr := _base(hud.loot_feed)
		list.append(_piece("loot", "Loot messages", [hud.loot_feed], Rect2(lr.position.x, lr.end.y - 130.0, lr.size.x, 130.0)))
	return list


func _piece(id: String, label: String, controls: Array, box := Rect2()) -> Dictionary:
	if not box.has_area():
		box = _base(controls[0])
		for c in controls.slice(1):
			box = box.merge(_base(c))
	return {"id": id, "name": label, "controls": controls, "box": box}


## Where a control would be had it not been moved.
func _base(c: Control) -> Rect2:
	return Rect2(c.position - moved(c), c.size)


func _grown(c: Control, l: float, t: float, r: float, b: float) -> Rect2:
	return _base(c).grow_individual(l, t, r, b)


func moved(c: Control) -> Vector2:
	return c.get_meta("moved", Vector2.ZERO)


## The move a piece really gets: the wanted one, held inside the window.
func _held(box: Rect2, want: Vector2) -> Vector2:
	if want == Vector2.ZERO:
		return want
	var low := Vector2(EDGE, EDGE) - box.position
	var high: Vector2 = hud.ui_root.size - Vector2(EDGE, EDGE) - box.end
	return Vector2(clampf(want.x, low.x, maxf(low.x, high.x)), clampf(want.y, low.y, maxf(low.y, high.y)))


func apply_all() -> void:
	for p in pieces():
		var d := _held(p["box"], moves.get(p["id"], Vector2.ZERO))
		for c in p["controls"]:
			var step := d - moved(c)
			if step == Vector2.ZERO:
				continue
			c.set_meta("moved", d)
			c.offset_left += step.x
			c.offset_right += step.x
			c.offset_top += step.y
			c.offset_bottom += step.y
		var b: Control = _boxes.get(p["id"])
		if b != null:
			b.position = p["box"].position + d
			b.size = p["box"].size


func move_piece(id: String, to: Vector2) -> void:
	for p in pieces():
		if p["id"] == id:
			moves[id] = _held(p["box"], to)
	apply_all()


func open() -> void:
	hud.close_panel("menu")
	hud.toggle_panel(PANEL)


func reset() -> void:
	moves.clear()
	apply_all()
	_save()


func _on_shown() -> void:
	_drag = ""
	if not visible:
		_save()
		return
	move_to_front()
	for p in pieces():
		if not _boxes.has(p["id"]):
			_add_box(p)
	apply_all()


func _build() -> void:
	var card := PanelContainer.new()
	card.name = "card"
	card.add_theme_stylebox_override("panel", hud.UiSkin.new("window"))
	hud._place(card, 0.5, 0.4, 0.5, 0.4, -230, -60, 230, 60)
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var l: Label = hud._label("Drag the boxes to move the pieces.", 17, hud.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	for it in [["Lock", func(): hud.close_panel(PANEL)], ["Standard Layout", reset]]:
		var b: Button = hud._button(it[0], it[1])
		b.custom_minimum_size = Vector2(180, 42)
		row.add_child(b)


func _add_box(p: Dictionary) -> void:
	var id: String = p["id"]
	var b := Panel.new()
	var sb: StyleBoxFlat = hud._sb(Color(0.9, 0.72, 0.36, 0.22), hud.GOLD, 6, 2, 0.0)
	b.add_theme_stylebox_override("panel", sb)
	b.mouse_default_cursor_shape = Control.CURSOR_MOVE
	var l: Label = hud._label(p["name"], 16, hud.INK, true)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	b.gui_input.connect(_on_box_input.bind(id))
	add_child(b)
	_boxes[id] = b


func _on_box_input(ev: InputEvent, id: String) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_drag = id if ev.pressed else ""
		if ev.pressed:
			_boxes[id].move_to_front()
		else:
			_save()
	elif ev is InputEventMouseMotion and _drag == id:
		for p in pieces():
			if p["id"] == id:
				# from where it is now, so a piece pushed against an edge comes back as soon as the mouse does
				move_piece(id, _held(p["box"], moves.get(id, Vector2.ZERO)) + ev.relative)


func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		return
	for id in parsed:
		var v = parsed[id]
		if v is Array and v.size() == 2:
			moves[id] = Vector2(float(v[0]), float(v[1]))


func _save() -> void:
	var out := {}
	for id in moves:
		if moves[id] != Vector2.ZERO:
			out[id] = [snappedf(moves[id].x, 0.1), snappedf(moves[id].y, 0.1)]
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out))
