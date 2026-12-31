extends Node
## The Settings window (Esc, then Settings): loudness, mouse speed, comfort and keys. It also keeps an ear on the
## keyboard while the game is paused, when main.gd hears nothing, and while a new key is being picked.

const PANEL := "settings"
const Comfort = preload("res://scripts/comfort.gd")
const SLIDER_W := 260.0

var hud
var main
var waiting := ""            # the action whose new key is being picked
var key_btns := {}           # action -> its button
var sliders := {}            # "all", "music", "effects" and "mouse" -> HSlider
var music_btn: Button
var quests_btn: Button        # whether the quest list makes room in a fight
var shake_btn: Button
var smooth_btn: Button        # fewer pixels while the game is slow (keep_smooth.gd)
var colors_btn: Button        # the colors of danger, with a patch of each beside it
var patches := {}            # "danger" and "safe" -> ColorRect
var note: Label


func setup(hud_ref) -> void:
	hud = hud_ref
	main = hud.main
	process_mode = Node.PROCESS_MODE_ALWAYS
	var box: VBoxContainer = hud._panel(PANEL, "Settings", 640, 700)
	hud.panels[PANEL].visibility_changed.connect(_stop_waiting)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)

	v.add_child(hud._label("Sound", 18, hud.GOLD, true))
	for s in [["all", "Everything"], ["music", "Music"], ["effects", "Effects and surroundings"]]:
		_slider(v, s[0], s[1], 0.0, 1.0, main.audio.levels[s[0]], func(x): main.audio.set_level(s[0], x))
	music_btn = hud._button("", func(): main.toggle_music_setting())
	music_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(music_btn)

	v.add_child(hud._label("Mouse", 18, hud.GOLD, true))
	_slider(v, "mouse", "Looking around", 0.25, 3.0, main.mouse_speed, func(x): main.mouse_speed = x)

	v.add_child(hud._label("Screen", 18, hud.GOLD, true))
	quests_btn = hud._button("", _toggle_quests)
	quests_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quests_btn.tooltip_text = "Shrinks: one line while you fight, hidden while you fight a boss"
	v.add_child(quests_btn)
	shake_btn = hud._button("", _toggle_shake)
	shake_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	shake_btn.tooltip_text = "Whether hard blows shake the camera"
	v.add_child(shake_btn)
	smooth_btn = hud._button("", _toggle_smooth)
	smooth_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	smooth_btn.tooltip_text = "On: while the game runs under 30 frames a second, the picture gets a little softer to speed it up"
	v.add_child(smooth_btn)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	colors_btn = hud._button("", _next_colors)
	colors_btn.tooltip_text = "The colors of marked ground, warnings and the ring under your target"
	row.add_child(colors_btn)
	for p in [["danger", "Danger"], ["safe", "Safe"]]:
		var c := ColorRect.new()
		c.custom_minimum_size = Vector2(22, 22)
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(c)
		patches[p[0]] = c
		row.add_child(hud._label(p[1], 14, hud.DIM))

	var top := HBoxContainer.new()
	v.add_child(top)
	var h: Label = hud._label("Keys", 18, hud.GOLD, true)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(h)
	top.add_child(hud._button("Standard keys", _standard))
	note = hud._label("", 14, hud.DIM)
	v.add_child(note)
	var grid: GridContainer = null
	var head := ""
	v.add_child(hud._wrap("For the action bars you can also hold Shift and press a key. S+1 on a button means Shift and 1.", 13, hud.DIM))
	for a in main.keys.LIST:
		if a[3] != head:
			head = a[3]
			v.add_child(hud._label(head, 15, hud.INK, true))
			grid = GridContainer.new()
			grid.columns = 4
			grid.add_theme_constant_override("h_separation", 12)
			v.add_child(grid)
		var nm: Label = hud._label(a[1], 14)
		nm.custom_minimum_size = Vector2(145, 0)
		grid.add_child(nm)
		var b: Button = hud._button("", _pick.bind(a[0]))
		b.custom_minimum_size = Vector2(108, 34)
		grid.add_child(b)
		key_btns[a[0]] = b
	refresh()


func _slider(into: Control, id: String, nm: String, lo: float, hi: float, now: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	into.add_child(row)
	var l: Label = hud._label(nm, 15)
	l.custom_minimum_size = Vector2(200, 30)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = now
	s.focus_mode = Control.FOCUS_NONE   # or the arrow keys would move it instead of the player
	s.scrollable = false                # the wheel scrolls the window
	s.custom_minimum_size = Vector2(SLIDER_W, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.add_theme_stylebox_override("slider", hud._sb(Color(0, 0, 0, 0.5), hud.LINE, 4, 1, 4.0))
	for st in ["grabber_area", "grabber_area_highlight"]:
		s.add_theme_stylebox_override(st, hud._sb(Color("#a87a3c"), hud.LINE, 4, 1, 4.0))
	row.add_child(s)
	var pc: Label = hud._label("%d%%" % roundi(now * 100.0), 15, hud.DIM)
	row.add_child(pc)
	s.value_changed.connect(func(x):
		on_change.call(x)
		pc.text = "%d%%" % roundi(x * 100.0))
	s.drag_ended.connect(func(_changed):
		main._save_settings()
		if id in ["all", "effects"]:
			main.sfx("coin"))   # to hear how loud it is now
	sliders[id] = s


func refresh() -> void:
	music_btn.text = "Music: " + ("On" if main.audio.music_on else "Off")
	quests_btn.text = "Quest list in fights: " + ("Shrinks" if main.calm_quests else "Stays open")
	shake_btn.text = "Camera shake: " + ("On" if Comfort.shake else "Off")
	smooth_btn.text = "Keep it smooth: " + ("On" if main.smooth.on else "Off")
	colors_btn.text = "Danger colors: " + str(Comfort.SETS[Comfort.colors]["name"])
	for p in patches:
		patches[p].color = Comfort.color(p)
	for a in key_btns:
		var b: Button = key_btns[a]
		b.text = "Press a key" if a == waiting else main.keys.name_of(a)
		b.add_theme_color_override("font_color", hud.GOLD if a == waiting else hud.INK)
	if waiting != "":
		note.text = "Press the new key for \"%s\". Esc keeps the old one." % _full_title(waiting)


func _toggle_quests() -> void:
	main.calm_quests = not main.calm_quests
	main._save_settings()
	refresh()


func _toggle_shake() -> void:
	Comfort.shake = not Comfort.shake
	if not Comfort.shake:
		main.shake_amt = 0.0
	main._save_settings()
	refresh()


func _toggle_smooth() -> void:
	main.smooth.set_on(not main.smooth.on, main.get_viewport())
	main._save_settings()
	refresh()


func _next_colors() -> void:
	Comfort.next_colors()
	main._save_settings()
	refresh()


func _pick(act: String) -> void:
	waiting = "" if waiting == act else act
	note.text = ""
	refresh()


## "Slot 3" alone could be on either bar.
func _full_title(act: String) -> String:
	for a in main.keys.LIST:
		if a[0] == act:
			return "%s, %s" % [a[3], a[1]] if act.begins_with("slot") else str(a[1])
	return act


func _stop_waiting() -> void:
	note.add_theme_color_override("font_color", hud.DIM)
	waiting = ""
	note.text = "Click a key to change it."
	refresh()


func _standard() -> void:
	main.keys.reset()
	_stop_waiting()
	hud.rewrite_keys()
	main._save_settings()


## A key pressed while one is being picked. Heard before anything else, so it does nothing but that.
func _input(event: InputEvent) -> void:
	if waiting == "" or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var bar_slot := waiting.begins_with("slot")
	if bar_slot and event.keycode == KEY_SHIFT:
		return   # wait for the key that goes with it
	take(event.keycode | (KEY_MASK_SHIFT if bar_slot and event.shift_pressed else 0))


func take(key: int) -> void:
	var act := waiting
	if key == KEY_ESCAPE:
		_stop_waiting()
		return
	if (key & KEY_CODE_MASK) in main.keys.FIXED:
		note.text = "That key always does the same thing. Press another."
		return
	var held: String = main.keys.blocked(act, key)
	if held != "":
		_stop_waiting()
		note.text = "Already taken: \"%s\" has that key. Give \"%s\" another key first, or press a different one." % [_full_title(held), _full_title(held)]
		note.add_theme_color_override("font_color", Color("#ffb04a"))
		return
	var other: String = main.keys.put(act, key)
	_stop_waiting()
	if other != "":
		note.text = "Already taken: \"%s\" had that key. It now has %s." % [_full_title(other), main.keys.name_of(other)]
		note.add_theme_color_override("font_color", Color("#ffb04a"))
	hud.rewrite_keys()
	main._save_settings()


## While the game is paused: Esc and the help key close the window, and F11 still works.
func _unhandled_input(event: InputEvent) -> void:
	if not get_tree().paused or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F11:
		main.toggle_fullscreen()
	elif event.keycode == KEY_ESCAPE or (main.keys.action(event.keycode) == "help" and hud.panels["help"].visible):
		hud.close_panels()
	else:
		return
	get_viewport().set_input_as_handled()
