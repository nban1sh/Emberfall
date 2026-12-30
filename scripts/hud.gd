extends CanvasLayer
const Opening := preload("res://scripts/opening.gd")
const Notice := preload("res://scripts/notice.gd")
## All on-screen interface: title screen, player frame, minimap, chat log, menus, map and help.

const RewardView = preload("res://scripts/reward_view.gd")
const JournalUI = preload("res://scripts/journal_ui.gd")
const UiSkin = preload("res://scripts/ui_skin.gd")
const SpeechBox = preload("res://scripts/speech_box.gd")
const StatusRow = preload("res://scripts/status_row.gd")
const TargetPortrait = preload("res://scripts/target_portrait.gd")
const LootFeed = preload("res://scripts/loot_feed.gd")
const SettingsUI = preload("res://scripts/settings_ui.gd")
const TitleScreen = preload("res://scripts/title_screen.gd")
const DeathRecap = preload("res://scripts/death_recap.gd")
const UnitFrame = preload("res://scripts/unit_frame.gd")
const FloorStatus = preload("res://scripts/floor_status.gd")
const UiLayout = preload("res://scripts/ui_layout.gd")
const TILE_COLORS := ["#557d3a", "#a68e60", "#3478a0", "#2b4a22", "#8a857b", "#77756f", "#7a5a3a", "#9a968c", "#a8a070", "#5a5e52", "#9a9284"]
const GOLD := Color("#e6b85c")
const INK := Color("#f3e8d2")
const DIM := Color("#b7a98f")
const LINE := Color("#6d5530")
# Saved with characters by their place in these lists: add new ones at the end.
const FACE_STYLE_NAMES := ["Steady", "Weathered", "Square", "Lean", "Long", "Broad", "Youthful", "Hawkish"]
const HAIR_STYLE_NAMES := ["Shaved", "Swept back", "Tousled", "Fringe", "Side swept", "Topknot", "Bob", "Ponytail", "Braid", "Long", "Crest", "Shaved sides", "Curls", "Bald"]
const HAIR_STYLE_NAMES_F := {1: "Shoulder length", 2: "Tied low"}
const BEARD_NAMES := ["Clean", "Full", "Goatee", "Stubble", "Moustache", "Short", "Long", "Braided", "Chops"]
const TATTOO_NAMES := ["None", "War band", "Claws", "Chin lines", "Brow dots", "Eye rune", "Curls", "Star", "Woven jaw"]
const BODY_TATTOO_NAMES := ["None", "Arm bands", "Flame sleeve", "Serpents", "Wings", "Chest star", "Back runes", "Slashes", "Collar"]
const SCAR_NAMES := ["None", "Eye", "Cheek", "Claw marks", "Nose and lip"]

var main
var wd
var game: Dictionary
var serif: Font
var ui_root: Control
var title_screen: TitleScreen   # the first screen: Play, Settings, What's New, Exit
var title_box: PanelContainer
var name_edit: LineEdit
var skin_row: GridContainer
var hair_row: GridContainer
var eye_row: HBoxContainer
var cont_btn: Button          # on character creation: back to the character list
var create_exit_btn: Button   # on character creation when there is no character list to go back to
var test_btn: Button          # on character creation: makes the new character a test character
var sel_test := false
var sel_background := "soldier"
var background_row: HBoxContainer
var background_desc: Label
var select_box: PanelContainer   # the character select screen
var slot_box: VBoxContainer
var slot_note: Label
var play_btn: Button
var new_btn: Button
var del_slot_btn: Button
var del_slot_armed := false
var sel_skin := ""
var sel_hair := ""
var sel_eyes := ""
var sel_female := false
var sel_face := 0
var sel_hair_style := 1
var sel_beard := 1
var gender_btn: Button
var face_btn: Button
var hair_style_btn: Button
var beard_btn: Button
var sel_marks := {"tattoo": 0, "body_tattoo": 0, "ink": "", "scar": 0}
var mark_btns := {}
var ink_row: HBoxContainer
var gear_btn: Button
var face_view_btn: Button
var sel_class := "warrior"
var class_row: HBoxContainer
var class_desc: Label
var game_box: Control
var fps_label: Label
var zone_label: Label
var mini: Control
var clock_label: Label
var found_label: Label
var map_foot: HBoxContainer    # the clock and the landmarks found, under the small map outdoors
var floor_status: FloorStatus   # what stands there in the crypt: braziers lit and the boss's strength
var chat_log: RichTextLabel
var gfx_btn: Button
var walk_btn: Button
var ui_btn: Button
var menu_gfx: Button
var menu_ui: Button
var menu_loot: Button
var menu_tips: Button
var banner_label: VBoxContainer   # the big words over the picture: a carved line, and plainer ones under it
var death_text: Label
var banner_tween: Tween
var notices: Notice
var panels := {}
var big_map: Control
var disc_grid: GridContainer
var map_tex: ImageTexture
var crypt_tex: ImageTexture
const CRYPT_FLOOR := Color("#6e675c")
var del_btn: Button
var del_armed := false
var xp_bar: Control
var tf_box: UnitFrame         # the target's frame
var pf_box: UnitFrame         # the player's own frame
var pf_status: StatusRow     # active effects under the player's frame, and under the target's
var tf_status: StatusRow
var tf_portrait: TargetPortrait   # the round picture in the target's frame
var bar_row: VBoxContainer   # the two action bars, the second above the first
var menu_grid: GridContainer
var bar_btns: Array = []   # the action bar's slots, in key order
var slots := {}            # ability id -> the slot it sits on
var potion_cd_seen := 0
var bar_drag := -1         # the bar slot being dragged from
var combat_ref
var err_label: Label
var err_tween: Tween
var death_box: PanelContainer
var death_recap: DeathRecap    # what killed the player
var death_tint: ColorRect
var qref
var dlg_box: VBoxContainer
var dlg_npc = null
var dlg_say := ""
var tracker: VBoxContainer
var tracker_line: Label    # what the quest list shrinks to in a fight
var tracker_state := 0     # QUESTS_ALL, QUESTS_LINE or QUESTS_NONE
var tracker_tween: Tween
enum { QUESTS_ALL, QUESTS_LINE, QUESTS_NONE }
const TRACKER_FADE := 0.25
const TRACKER_W := 290.0   # quest text wraps at this width
var journal                 # the J window: quests and lore (journal_ui.gd)
var cast_bar: Control
var speech: SpeechBox
var settings                # settings_ui.gd: sound, mouse and keys
var loot_feed = null        # loot_feed.gd: pop-ups for what the player gets
var layout: UiLayout = null # ui_layout.gd: moving the pieces of the screen
var ask_box: VBoxContainer
var ask_yes := Callable()
var pause_cover: ColorRect
var map_title: Label
var _keyed: Array = []      # [control, property, text with keys in braces]: rewritten when a key changes
const PAUSING := ["menu", "settings", "help", "layout"]   # windows that stop the game while they are up
const WAY_BLUE := Color("#7fb4ff")


## Writes the keys into a control's text, now and again whenever the player changes them (keys.gd fill()).
func keyed(c: Object, prop: String, text: String) -> void:
	_keyed.append([c, prop, text])
	c.set(prop, main.keys.fill(text))


func rewrite_keys() -> void:
	for k in _keyed:
		if is_instance_valid(k[0]):
			k[0].set(k[1], main.keys.fill(k[2]))
	for i in bar_btns.size():
		bar_btns[i].set_meta("k", main.bar.key_name(i))
		bar_btns[i].queue_redraw()
	main.spellbook_ui.refresh()


## What needs the rest of the game to be there first (main.gd _ready).
func setup_extras() -> void:
	loot_feed = LootFeed.new()
	loot_feed.setup(self)
	settings = SettingsUI.new()
	add_child(settings)
	settings.setup(self)
	ask_box = _panel("ask", "Are you sure?", 420, 200)
	pause_cover = ColorRect.new()
	pause_cover.color = Color(0, 0, 0, 0.45)
	pause_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_cover.visible = false
	game_box.add_child(pause_cover)
	layout = UiLayout.new()
	layout.setup(self)
	for k in PAUSING:
		panels[k].visibility_changed.connect(_sync_pause)


## The world stands still while the game menu, the settings or the help are open. A dark sheet over
## the rest of the screen keeps the action bar and the other windows from being used meanwhile.
func _sync_pause() -> void:
	var on: bool = main.started and PAUSING.any(func(k): return panels[k].visible)
	if on == get_tree().paused:
		return
	get_tree().paused = on
	pause_cover.visible = on
	if on:
		main._end_drag()
		if main.crypt.panel != null:
			main.crypt.panel.visible = false
		pause_cover.move_to_front()
		for k in PAUSING:
			panels[k].move_to_front()


## Asks before something that is hard to undo. on_yes runs when the player agrees.
func ask(text: String, yes: String, on_yes: Callable) -> void:
	_clear(ask_box, 1)
	var l := _wrap(text, 16)
	l.custom_minimum_size = Vector2(360, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ask_box.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	ask_box.add_child(row)
	ask_yes = on_yes
	for b in [_button(yes, answer.bind(true)), _button("Cancel", answer.bind(false))]:
		b.custom_minimum_size = Vector2(140, 42)
		row.add_child(b)
	panels["ask"].visible = true
	panels["ask"].move_to_front()


func answer(yes: bool) -> void:
	close_panel("ask")
	var cb := ask_yes
	ask_yes = Callable()
	if yes and cb.is_valid():
		cb.call()


func setup(main_ref, world, game_data: Dictionary) -> void:
	main = main_ref
	wd = world
	game = game_data
	serif = load("res://assets/ui/title/cinzel_extrabold.ttf")   # the game name's own lettering, the same on every computer
	_make_map_texture()
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = _make_theme()
	ui_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # painted frames and icons are shown small
	add_child(ui_root)
	_build_title()
	_build_select()
	_build_game()
	title_screen = TitleScreen.new()
	ui_root.add_child(title_screen)
	title_screen.setup(self)


# ---------------- helpers ----------------
func _sb(bg: Color, border: Color, radius: int = 8, bw: int = 1, margin: float = 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


func _make_theme() -> Theme:
	var th := Theme.new()
	th.set_stylebox("panel", "PanelContainer", UiSkin.new("tip"))
	th.set_stylebox("normal", "Button", UiSkin.new("button"))
	th.set_stylebox("hover", "Button", UiSkin.new("button_hover"))
	th.set_stylebox("pressed", "Button", UiSkin.new("button_pressed"))
	th.set_stylebox("disabled", "Button", UiSkin.new("button_pressed", Color(1, 1, 1, 0.55)))
	th.set_stylebox("panel", "TooltipPanel", UiSkin.new("tip"))
	th.set_color("font_color", "TooltipLabel", INK)
	th.set_stylebox("scroll", "VScrollBar", _sb(Color(0, 0, 0, 0.35), LINE, 4, 0, 4.0))
	th.set_stylebox("grabber", "VScrollBar", _sb(Color("#7d5a2c"), LINE, 4, 1, 0.0))
	th.set_stylebox("grabber_highlight", "VScrollBar", _sb(Color("#a87a3c"), GOLD, 4, 1, 0.0))
	th.set_stylebox("grabber_pressed", "VScrollBar", _sb(Color("#c08c48"), GOLD, 4, 1, 0.0))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("normal", "LineEdit", _sb(Color("#120d08"), LINE, 6, 1, 8.0))
	th.set_stylebox("focus", "LineEdit", _sb(Color("#120d08"), GOLD, 6, 1, 8.0))
	th.set_color("font_color", "Label", INK)
	th.set_color("font_color", "Button", INK)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", Color(0.55, 0.5, 0.42))
	th.set_color("font_color", "LineEdit", INK)
	th.set_color("default_color", "RichTextLabel", INK)
	th.set_font_size("font_size", "Label", 16)
	th.set_font_size("font_size", "Button", 16)
	th.set_font_size("font_size", "LineEdit", 17)
	th.set_font_size("normal_font_size", "RichTextLabel", 15)
	th.set_constant("separation", "VBoxContainer", 6)
	th.set_constant("separation", "HBoxContainer", 6)
	th.set_constant("outline_size", "Label", 0)
	return th


func _label(text: String, size: int = 16, col: Color = INK, heading: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if heading:
		l.add_theme_font_override("font", serif)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


## Shows a button as the chosen one, or the one to press.
func mark(b: Button) -> void:
	b.add_theme_stylebox_override("normal", UiSkin.new("button_hover"))


## A round metal button: "close", "left" or "right".
func round_button(nm: String, cb: Callable) -> Button:
	var b := _button("", cb)
	b.custom_minimum_size = Vector2(38, 38)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.icon = UiSkin.picture(nm)
	b.expand_icon = true
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_color_override("icon_hover_color", Color(1.35, 1.3, 1.2))
	b.add_theme_color_override("icon_pressed_color", Color(0.7, 0.7, 0.7))
	return b


## A choice with an arrow on each side; "cycle" takes 1 for the next one and -1 for the one before.
func _chooser(into: Container, cycle: Callable) -> Button:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(row)
	row.add_child(round_button("left", cycle.bind(-1)))
	var b := _button("", cycle.bind(1))
	b.custom_minimum_size = Vector2(130, 36)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	row.add_child(round_button("right", cycle.bind(1)))
	return b


## The top of a window: its title on a plate in the middle, the X on the right. Gives back the title.
func window_head(v: Container, title: String, on_close: Callable) -> Label:
	var top := HBoxContainer.new()
	v.add_child(top)
	var left := Control.new()   # as wide as the X, so the plate sits in the middle
	left.custom_minimum_size = Vector2(38, 0)
	top.add_child(left)
	var t := _label(title, 21, GOLD, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	t.add_theme_stylebox_override("normal", UiSkin.new("plate"))
	top.add_child(t)
	var x := round_button("close", on_close)
	x.tooltip_text = "Close"
	top.add_child(x)
	return t


func _place(c: Control, al: float, at: float, ar: float, ab: float, x0: float, y0: float, x1: float, y1: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = x0
	c.offset_top = y0
	c.offset_right = x1
	c.offset_bottom = y1


func _make_map_texture() -> void:
	var w: int = wd.W
	var h: int = wd.H - wd.TOP
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var cols: Array = []
	for c in TILE_COLORS:
		cols.append(Color(c))
	for y in h:
		for x in w:
			img.set_pixel(x, y, cols[wd.gt(x, y + wd.TOP)])
	map_tex = ImageTexture.create_from_image(img)
	if wd.has_crypt():
		var ci := Image.create(wd.CW, wd.CH, false, Image.FORMAT_RGB8)
		for y in wd.CH:
			for x in wd.CW:
				ci.set_pixel(x, y, CRYPT_FLOOR if wd.cmap[y * wd.CW + x] != wd.WL else Color("#141210"))
		crypt_tex = ImageTexture.create_from_image(ci)


# ---------------- title screen ----------------
func _build_title() -> void:
	title_box = PanelContainer.new()
	title_box.add_theme_stylebox_override("panel", UiSkin.new("window"))
	# Tall enough for the appearance buttons and Enter without scrolling on a 1080-high screen.
	_place(title_box, 0, 0.5, 0, 0.5, 24, -532, 644, 532)
	ui_root.add_child(title_box)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	title_box.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	v.add_child(_label(str(game.get("title", "Chained Embers")), 42, GOLD, true))
	var tag := _label(str(game.get("tagline", "")), 16, DIM)
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tag)
	for f in game.get("factions", []):
		var fp := PanelContainer.new()
		fp.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.03), LINE, 8, 1, 8.0))
		v.add_child(fp)
		var fv := VBoxContainer.new()
		fp.add_child(fv)
		var fh := HBoxContainer.new()
		fh.add_theme_constant_override("separation", 12)
		fv.add_child(fh)
		fh.add_child(_label(str(f["name"]), 19, Color(str(f["color"])), true))
		fh.add_child(_label(str(f["desc"]), 13, DIM))
		var row := HBoxContainer.new()
		fv.add_child(row)
		for r in f["races"]:
			var playable: bool = r["playable"]
			var b := Button.new()
			b.text = str(r["name"]) + ("" if playable else " (later)")
			b.disabled = not playable
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(128, 32)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if playable:
				mark(b)
			row.add_child(b)
	v.add_child(_label("Class", 13, DIM))
	class_row = HBoxContainer.new()
	class_row.add_theme_constant_override("separation", 4)
	v.add_child(class_row)
	class_desc = _label("", 13, INK)
	class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	class_desc.custom_minimum_size = Vector2(560, 36)
	v.add_child(class_desc)
	v.add_child(_label("Background", 13, DIM))
	background_row = HBoxContainer.new()
	background_row.add_theme_constant_override("separation", 4)
	v.add_child(background_row)
	background_desc = _label("", 13, INK)
	background_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	background_desc.custom_minimum_size = Vector2(560, 36)
	v.add_child(background_desc)
	_set_background(sel_background)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 18)
	v.add_child(nrow)
	var nv := VBoxContainer.new()
	nrow.add_child(nv)
	nv.add_child(_label("Name", 13, DIM))
	name_edit = LineEdit.new()
	name_edit.text = str(game.get("default_name", "Aldric"))
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(200, 40)
	nv.add_child(name_edit)
	var sv := VBoxContainer.new()
	nrow.add_child(sv)
	sv.add_child(_label("Skin", 13, DIM))
	skin_row = GridContainer.new()
	skin_row.columns = 5
	sv.add_child(skin_row)
	var hv := VBoxContainer.new()
	nrow.add_child(hv)
	hv.add_child(_label("Hair", 13, DIM))
	hair_row = GridContainer.new()
	hair_row.columns = 5
	hv.add_child(hair_row)
	var skins: Array = game.get("skins", ["#d5a074"])
	var hairs: Array = game.get("hairs", ["#6b3e1e"])
	sel_skin = str(skins[min(1, skins.size() - 1)])
	sel_hair = str(hairs[min(1, hairs.size() - 1)])
	_render_swatches()
	var small_row := HBoxContainer.new()
	small_row.add_theme_constant_override("separation", 18)
	v.add_child(small_row)
	var eyes_box := VBoxContainer.new()
	small_row.add_child(eyes_box)
	eyes_box.add_child(_label("Eyes", 13, DIM))
	eye_row = HBoxContainer.new()
	eyes_box.add_child(eye_row)
	var eyes: Array = game.get("eye_colors", ["#526f9d"])
	sel_eyes = str(eyes[0])
	_render_eye_swatches()
	var ink_box := VBoxContainer.new()
	small_row.add_child(ink_box)
	ink_box.add_child(_label("Tattoo ink", 13, DIM))
	ink_row = HBoxContainer.new()
	ink_box.add_child(ink_row)
	sel_marks["ink"] = str(game.get("inks", ["#1d2a33"])[0])
	_render_ink_swatches()
	var looks := GridContainer.new()
	looks.columns = 2
	looks.add_theme_constant_override("h_separation", 18)
	v.add_child(looks)
	gender_btn = _chooser(looks, _cycle_gender)
	face_btn = _chooser(looks, _cycle_face)
	hair_style_btn = _chooser(looks, _cycle_hair_style)
	beard_btn = _chooser(looks, _cycle_beard)
	for k in ["tattoo", "body_tattoo", "scar"]:
		mark_btns[k] = _chooser(looks, _cycle_mark.bind(k))
	var views := HBoxContainer.new()
	looks.add_child(views)
	gear_btn = _button("", _toggle_gear)
	face_view_btn = _button("", _toggle_face_view)
	for b in [gear_btn, face_view_btn]:
		b.custom_minimum_size = Vector2(100, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		views.add_child(b)
	_refresh_appearance()
	# Test characters: for trying things out without playing up to them (see main._test_key).
	test_btn = _button("", _toggle_test)
	test_btn.tooltip_text = "A test character can press F1 for a level, F2 for 100 gold, F3 to travel anywhere\nand F4 to take no damage. It shows as TEST on the character list."
	v.add_child(test_btn)
	_refresh_test_btn()
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 10)
	v.add_child(go)
	var start := _button("Enter Thornwatch Woods", _on_start)
	start.add_theme_font_override("font", serif)
	start.add_theme_font_size_override("font_size", 18)
	mark(start)
	go.add_child(start)
	cont_btn = _button("Back to Characters", _leave_create)
	cont_btn.add_theme_font_override("font", serif)
	cont_btn.add_theme_font_size_override("font_size", 18)
	go.add_child(cont_btn)
	create_exit_btn = _exit_button()
	go.add_child(create_exit_btn)
	go.add_child(_label("Drag to turn the character, scroll to zoom.\nF11 toggles fullscreen.", 12, DIM))


func _toggle_test() -> void:
	sel_test = not sel_test
	_refresh_test_btn()


func _refresh_test_btn() -> void:
	test_btn.text = "Test character: " + ("On  (F1 level, F2 gold, F3 travel, F4 no damage)" if sel_test else "Off")
	test_btn.add_theme_color_override("font_color", Color("#ffb347") if sel_test else INK)
	if sel_test:
		mark(test_btn)
	else:
		test_btn.remove_theme_stylebox_override("normal")


# ---------------- character select ----------------
func _build_select() -> void:
	select_box = PanelContainer.new()
	select_box.add_theme_stylebox_override("panel", UiSkin.new("window"))
	_place(select_box, 0, 0.5, 0, 0.5, 24, -400, 564, 400)
	select_box.visible = false
	ui_root.add_child(select_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	select_box.add_child(v)
	v.add_child(_label(str(game.get("title", "Chained Embers")), 52, GOLD, true))
	v.add_child(_label("Choose a character", 19, DIM, true))
	slot_box = VBoxContainer.new()
	slot_box.add_theme_constant_override("separation", 5)
	slot_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(slot_box)
	slot_note = _label("", 13, Color("#ffb347"))
	slot_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot_note.custom_minimum_size = Vector2(480, 0)
	v.add_child(slot_note)
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 10)
	v.add_child(go)
	play_btn = _button("Enter World", func(): main.continue_game())
	play_btn.add_theme_font_override("font", serif)
	play_btn.add_theme_font_size_override("font_size", 18)
	mark(play_btn)
	go.add_child(play_btn)
	new_btn = _button("New Character", func(): _new_character(main.free_slot()))
	new_btn.add_theme_font_size_override("font_size", 17)
	go.add_child(new_btn)
	del_slot_btn = _button("Delete", _on_delete_slot)
	del_slot_btn.add_theme_font_size_override("font_size", 17)
	go.add_child(del_slot_btn)
	var foot := HBoxContainer.new()
	v.add_child(foot)
	var f11 := _label("F11 toggles fullscreen.", 13, DIM)
	f11.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(f11)
	var back := _button("Title Screen", show_front)
	back.add_theme_font_size_override("font_size", 17)
	foot.add_child(back)
	foot.add_child(_exit_button())


## Closes the game from the title screens. Nothing is being played there, so nothing is saved.
func _exit_button() -> Button:
	var b := _button("Exit Game", func(): main.quit_game())
	b.add_theme_font_size_override("font_size", 17)
	return b


## Covers the screen while main.gd goes back to the title screen, which takes a second or two.
func show_leaving() -> Control:
	var cover := ColorRect.new()
	cover.color = Color("#0d0b0a")
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(cover)
	var l := _label("Returning to the title screen...", 24, GOLD, true)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(l)
	return cover


## The first screen of the game (title_screen.gd).
func show_front() -> void:
	title_box.visible = false
	select_box.visible = false
	game_box.visible = false
	title_screen.open()


## The character list: one row for each slot, the picked one lit, test characters marked TEST.
func show_select() -> void:
	main.hide_gear = false
	main.face_view = false
	var list: Array = main.slot_list()
	if list.all(func(c): return c.is_empty()):
		show_create(false)
		return
	if list[main.slot - 1].is_empty():
		for i in list.size():
			if not list[i].is_empty():
				main.select_slot(i + 1)
				break
	title_screen.visible = false
	title_box.visible = false
	game_box.visible = false
	select_box.visible = true
	_disarm_delete_slot()
	_clear(slot_box)
	for i in list.size():
		var c: Dictionary = list[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(480, 64)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if c.is_empty():
			b.text = "   Empty slot\n   Click to make a new character"
			b.add_theme_color_override("font_color", DIM)
			b.pressed.connect(_new_character.bind(i + 1))
		else:
			b.text = "   " + str(c["name"]) + ("     TEST" if c["test"] else "") + "\n   Level " + str(c["lv"]) + " " + str(c["class"]) + ("" if str(c.get("background", "")) == "" else " · " + str(c["background"]))
			b.add_theme_font_size_override("font_size", 18)
			if c["test"]:
				b.add_theme_color_override("font_color", Color("#ffb347"))
			b.pressed.connect(_pick_slot.bind(i + 1))
		if i + 1 == main.slot:
			mark(b)
		slot_box.add_child(b)
	var cur: Dictionary = list[main.slot - 1]
	play_btn.text = "Enter World as " + str(cur["name"])
	slot_note.text = "Test character: F1 gains a level, F2 gives 100 gold, F3 travels anywhere, F4 turns off damage." if cur["test"] else ""
	new_btn.disabled = main.free_slot() == 0
	new_btn.tooltip_text = "Every slot is taken. Delete a character to make room." if new_btn.disabled else ""


func _pick_slot(n: int) -> void:
	main.select_slot(n)
	show_select()


func _new_character(n: int) -> void:
	if n < 1:
		return
	main.use_slot(n)
	sel_test = false
	_refresh_test_btn()
	_set_background("soldier")
	name_edit.text = str(game.get("default_name", "Aldric"))
	main._title_look({})
	show_create(true)


func _on_delete_slot() -> void:
	var list: Array = main.slot_list()
	var cur: Dictionary = list[main.slot - 1]
	if cur.is_empty():
		return
	if not del_slot_armed:
		del_slot_armed = true
		del_slot_btn.text = "Click again to delete " + str(cur["name"])
		mark(del_slot_btn)
		get_tree().create_timer(4.0).timeout.connect(_disarm_delete_slot)
		return
	main.delete_slot(main.slot)
	show_select()


func _disarm_delete_slot() -> void:
	del_slot_armed = false
	if del_slot_btn != null:
		del_slot_btn.text = "Delete"
		del_slot_btn.remove_theme_stylebox_override("normal")


func _set_background(id: String) -> void:
	sel_background = id
	_clear(background_row)
	for bg in main.backgrounds.list():
		var b := Button.new()
		b.text = str(bg["name"])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(108, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if str(bg["id"]) == id:
			mark(b)
			background_desc.text = str(bg["desc"]) + "  " + str(bg["gain"])
		b.pressed.connect(_set_background.bind(str(bg["id"])))
		background_row.add_child(b)


## Highlights the chosen class on the title screen.
func set_title_class(id: String) -> void:
	# a saved character of a retired class (the Ranger) must not offer that class for a new one
	sel_class = id if id in main.combat.class_ids() else str(main.combat.cd.get("default_class", "warrior"))
	_clear(class_row)
	var cb = main.combat
	for cid in cb.class_ids():
		var cdat: Dictionary = cb.class_data(str(cid))
		var b := Button.new()
		b.text = str(cdat.get("name", cid))
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(108, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if str(cid) == sel_class:
			mark(b)
		b.pressed.connect(_pick_class.bind(str(cid)))
		class_row.add_child(b)
	var cur: Dictionary = cb.class_data(sel_class)
	class_desc.text = str(cur.get("desc", "")) + "  Uses " + str(cur.get("resource", "rage")).capitalize() + "."


func _pick_class(id: String) -> void:
	set_title_class(id)
	main.p_class = id
	_preview_character()


func _render_swatches() -> void:
	for c in skin_row.get_children():
		c.queue_free()
	for c in hair_row.get_children():
		c.queue_free()
	for s in game.get("skins", []):
		skin_row.add_child(_swatch(str(s), str(s) == sel_skin, "skin"))
	for h in game.get("hairs", []):
		hair_row.add_child(_swatch(str(h), str(h) == sel_hair, "hair"))


func _render_eye_swatches() -> void:
	for c in eye_row.get_children():
		c.queue_free()
	for eye in game.get("eye_colors", []):
		eye_row.add_child(_swatch(str(eye), str(eye) == sel_eyes, "eyes"))


func _render_ink_swatches() -> void:
	for c in ink_row.get_children():
		c.queue_free()
	for tint in game.get("inks", []):
		ink_row.add_child(_swatch(str(tint), str(tint) == str(sel_marks["ink"]), "ink"))


func _swatch(col: String, on: bool, category: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(34, 34)
	b.focus_mode = Control.FOCUS_NONE
	var sb := _sb(Color(col), GOLD if on else Color.BLACK, 17, 3 if on else 2, 0.0)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(func(): _pick_swatch(col, category))
	return b


func _pick_swatch(col: String, category: String) -> void:
	if category == "skin":
		sel_skin = col
	elif category == "hair":
		sel_hair = col
	elif category == "ink":
		sel_marks["ink"] = col
		_render_ink_swatches()
	else:
		sel_eyes = col
	_render_swatches()
	_render_eye_swatches()
	_preview_character()


func set_title_appearance(skin: String, hair: String, eyes: String, female: bool, face: int, hair_style: int, beard: int, marks: Dictionary = {}) -> void:
	sel_skin = skin
	sel_hair = hair
	sel_eyes = eyes
	sel_female = female
	sel_face = clampi(face, 0, FACE_STYLE_NAMES.size() - 1)
	sel_hair_style = clampi(hair_style, 0, HAIR_STYLE_NAMES.size() - 1)
	sel_beard = clampi(beard, 0, BEARD_NAMES.size() - 1)
	sel_marks.merge(marks, true)
	_render_ink_swatches()
	_render_swatches()
	_render_eye_swatches()
	_refresh_appearance()


func _refresh_appearance() -> void:
	gender_btn.text = "Model: " + ("Female" if sel_female else "Male")
	face_btn.text = "Face: " + FACE_STYLE_NAMES[sel_face]
	hair_style_btn.text = "Hair: " + (HAIR_STYLE_NAMES_F.get(sel_hair_style, HAIR_STYLE_NAMES[sel_hair_style]) if sel_female else HAIR_STYLE_NAMES[sel_hair_style])
	beard_btn.text = "Beard: " + ("N/A" if sel_female else BEARD_NAMES[sel_beard])
	beard_btn.disabled = sel_female
	mark_btns["tattoo"].text = "Face tattoo: " + TATTOO_NAMES[sel_marks["tattoo"]]
	mark_btns["body_tattoo"].text = "Body tattoo: " + BODY_TATTOO_NAMES[sel_marks["body_tattoo"]]
	mark_btns["scar"].text = "Scar: " + SCAR_NAMES[sel_marks["scar"]]
	gear_btn.text = "Gear: " + ("Off" if main.hide_gear else "On")
	face_view_btn.text = "View: " + ("Face" if main.face_view else "Body")


func _preview_character() -> void:
	main.preview_look(sel_skin, sel_hair, sel_female, sel_face, sel_hair_style, sel_beard, sel_eyes, sel_marks, sel_background)


func _cycle_gender(_by: int) -> void:
	sel_female = not sel_female
	_refresh_appearance()
	_preview_character()


func _cycle_face(by: int) -> void:
	sel_face = posmod(sel_face + by, FACE_STYLE_NAMES.size())
	_refresh_appearance()
	_preview_character()


func _cycle_hair_style(by: int) -> void:
	sel_hair_style = posmod(sel_hair_style + by, HAIR_STYLE_NAMES.size())
	_refresh_appearance()
	_preview_character()


func _cycle_beard(by: int) -> void:
	if sel_female:
		return
	sel_beard = posmod(sel_beard + by, BEARD_NAMES.size())
	_refresh_appearance()
	_preview_character()


func _cycle_mark(by: int, k: String) -> void:
	var n: int = {"tattoo": TATTOO_NAMES, "body_tattoo": BODY_TATTOO_NAMES, "scar": SCAR_NAMES}[k].size()
	sel_marks[k] = posmod(int(sel_marks[k]) + by, n)
	# Show what was just picked: bare skin for a body tattoo, the face for the others.
	main.hide_gear = k == "body_tattoo" and sel_marks[k] > 0
	main.face_view = k != "body_tattoo"
	_refresh_appearance()
	_preview_character()


func _toggle_gear() -> void:
	main.hide_gear = not main.hide_gear
	_refresh_appearance()
	_preview_character()


func _toggle_face_view() -> void:
	main.face_view = not main.face_view
	main.look_zoom = 1.0
	_refresh_appearance()


func _on_start() -> void:
	var nm := name_edit.text.strip_edges()
	var clean := ""
	for ch in nm:
		if ch == " " or ch == "'" or ch == "-" or ch.to_upper() != ch.to_lower() or ch.is_valid_int():
			clean += ch
	if clean.strip_edges() == "":
		clean = str(game.get("default_name", "Aldric"))
	main.hide_gear = false
	main.face_view = false
	main.start_new(clean.substr(0, 14), sel_skin, sel_hair, sel_female, sel_face, sel_hair_style, sel_beard, sel_eyes, sel_marks, sel_background)
	Opening.play(main)


## Back from character creation: to the character list, or to the title screen if there is none.
func _leave_create() -> void:
	if main.slot_list().all(func(c): return c.is_empty()):
		show_front()
	else:
		show_select()


## Character creation. "back": there is a character list to go back to.
func show_create(back: bool) -> void:
	main.look_turn = 0.0
	main.look_zoom = 1.0
	title_screen.visible = false
	select_box.visible = false
	title_box.visible = true
	game_box.visible = false
	cont_btn.text = "Back to Characters" if back else "Back to Title Screen"
	create_exit_btn.visible = not back


func hide_title() -> void:
	title_screen.visible = false
	title_box.visible = false
	select_box.visible = false
	get_viewport().gui_release_focus()


# ---------------- in-game HUD ----------------
func _build_game() -> void:
	game_box = Control.new()
	game_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(game_box)

	pf_box = UnitFrame.new(self)
	_place(pf_box, 0, 0, 0, 0, 62, 20, 304, 100)
	pf_box.tooltip_text = "Click to target yourself"
	pf_box.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			main.P.target = main.P)
	game_box.add_child(pf_box)
	fps_label = _label("", 12, Color("#cfe8c8"))
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(fps_label, 1, 0, 1, 0, -296, 12, -216, 32)
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_box.add_child(fps_label)

	var mm := PanelContainer.new()
	_place(mm, 1, 0, 1, 0, -206, 10, -10, 250)
	game_box.add_child(mm)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 4)
	mm.add_child(mv)
	zone_label = _label("", 15, GOLD, true)
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.clip_text = true
	mv.add_child(zone_label)
	mini = Control.new()
	mini.custom_minimum_size = Vector2(176, 176)
	mini.clip_contents = true
	mini.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini.draw.connect(_draw_minimap)
	mv.add_child(mini)
	var mi := HBoxContainer.new()
	mv.add_child(mi)
	clock_label = _label("", 13, DIM)
	clock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mi.add_child(clock_label)
	found_label = _label("", 13, DIM)
	mi.add_child(found_label)
	map_foot = mi
	floor_status = FloorStatus.new(self)
	mv.add_child(floor_status)
	mm.resized.connect(func():
		if tracker != null:   # the crypt's lines are taller than the clock
			_under_map(mm))

	var cp := PanelContainer.new()
	cp.add_theme_stylebox_override("panel", UiSkin.new("tip", Color(1, 1, 1, 0.8)))   # the world shows through a little
	_place(cp, 0, 1, 0, 1, 10, -160, 410, -10)
	game_box.add_child(cp)
	chat_log = RichTextLabel.new()
	chat_log.scroll_following = true
	chat_log.mouse_filter = Control.MOUSE_FILTER_PASS
	chat_log.add_theme_constant_override("outline_size", 4)
	chat_log.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	cp.add_child(chat_log)

	var menu := GridContainer.new()
	menu.columns = 3
	menu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place(menu, 1, 1, 1, 1, -10, -10, -10, -10)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_box.add_child(menu)
	menu_grid = menu
	menu.add_child(_button("Map", func(): toggle_panel("map")))
	menu.add_child(_button("Bags", func(): main.inv_ui.toggle_bags()))
	menu.add_child(_button("Character", func(): main.inv_ui.toggle_character()))
	menu.add_child(_button("Journal", func(): toggle_panel("quests")))
	menu.add_child(_button("Group", func(): main.party.toggle()))
	menu.add_child(_button("Help", func(): toggle_panel("help")))
	walk_btn = _button("Running", func(): main.toggle_walk())
	menu.add_child(walk_btn)
	gfx_btn = _button("Graphics", func(): main.cycle_gfx())
	menu.add_child(gfx_btn)
	ui_btn = _button("UI 100%", func(): main.cycle_ui_scale())
	ui_btn.tooltip_text = "Interface size"
	if main != null:
		ui_btn.text = "UI %d%%" % roundi(float(main.ui_scale) * 100.0)
	menu.add_child(ui_btn)
	var mbtn := _button("Menu", func(): toggle_panel("menu"))
	menu.add_child(mbtn)
	for mb in menu.get_children():
		keyed(mb, "tooltip_text", {"Map": "Map ({map})", "Bags": "Bags ({bags})", "Character": "Character ({character})", "Journal": "Journal: quests, lore and armor sets ({journal})", "Group": "Group Finder ({group})", "Help": "Help ({help})", "Menu": "Game menu (Esc)"}.get((mb as Button).text, (mb as Button).tooltip_text))

	banner_label = VBoxContainer.new()
	banner_label.add_theme_constant_override("separation", 0)
	banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for size in [44, 26]:
		var bl := _label("", size, GOLD, size == 44)
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.add_theme_constant_override("outline_size", 8)
		bl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a boss can have a lot to say
		banner_label.add_child(bl)
	_place(banner_label, 0.12, 0.17, 0.88, 0.17, 0, 0, 0, 120)
	banner_label.modulate.a = 0.0
	game_box.add_child(banner_label)

	# story and danger lines, under the banner and clear of the attack warning
	notices = Notice.new()
	notices.add_theme_font_size_override("font_size", 24)
	notices.add_theme_color_override("font_color", Color("#fff0cc"))
	_place(notices, 0.24, 0.17, 0.76, 0.17, 0, 135, 0, 205)
	notices.home = Vector2(135, 205)
	notices.banner = banner_label
	game_box.add_child(notices)

	# target frame
	tf_box = UnitFrame.new(self, true)
	_place(tf_box, 0, 0, 0, 0, 318, 20, 548, 100)
	tf_box.visible = false
	game_box.add_child(tf_box)
	tf_portrait = tf_box.portrait
	pf_status = StatusRow.new(main)
	game_box.add_child(pf_status)
	tf_status = StatusRow.new(main)
	game_box.add_child(tf_status)

	# experience bar and action bar
	xp_bar = _bar(Color("#7b4fc9"), Vector2(330, 12))
	_place(xp_bar, 0.5, 1, 0.5, 1, -165, -162, 165, -150)
	game_box.add_child(xp_bar)
	bar_row = VBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 6)
	_place(bar_row, 0.5, 1, 0.5, 1, -170, -142, 170, -20)
	bar_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	game_box.add_child(bar_row)
	_build_bar()

	speech = SpeechBox.new(self)
	game_box.add_child(speech)

	err_label = _label("", 20, Color("#ff5040"))
	err_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	err_label.add_theme_constant_override("outline_size", 6)
	err_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	err_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(err_label, 0, 0.24, 1, 0.24, 0, 0, 0, 40)
	err_label.modulate.a = 0.0
	game_box.add_child(err_label)

	# While dead the world turns grey, as in the classic online games.
	death_tint = ColorRect.new()
	death_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dsh := Shader.new()
	dsh.code = "shader_type canvas_item;\nuniform sampler2D screen_tex : hint_screen_texture, filter_linear;\nvoid fragment() {\n\tvec3 c = texture(screen_tex, SCREEN_UV).rgb;\n\tfloat g = dot(c, vec3(0.299, 0.587, 0.114));\n\tCOLOR = vec4(mix(c, vec3(g), 0.85) * 0.8, 1.0);\n}\n"
	var dmat := ShaderMaterial.new()
	dmat.shader = dsh
	death_tint.material = dmat
	death_tint.visible = false
	game_box.add_child(death_tint)
	death_box = PanelContainer.new()
	death_box.add_theme_stylebox_override("panel", UiSkin.new("window"))
	_place(death_box, 0.5, 0.42, 0.5, 0.42, -170, -70, 170, 70)
	death_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	death_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	death_box.visible = false
	game_box.add_child(death_box)
	var dv := VBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	death_box.add_child(dv)
	var dl := _label("You have died", 26, GOLD, true)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(dl)
	dv.add_theme_constant_override("separation", 10)
	death_recap = DeathRecap.new(self)
	dv.add_child(death_recap)
	var dl2 := _label("Your spirit can return to the chapel at Fort Aldmere.", 14, DIM)
	dl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dl2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(dl2)
	death_text = dl2
	dv.add_child(_button("Release Spirit", func(): main.release_spirit()))

	_build_help()
	_build_map()
	_build_game_menu()


# ---------------- combat widgets ----------------
func _bar(col: Color, sz: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = sz
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("col", col)
	c.set_meta("v", 0.0)
	c.set_meta("txt", "")
	c.draw.connect(_draw_bar.bind(c))
	return c


func _draw_bar(c: Control) -> void:
	var sz := c.size
	UnitFrame.paint_bar(c, Rect2(Vector2.ZERO, sz), c.get_meta("v"), c.get_meta("col"))
	var txt: String = c.get_meta("txt")
	if txt != "":
		var fs := int(sz.y) - 3
		var f := ThemeDB.fallback_font
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2((sz.x - w) / 2.0, sz.y / 2.0 + fs * 0.36)
		c.draw_string_outline(f, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.9))
		c.draw_string(f, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _set_bar(c: Control, v: float, mx: float, txt: String) -> void:
	var nv := v / mx if mx > 0.0 else 0.0
	if absf(nv - float(c.get_meta("v"))) > 0.0005 or txt != str(c.get_meta("txt")):
		c.set_meta("v", nv)
		c.set_meta("txt", txt)
		c.queue_redraw()


func setup_combat(cb) -> void:
	combat_ref = cb
	main.bar.sync()
	refresh_bar()


## The slots stay for the whole game; refresh_bar() fills them.
func _build_bar() -> void:
	var rows: Array = []
	for n in main.bar.SIZE / main.bar.ROW:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		bar_row.add_child(row)
		bar_row.move_child(row, 0)
		rows.append(row)
	for i in main.bar.SIZE:
		var b := Button.new()
		b.custom_minimum_size = Vector2(56, 56)
		b.focus_mode = Control.FOCUS_NONE
		for st in [["normal", Color.WHITE], ["hover", Color(1.5, 1.4, 1.2)], ["pressed", Color(0.7, 0.7, 0.7)]]:
			b.add_theme_stylebox_override(st[0], UiSkin.new("slot", st[1]))
		b.set_meta("k", main.bar.key_name(i))
		b.pressed.connect(main.bar.use.bind(i))
		b.draw.connect(_draw_slot.bind(b))
		b.set_drag_forwarding(
			func(_at): return start_bar_drag(b, main.bar.at(i), i),
			func(_at, d): return d is Dictionary and d.has("bar_id"),
			func(_at, d): main.bar.put(str(d["bar_id"]), i))
		rows[i / main.bar.ROW].add_child(b)
		bar_btns.append(b)


## Shows what the action bar holds now.
func refresh_bar() -> void:
	slots = {}
	for i in bar_btns.size():
		var b: Button = bar_btns[i]
		var id: String = main.bar.at(i)
		b.set_meta("id", id)
		b.set_meta("locked", false)
		b.set_meta("cd", 0.0)
		b.set_meta("cdt", "")
		b.set_meta("state", 0)
		b.set_meta("far", false)
		b.set_meta("waits", false)
		b.self_modulate = Color.WHITE
		b.tooltip_text = ""
		if main.bar.is_item(id):
			pass   # refresh_items(), below
		elif id != "":
			slots[id] = b
			_set_slot_lock(b, combat_ref.abil[id], main.P != null and int(main.P.lv) < int(combat_ref.abil[id].get("level", 1)))
		b.queue_redraw()
	refresh_items()
	if main.spellbook_ui != null:
		main.spellbook_ui.refresh()


## The slots that hold items: how many are left, the cooldown and the tooltip.
func refresh_items() -> void:
	if main.inv_ui == null:
		return
	for i in bar_btns.size():
		var id: String = main.bar.at(i)
		if main.bar.is_item(id):
			bar_btns[i].tooltip_text = main.inv_ui.tip(main.bar.item_of(id), false)
			bar_btns[i].queue_redraw()


func _set_slot_lock(b: Button, a: Dictionary, locked: bool) -> void:
	b.set_meta("locked", locked)
	b.tooltip_text = str(a["name"]) + "\n" + _ability_text(a) + ("\nLearned at level " + str(int(a["level"])) if locked else "")


## The picture of an ability or item on its own, for the spellbook and under the cursor while dragging.
func bar_icon(id: String, px: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	c.size = c.custom_minimum_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # a dragged icon is outside game_box
	# looked up now: the picture may still be drawn after the ability itself is gone
	var ic: Array = [] if main.bar.is_item(id) else combat_ref.abil[id].get("icon", ["sword", 15])
	c.draw.connect(func():
		if main.bar.is_item(id):
			main.inv_ui.draw_item_icon(c, main.bar.item_of(id))
		else:
			draw_glyph(c, ic))
	return c


## Starts dragging an ability or item, from bar slot "from" or from the spellbook (-1).
## In a fight the bar only moves while the spellbook is open, so a hasty click can't pull it apart.
func start_bar_drag(src: Control, id: String, from: int):
	if id == "" or (from >= 0 and combat_ref.in_combat() and not panels["spellbook"].visible):
		return null
	var holder := Control.new()
	var icon := bar_icon(id, 50.0)
	icon.position = Vector2(-25, -25)
	holder.add_child(icon)
	src.set_drag_preview(holder)
	bar_drag = from
	return {"bar_id": id}


func _notification(what: int) -> void:
	if what != NOTIFICATION_DRAG_END:
		return
	if main != null and main.inv_ui != null:
		main.inv_ui.end_bag_drag(get_viewport().gui_is_drag_successful())
	if bar_drag < 0:
		return
	var from := bar_drag
	bar_drag = -1
	# Let go away from the bar: taken off it. A drag called off with Esc still has the button down.
	if get_viewport().gui_is_drag_successful() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
		or bar_row.get_global_rect().grow(14.0).has_point(bar_row.get_global_mouse_position()):
		return
	main.bar.remove(from)


## Whether a spot on the screen is on an open window or the action bar.
func over_window(at: Vector2) -> bool:
	var on := func(c: Control, more: float) -> bool:
		return Rect2(Vector2.ZERO, c.size).grow(more).has_point(c.get_global_transform_with_canvas().affine_inverse() * at)
	return panels.values().any(func(p): return p.is_visible_in_tree() and on.call(p, 0.0)) or on.call(bar_row, 14.0)


func _ability_text(a: Dictionary) -> String:
	var parts: Array = []
	if float(a.get("cost", 0)) > 0.0:
		parts.append(str(int(a["cost"])) + " " + combat_ref.res_name())
	parts.append((str(a["cast"]) + " sec cast") if float(a.get("cast", 0)) > 0.0 else "Instant")
	var r = a.get("range", "melee")
	if str(r) == "melee":
		parts.append("Melee")
	elif str(r) != "self":
		parts.append(str(int(a.get("min_range", 0))) + " to " + str(int(float(r))) + " yd")
	if a.has("cooldown"):
		parts.append(str(int(a["cooldown"])) + " sec cooldown")
	return " · ".join(parts) + "\n" + str(a.get("desc", ""))


var _paintings: Dictionary = {}   # path -> Texture2D, or null when there is no such file


## The painted icon of that name, or null. The folders in assets/icons: abilities, gear and menu.
func painting(nm: String, folder: String = "abilities") -> Texture2D:
	var path := "res://assets/icons/%s/%s.png" % [folder, nm]
	if not _paintings.has(path):
		_paintings[path] = load(path) if ResourceLoader.exists(path) else null
	return _paintings[path]


const MENU_PICS := {"Group": "banner", "Help": "tome", "Menu": "shackle"}   # borrowed from the abilities


## Puts the painted icons on the bottom-right buttons, once they are all there.
func dress_menu() -> void:
	var pics := {"Map": "map", "Bags": "bags", "Character": "character", "Quests": "journal", "Journal": "journal", "Talents": "talents", "Spellbook": "spellbook"}
	for b in menu_grid.get_children():
		if b is Button and pics.has(b.text):
			b.icon = painting(pics[b.text], "menu")
		elif b is Button and MENU_PICS.has(b.text):
			b.icon = painting(MENU_PICS[b.text])
	# these three change their words
	walk_btn.icon = painting("swift_step")
	gfx_btn.icon = painting("insight")
	ui_btn.icon = UiSkin.picture("slot")
	for b in menu_grid.get_children():
		b.add_theme_constant_override("icon_max_width", 24)


## Draws an ability or talent picture over a button or other control: [shape, hue in degrees, painting].
## The painting is a file in assets/icons/abilities; without one the shape is drawn.
func draw_glyph(b: Control, ic: Array) -> void:
	var sz := b.size
	var art: Texture2D = painting(str(ic[2])) if ic.size() > 2 else null
	if art != null:
		b.draw_texture_rect(art, Rect2(3, 3, sz.x - 6, sz.y - 6), false)
		return
	var hue := float(ic[1]) / 360.0
	var top := Color.from_hsv(hue, 0.6, 0.62)
	var bot := Color.from_hsv(hue, 0.7, 0.18)
	var steps := 8
	for i in steps:
		var y0 := 3.0 + (sz.y - 6.0) * i / steps
		b.draw_rect(Rect2(3, y0, sz.x - 6, (sz.y - 6.0) / steps + 1), top.lerp(bot, float(i) / steps))
	var ink := Color(1, 0.96, 0.88, 0.95)
	var s := sz.x / 64.0
	var L := func(pts: Array) -> void:
		var pv := PackedVector2Array()
		for i in range(0, pts.size(), 2):
			pv.append(Vector2(pts[i], pts[i + 1]) * s)
		b.draw_polyline(pv, ink, 4.0 * s, true)
	match str(ic[0]):
		"sword":
			L.call([14, 50, 48, 16])
			L.call([22, 36, 30, 44])
			L.call([44, 14, 50, 14, 50, 20])
		"shield":
			L.call([32, 10, 50, 16, 48, 36, 40, 48, 32, 54, 24, 48, 16, 36, 14, 16, 32, 10])
			L.call([32, 18, 32, 46])
		"dash":
			L.call([10, 24, 30, 24])
			L.call([14, 34, 34, 34])
			L.call([10, 44, 30, 44])
			L.call([36, 20, 52, 34, 36, 48])
		"whirl":
			b.draw_arc(Vector2(32, 32) * s, 18 * s, 0.0, 4.6, 24, ink, 4.0 * s, true)
			b.draw_arc(Vector2(32, 32) * s, 9 * s, 2.0, 6.5, 16, ink, 4.0 * s, true)
			L.call([50, 32, 44, 24])
		"heart", "plus":
			L.call([32, 14, 32, 50])
			L.call([14, 32, 50, 32])
		"bolt":
			L.call([36, 10, 22, 34, 34, 34, 26, 54, 44, 26, 32, 26, 36, 10])
		"frost":
			L.call([32, 10, 32, 54])
			L.call([13, 21, 51, 43])
			L.call([13, 43, 51, 21])
		"nova":
			b.draw_arc(Vector2(32, 32) * s, 8 * s, 0.0, TAU, 16, ink, 4.0 * s, true)
			b.draw_arc(Vector2(32, 32) * s, 20 * s, 0.0, TAU, 24, ink, 3.0 * s, true)
		"blink":
			L.call([12, 32, 48, 32])
			L.call([36, 20, 48, 32, 36, 44])
			L.call([14, 22, 14, 42])
		"ward":
			b.draw_arc(Vector2(32, 32) * s, 19 * s, 0.0, TAU, 28, ink, 4.0 * s, true)
			L.call([32, 20, 32, 44])
			L.call([20, 32, 44, 32])
		"arrow":
			L.call([12, 52, 50, 14])
			L.call([38, 14, 50, 14, 50, 26])
			L.call([12, 44, 20, 52])
		"drops":
			L.call([24, 14, 16, 30, 24, 38, 32, 30, 24, 14])
			L.call([42, 26, 34, 42, 42, 50, 50, 42, 42, 26])
		"fan":
			L.call([32, 52, 14, 18])
			L.call([32, 52, 32, 12])
			L.call([32, 52, 50, 18])
		"dagger":
			L.call([18, 46, 44, 20])
			L.call([22, 36, 28, 42])
			L.call([44, 20, 48, 16])
		"fist":
			L.call([18, 24, 46, 24, 46, 44, 18, 44, 18, 24])
			L.call([28, 24, 28, 34])
			L.call([37, 24, 37, 34])
		"eye":
			L.call([10, 32, 32, 18, 54, 32, 32, 46, 10, 32])
			b.draw_circle(Vector2(32, 32) * s, 5 * s, ink)
		"sun":
			b.draw_arc(Vector2(32, 32) * s, 9 * s, 0.0, TAU, 16, ink, 4.0 * s, true)
			for k in 8:
				var an := TAU * k / 8.0
				L.call([32 + cos(an) * 15, 32 + sin(an) * 15, 32 + cos(an) * 22, 32 + sin(an) * 22])
		"leaf":
			L.call([16, 48, 26, 24, 48, 14, 44, 38, 16, 48])
			L.call([16, 48, 38, 26])


func _draw_slot(b: Button) -> void:
	var sz := b.size
	var id := str(b.get_meta("id", ""))
	if id == "" or main.bar.is_item(id):
		if id != "":
			main.inv_ui.draw_bar_item(b, main.bar.item_of(id))
		_draw_ready(b)
		_draw_slot_key(b, DIM if id == "" else GOLD)
		return
	var a: Dictionary = combat_ref.abil[id]
	draw_glyph(b, a.get("icon", ["sword", 15]))
	if bool(b.get_meta("locked", false)):
		b.draw_rect(Rect2(3, 3, sz.x - 6, sz.y - 6), Color(0.05, 0.05, 0.05, 0.78))
		var lf := ThemeDB.fallback_font
		var lt := "Lv " + str(int(a.get("level", 1)))
		var lw := lf.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		b.draw_string_outline(lf, Vector2((sz.x - lw) / 2.0, sz.y / 2.0 + 10), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 3, Color.BLACK)
		b.draw_string(lf, Vector2((sz.x - lw) / 2.0, sz.y / 2.0 + 10), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.85, 0.85))
		_draw_slot_key(b, Color(0.6, 0.55, 0.4))
		return
	var state: int = b.get_meta("state")
	if state == 1:
		b.draw_rect(Rect2(3, 3, sz.x - 6, sz.y - 6), Color(0.1, 0.15, 0.6, 0.38))
	elif state == 2:
		b.draw_rect(Rect2(3, 3, sz.x - 6, sz.y - 6), Color(0.36, 0.0, 0.0, 0.66))   # dark, or it is lost on a red picture
	var cdv: float = b.get_meta("cd")
	if cdv > 0.0:
		b.draw_rect(Rect2(3, 3, sz.x - 6, (sz.y - 6) * cdv), Color(0, 0, 0, 0.65))
	var f := ThemeDB.fallback_font
	var cdt: String = b.get_meta("cdt")
	if cdt != "":
		var w := f.get_string_size(cdt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		b.draw_string_outline(f, Vector2((sz.x - w) / 2.0, sz.y / 2.0 + 8), cdt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 4, Color.BLACK)
		b.draw_string(f, Vector2((sz.x - w) / 2.0, sz.y / 2.0 + 8), cdt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	_draw_ready(b)
	_draw_slot_key(b, Color("#ff7a66") if bool(b.get_meta("far", false)) else GOLD)


func _draw_slot_key(b: Button, col: Color) -> void:
	var f := ThemeDB.fallback_font
	b.draw_string_outline(f, Vector2(6, 17), str(b.get_meta("k")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color.BLACK)
	b.draw_string(f, Vector2(6, 17), str(b.get_meta("k")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


func flash_slot(id: String) -> void:
	if slots.has(id):
		var b: Button = slots[id]
		b.modulate = Color(1.6, 1.5, 1.2)
		var tw := create_tween()
		tw.tween_property(b, "modulate", Color.WHITE, 0.2)


const READY_MIN := 4.0   # shorter cooldowns end too often to be worth a flash


## A slot lights up for a moment: what is on it can be used again.
func ready_slot(b: Button) -> void:
	var tw := create_tween()
	tw.tween_method(func(k: float):
		b.set_meta("ready", k)
		b.queue_redraw(), 1.0, 0.0, 0.55)


func _draw_ready(b: Button) -> void:
	var k: float = b.get_meta("ready", 0.0)
	if k > 0.0:
		var r := Rect2(Vector2.ZERO, b.size).grow(-3.0)
		b.draw_rect(r, Color(1.0, 0.92, 0.6, 0.55 * k * k))
		b.draw_rect(r.grow(2.0 + 5.0 * (1.0 - k)), Color(1.0, 0.86, 0.4, k), false, 3.0)


## Whether the player stands too far from the target for an ability, or too near for a charge.
func out_of_reach(a: Dictionary, p, t, cb) -> bool:
	if t == null or t == p or t.dead or str(a.get("range", "melee")) == "self":
		return false
	if str(a.get("target", "")) == "ally":   # goes to the player unless a friend is the target
		return cb.friendly(t) and cb.dist(p, t) > cb.range_of(a, t)
	var d: float = cb.dist(p, t)
	return t.kind == "mob" and (d > cb.range_of(a, t) or d < float(a.get("min_range", 0.0)))


func update_combat(p, t, cb) -> void:
	_show_target(p, t, cb)   # before the player: only one portrait can be taken a frame
	_show_player(p, cb)
	calm_tracker()
	if main.talent_ui != null:
		main.talent_ui.update_meter()
	if p.lv >= cb.max_level():
		_set_bar(xp_bar, 1.0, 1.0, "Max level")
	else:
		var need: int = cb.xp_need(p.lv)
		_set_bar(xp_bar, float(p.xp), float(need), "XP %d / %d" % [p.xp, need])
	var pcd := ceili(main.items.potion_cd)
	if pcd != potion_cd_seen:
		if pcd == 0:
			for i in bar_btns.size():
				if main.bar.is_item(main.bar.at(i)) and main.bar.item_of(main.bar.at(i)) == main.items.potion_id():
					ready_slot(bar_btns[i])
		potion_cd_seen = pcd
		refresh_items()
	for id in slots:
		var b: Button = slots[id]
		var a: Dictionary = cb.abil[id]
		var lock_now: bool = int(p.lv) < int(a.get("level", 1))
		if lock_now != bool(b.get_meta("locked", false)):
			_set_slot_lock(b, a, lock_now)
			b.queue_redraw()
		if a.has("needs") or a.get("resolve_cost", false) or a.has("execute") or a.has("detonate") or a.has("heal_pct"):
			# greyed out until it can be used: the right weapon, something stored, a weak or burning target
			var ok: bool = main.talents.has_gear(str(a.get("needs", ""))) and (not a.get("resolve_cost", false) or main.talents.resolve > 0) \
				and (not a.has("execute") or (t != null and t.kind == "mob" and not t.dead and t.hp <= t.max_hp * float(a["execute"]))) \
				and (not a.has("detonate") or main.talents.casters.count(t, "kindling") > 0) \
				and (cb.in_fight() or not cb.needs_fight(a))
			b.self_modulate = Color.WHITE if ok else Color(0.45, 0.45, 0.45)
		var cdl := float(p.cds.get(id, 0.0))
		var g: float = p.gcd if bool(a.get("gcd", true)) else 0.0
		var rem := maxf(cdl, g)
		var tot := float(a.get("cooldown", 1.0)) if cdl > 0.0 else 1.0
		var cdv := clampf(rem / tot, 0.0, 1.0) if rem > 0.0 else 0.0
		var cdt := str(int(ceil(cdl))) if cdl > 1.5 else ""
		var state := 0
		var far := out_of_reach(a, p, t, cb)
		if cb.cost_of(a) > p.rage:
			state = 1
		elif far:
			state = 2
		if cdl > 0.0 and float(a.get("cooldown", 0.0)) >= READY_MIN:
			b.set_meta("waits", true)
		elif cdl <= 0.0 and bool(b.get_meta("waits", false)):
			b.set_meta("waits", false)
			if not lock_now and not p.dead:
				ready_slot(b)
		if far != bool(b.get_meta("far", false)):   # the key turns red as well, also under the blue of an ability you can't pay for
			b.set_meta("far", far)
			b.queue_redraw()
		if absf(cdv - float(b.get_meta("cd"))) > 0.01 or cdt != str(b.get_meta("cdt")) or state != int(b.get_meta("state")):
			b.set_meta("cd", cdv)
			b.set_meta("cdt", cdt)
			b.set_meta("state", state)
			b.queue_redraw()


func _show_player(p, cb) -> void:
	var words: String = "%s %d" % [cb.res_name(), int(p.rage)]
	if cb.res_kind() == "mana":
		words = "Mana %d / %d" % [int(p.rage), int(cb.rage_max())]
	pf_box.show_for(p, {"beside": cb.class_name_text(), "fight": cb.in_combat() and not p.dead,
		"res": [p.rage / maxf(cb.rage_max(), 1.0), cb.res_color(), words]})
	pf_status.show_for(p, pf_box.position + Vector2(16, pf_box.size.y + 4))


func _show_target(p, t, cb) -> void:
	var look := {}
	if t != null and cb.friendly(t):
		look = {"name_col": Color("#7fff7f"), "sub": "Dead" if t.dead else (cb.class_name_text() if t == p else t.title)}
	elif t != null and t.kind == "mob":
		main.items.set_log.meet(str(t.mob_type))
		var rank: String = main.elites.rank_text(t)
		look = {"name_col": main.elites.name_color(t), "bar": UnitFrame.NEUTRAL if t.neutral else UnitFrame.FOE,
			"level_col": UnitFrame.danger_color(cb, t, p),
			"sub": "Dead" if t.dead else (rank if rank != "" else ("Neutral" if t.neutral else "Hostile"))}
		# with companions along: who it is after
		var prey = null if t.dead or main.party.members().is_empty() else _prey(t)
		if prey != null:
			look["note"] = ["on you", Color("#ff9a6a")] if prey == p else ["on " + prey.name.get_slice(" ", 0), Color("#9fe09a")]
	else:
		t = null
	tf_box.show_for(t, look)
	tf_status.show_for(t, tf_box.position + Vector2(4, tf_box.size.y + 4))


## Whoever a creature is angriest at, or null.
func _prey(m):
	var best = null
	for e in m.threat:
		if not e.dead and (best == null or float(m.threat[e]) > float(m.threat[best])):
			best = e
	return best


func error(msg: String) -> void:
	if main != null:
		main.sfx("ui_error")
	err_label.text = msg
	if err_tween:
		err_tween.kill()
	err_label.modulate.a = 1.0
	err_tween = create_tween()
	err_tween.tween_interval(1.1)
	err_tween.tween_property(err_label, "modulate:a", 0.0, 0.4)


func show_death(on: bool) -> void:
	if on:
		death_recap.show_story(main.combat.hurt_log.story())
		_fit_death.call_deferred()
		death_text.text = "Your spirit can return to the start of this floor, for another try." if main.combat._boss_room(main.P.x, main.P.z) > 0 else "Your spirit can return to the chapel at Fort Aldmere."
	death_box.visible = on
	if death_tint != null:
		death_tint.visible = on


## Wrapped lines only know their height once they have their width, so the window is fitted a frame later.
func _fit_death() -> void:
	await get_tree().process_frame
	death_box.offset_left = -170
	death_box.offset_right = 170
	death_box.offset_top = -70
	death_box.offset_bottom = 70


func any_panel_open() -> bool:
	for k in panels:
		var pn: Control = panels[k]
		if pn.visible:
			return true
	return false


func _panel(key: String, title: String, w: float, h: float) -> VBoxContainer:
	var p := PanelContainer.new()
	_place(p, 0.5, 0.5, 0.5, 0.5, -w / 2.0, -h / 2.0, w / 2.0, h / 2.0)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH   # when there is more in it than fits
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.visible = false
	p.add_theme_stylebox_override("panel", UiSkin.new("window"))
	game_box.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	keyed(window_head(v, title, func(): close_panel(key)), "text", title)
	panels[key] = p
	return v


## The Esc menu: save, options and quitting. The game saves itself every 10 seconds too.
func _build_game_menu() -> void:
	var v := _panel("menu", "Game Menu", 300, 607)
	v.add_theme_constant_override("separation", 6)
	var list: Array = [
		["Resume", func(): close_panel("menu")],
		["Save Game", func(): main.save_now()],
		["Settings and Keys", func(): toggle_panel("settings"); close_panel("menu")],
		["Graphics", func(): main.cycle_gfx(); refresh_menu()],
		["Interface Size", func(): main.cycle_ui_scale(); refresh_menu()],
		["Move Interface", func(): layout.open()],
		["Auto Loot", func(): main.toggle_auto_loot()],
		["Tips", func(): main.toggle_tips()],
		["Controls", func(): close_panel("menu"); toggle_panel("help")],
		["Save and Quit to Title", func(): main.quit_to_title()],
		["Save and Quit Game", func(): main.quit_game()],
	]
	for it in list:
		var b := _button(str(it[0]), it[1])
		b.custom_minimum_size = Vector2(260, 40)
		b.add_theme_font_size_override("font_size", 17)
		v.add_child(b)
		match str(it[0]):
			"Graphics": menu_gfx = b
			"Interface Size": menu_ui = b
			"Auto Loot": menu_loot = b
			"Tips": menu_tips = b
	var note := _label("The game is paused. It also saves itself every 10 seconds.", 12, DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(260, 0)
	v.add_child(note)


func refresh_menu() -> void:
	if menu_gfx == null or main == null:
		return
	if main.gfx != null:
		menu_gfx.text = "Graphics: " + str(main.gfx.current)
	menu_ui.text = "Interface Size: %d%%" % roundi(float(main.ui_scale) * 100.0)
	if settings != null:
		settings.refresh()
	if menu_loot != null:
		menu_loot.text = "Auto Loot: " + ("On" if main.auto_loot else "Off")
	menu_tips.text = "Tips: " + ("On" if main.lessons.on else "Off")


func _build_help() -> void:
	var v := _panel("help", "Getting around", 700, 820)
	var txt := RichTextLabel.new()
	txt.bbcode_enabled = true
	txt.fit_content = true
	txt.custom_minimum_size = Vector2(590, 300)
	keyed(txt, "text", "[b]{forward}[/b] runs forward, [b]{back}[/b] backs up, [b]{left}[/b] and [b]{right}[/b] strafe. [b]{turn_left}[/b] and [b]{turn_right}[/b] turn the camera. You can change every key in Settings, in the game menu.\n" + \
		"Drag with the mouse to look around. Scroll to zoom.\n" + \
		"Left-click selects. Right-click the ground to walk there, or right-click someone or something far away to walk over to it.\n" + \
		"[b]{jump}[/b] jumps. [b]{walk}[/b] or the Running button switches between running and walking. [b]{autorun}[/b] or [b]Num Lock[/b] runs forward on its own until you press {forward} or {back}.\n" + \
		"[b]{interact}[/b] does whatever is beside you: talk, loot, gather, open a cracked wall, light a brazier, read or break an urn. Clicking works too.\n" + \
		"[b]Combat:[/b] click a creature or press [b]{target}[/b] to target it. Right-click it to attack. The keys [b]{slot1}[/b] to [b]{slot12}[/b] use what is on your action bar (more abilities are learned at levels 4 and 5, and with your specialization). Shift with the same keys (S+1 on the button) uses the bar above it, and you can change keys under Settings and Keys in the game menu. Warriors build Rage by fighting, Stalkers spend fast-refilling Energy, and Arcanists and Clerics spend Mana. Spells with a cast time stop if you move. [b]Esc[/b] closes windows, then clears your target, then opens the game menu (save, options, quit). The game stands still while the menu, the settings or this page is open.\n" + \
		"Wolves attack on sight. Boars only fight back. The Thornwatch Alpha in the far northwest is much tougher.\n" + \
		"[b]Elites and bosses:[/b] an elite is a tougher monster with random powers, a silver name, a glow and a winged portrait. Point at the icons under its health bar to see what it can do. Bosses have a gold name and a horned skull. Both show as diamonds on the small map, and both drop better loot.\n" + \
		"[b]Talents:[/b] [b]{talents}[/b] opens them. You pick one of two talents at levels 1, 3, 4, 5 and 6, then choose a specialization at level 7. The last boss of each crypt section gives you a power to pick. Click your choices, then press Accept to make them final.\n" + \
		"[b]Enchantments:[/b] powers for your weapon, chest, gloves and boots. Some crypt quests teach you one for good, but it does nothing until you place it: open your character sheet with [b]{character}[/b] and press Enchantments. Moving them is free.\n" + \
		"[b]Braziers:[/b] every crypt floor has five, and they start cold. Press [b]{interact}[/b] beside one to light it for good. Each one left cold makes that floor's boss 30% stronger. A burning one gives back health and Mana once a trip.\n" + \
		"[b]Stats:[/b] open your character sheet with [b]{character}[/b] and point at a line to see what it does for your class.\n" + \
		"[b]Lamp oil:[/b] every crypt floor has two brown pools of it. Lure monsters into one, step out, and press [b]{interact}[/b] to burn them.\n" + \
		"[b]Hidden rooms:[/b] every crypt floor hides two. Watch the walls for a glowing crack and press [b]{interact}[/b] beside it. A gold glow means treasure; a red one means a cursed chest, which holds more but has to be fought for. A pale blue glow means a ghost who will part with its chest for a price.\n" + \
		"[b]Tempering:[/b] Ansgar's quests light the Ember Forge beside the keep. There you heat a piece of gear up to three times with embers from the crypt, and pick one of two changes each time.\n" + \
		"[b]Spellbook:[/b] [b]{spellbook}[/b] lists your abilities. Drag one onto the action bar, or point at it and press the key you want. Drag things along the bar to move them, or off it to take them away. In a fight the bar only moves while the spellbook is open.\n" + \
		"[b]Quests:[/b] [b]![/b] means someone has work for you, [b]?[/b] means you can hand a quest in. Yellow is the main story, turquoise is a side quest. Talk to them to open the quest window. The line marked Next, over your quests on the right, and the gold arrow on the small map show the way from the fort to the bottom of the barrow. In a fight the list shrinks to one line, and it hides while you fight a boss (Settings can keep it open). [b]{journal}[/b] opens your journal, with your quests, the lore you have found and every armor set. Glowing blue mendroot can be gathered with [b]{interact}[/b] or a click.\n" + \
		"[b]Loot:[/b] a dead creature that still holds something sparkles in the colour of the best thing on it, and a rare find or better shows its name. Press [b]{interact}[/b] near the body, or click or right-click it. With Auto Loot on (game menu) you take everything from every body around you at once; hold [b]Ctrl[/b] to open the loot window instead. [b]{bags}[/b] opens your bags, [b]{character}[/b] your character. Click gear in your bags to wear it; hover to compare. A green arrow marks what is better than yours. [b]Ctrl[/b]-click locks a piece, so it can't be sold or broken down. Drag a Healing Draught or a Homeward Candle from your bags to the action bar to use it with a key.\n" + \
		"Hilde the blacksmith sells arms and armor, and Pell Ashby at the farmstead sells draughts. Marta in the fort sells Homeward Candles, which take you to the fort from anywhere and back once. They all buy what you don't need; grey items are junk to sell. The Sell page can also sell all gear worse than yours at once.\n" + \
		"[b]Bank:[/b] Gerda, in the brick house behind Marta's stall in the fort, stores gear and embers for you for free. Click things to move them between your bags and the chest.\n" + \
		"[b]Group:[/b] other adventurers hunt around the woods. Press [b]{group}[/b] for the Group Finder to invite up to two. They follow you and attack your target, and Clerics heal. Click a party frame, or an adventurer, to target them; a Cleric's heals land on a friendly target, or on you.\n" + \
		"[b]{map}[/b] opens the map. In the crypt it shows the floor you are on. The waystone in the fort's square takes you to any waystone you have touched, in the crypt or on the Kingsroad, and back. There are eleven landmarks in Thornwatch Woods. Find them all. [b]Ctrl+M[/b] turns the music on or off.\n" + \
		"[b]Graphics[/b] switches between Low, Medium and High. Use Low on an older computer. [b]UI[/b] makes the interface smaller or larger. The game menu turns the tips for new things on or off, and the Tips page of your journal keeps the ones you have seen.\n" + \
		"[b]Test characters[/b] (ticked when made): [b]F1[/b] gains a level, [b]F2[/b] gives 100 gold, [b]F3[/b] travels to any waystone or the fort, [b]F4[/b] turns damage to you off or on.\n" + \
		"[b]F11[/b] toggles fullscreen. [b]F10[/b] runs a half-minute speed test and copies the result.\n\n" + \
		"[color=#b7a98f]Your game saves itself every 10 seconds and when you quit. Esc opens the menu to save or quit.[/color]\n" + \
		"[color=#8f8574]Music: Glorytales by 0xabad1dea (Melissa Elliott), github.com/0xabad1dea/glorytales, CC BY 4.0. Full credits are in CREDITS.md.[/color]")
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(txt)
	v.add_child(scroll)
	del_btn = _button("Delete character", _on_delete)
	v.add_child(del_btn)


func _on_delete() -> void:
	if not del_armed:
		del_armed = true
		del_btn.text = "Click again to delete"
		get_tree().create_timer(3.0).timeout.connect(_disarm_delete)
		return
	main.delete_character()


func _disarm_delete() -> void:
	del_armed = false
	del_btn.text = "Delete character"


func _build_map() -> void:
	var v := _panel("map", str(wd.d["zone"]), 600, 700)
	map_title = v.get_child(0).get_child(1)
	big_map = Control.new()
	big_map.custom_minimum_size = Vector2(560, 560)
	big_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big_map.clip_contents = true   # quest spots elsewhere stay off it
	big_map.draw.connect(_draw_big_map)
	# The map covers the middle of the screen, where players drag to look around.
	big_map.mouse_filter = Control.MOUSE_FILTER_PASS
	v.get_parent().gui_input.connect(func(e: InputEvent): main.window_drag(e))
	v.add_child(big_map)
	disc_grid = GridContainer.new()
	disc_grid.columns = 2
	disc_grid.add_theme_constant_override("h_separation", 24)
	v.add_child(disc_grid)


# ---------------- public API ----------------
func show_game(_player_name: String) -> void:
	game_box.visible = true


func chat(kind: String, msg: String) -> void:
	var col := INK
	match kind:
		"sys":
			col = Color("#ffe36b")
		"disc":
			col = Color("#9fe08a")
		"say":
			col = Color.WHITE
		"xp":
			col = Color("#c9a7ff")
		"yell":
			col = Color("#ff6a4a")
		"loot":
			col = Color("#8fd0ff")
	chat_log.push_color(col)
	chat_log.add_text(msg)
	chat_log.pop()
	chat_log.newline()
	while chat_log.get_paragraph_count() > 80:
		chat_log.remove_paragraph(0)


## A story or danger moment: written to the log and shown on screen for a few seconds.
func event(msg: String) -> void:
	chat("sys", msg)
	notices.push(msg)


func banner(title: String, sub: String) -> void:
	var big: Label = banner_label.get_child(0)
	big.text = title
	# whole sentences, such as a boss's words, are easier to read in the plain letters
	var said := title.right(1) in [".", "!", "?"]
	if said:
		big.remove_theme_font_override("font")
	else:
		big.add_theme_font_override("font", serif)
	big.add_theme_font_size_override("font_size", 34 if said else 44)
	banner_label.get_child(1).text = sub
	banner_label.get_child(1).visible = sub != ""
	if banner_tween:
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(2.8)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.8)


func set_zone(z: String) -> void:
	zone_label.text = z
	var size := 15
	while size > 10 and serif.get_string_size(z, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 176.0:
		size -= 1
	zone_label.add_theme_font_size_override("font_size", size)


func set_clock(s: String) -> void:
	clock_label.text = s


func set_found(n: int, total: int) -> void:
	found_label.text = "Found %d/%d" % [n, total]


func set_fps(n: int) -> void:
	fps_label.text = "%d FPS" % n


func set_gfx_label(preset: String) -> void:
	gfx_btn.text = "Graphics: " + preset


func set_walk_label(walking: bool) -> void:
	walk_btn.text = "Walking" if walking else "Running"


func toggle_panel(key: String) -> void:
	if panels[key].visible:
		close_panel(key)
	else:
		panels[key].visible = true
		if main != null:
			main.sfx({"bags": "ui_bag", "quests": "ui_book", "spellbook": "ui_book", "talents": "ui_book", "map": "ui_book"}.get(key, "ui_open"))
		if key == "map":
			refresh_map()
		if key == "menu":
			refresh_menu()
		if key == JournalUI.PANEL:
			journal.refresh()


func close_panel(key: String) -> void:
	panels[key].visible = false
	_hide_item_tip()


func close_panels() -> void:
	for k in panels:
		panels[k].visible = false
	_hide_item_tip()


func _hide_item_tip() -> void:
	if main != null and main.items != null and main.items.ui != null:
		main.items.ui.hide_tip()


## Draws newly opened crypt tiles on the minimap (a hidden room that has been found).
func map_tiles(tiles: Array) -> void:
	if crypt_tex == null:
		return
	var img := crypt_tex.get_image()
	for t in tiles:
		img.set_pixel(t.x, t.y, CRYPT_FLOOR)
	crypt_tex.update(img)


func refresh_minimap() -> void:
	map_foot.visible = _floor() == 0
	floor_status.refresh()
	mini.queue_redraw()
	if panels["map"].visible and _map_floor != _floor():
		refresh_map()
	if panels["map"].visible:
		big_map.queue_redraw()


func refresh_map() -> void:
	big_map.queue_redraw()
	for c in disc_grid.get_children():
		c.queue_free()
	_map_floor = _floor()
	map_title.text = str(wd.d["zone"]) if _map_floor == 0 else "%s, floor %d" % [wd.cr["level_info"][_map_floor - 1]["name"], _map_floor]
	if _map_floor > 0:
		_crypt_legend()
		return
	for l in wd.landmarks:
		var on: bool = main.disc.has(l["id"])
		disc_grid.add_child(_label(("◆ " + str(l["name"])) if on else "◇ Undiscovered", 14, INK if on else Color("#6f6656")))


var _map_floor := 0   # what the big map shows: a crypt floor, or 0 for the woods


## The crypt floor the player is on, 0 outdoors.
func _floor() -> int:
	if main.P == null or not wd.in_crypt(main.P.x, main.P.z):
		return 0
	return wd.crypt_level(main.P.x / wd.C - wd.CT0)


## Under the map of a crypt floor: what the marks mean, and which other floors quests lead to.
func _crypt_legend() -> void:
	for m in [["▲ Stairs up", INK], ["▼ Stairs down", GOLD], ["◆ Waystone", WAY_BLUE], ["● Brazier, dark until lit", BRAZIER], ["○ Quest spot, ? quest to hand in", qref.YELLOW], ["○ Side quests are this color", qref.SIDE_COL]]:
		disc_grid.add_child(_label(m[0], 14, m[1]))
	var other := {}
	for a in qref.areas:
		var p: Vector2 = a["p"]
		var n: int = wd.crypt_level(p.x / wd.C - wd.CT0) if wd.in_crypt(p.x, p.y) else 0
		if n != _map_floor:
			other[n] = true
	if other.is_empty():
		return
	var floors: Array = other.keys().filter(func(n): return n > 0)
	floors.sort()
	var where: Array = ["on floor " + ", ".join(floors.map(func(n): return str(n)))] if not floors.is_empty() else []
	if other.has(0):
		where.append("above ground")
	disc_grid.add_child(_label("More quest spots " + " and ".join(where), 14, DIM))


# ---------------- map drawing ----------------
func _arrow(c: Control, at: Vector2, face: float, size: float, col: Color) -> void:
	var f := Vector2(sin(face), cos(face))
	var r := Vector2(f.y, -f.x)
	var pts := PackedVector2Array([at + f * size, at - f * size * 0.7 + r * size * 0.75, at - f * size * 0.7 - r * size * 0.75])
	c.draw_colored_polygon(pts, col)
	var outline := PackedVector2Array(pts)
	outline.append(pts[0])
	c.draw_polyline(outline, Color.BLACK, 1.5)


func _diamond(c: Control, at: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array([at + Vector2(0, -s), at + Vector2(s * 0.75, 0), at + Vector2(0, s), at + Vector2(-s * 0.75, 0)])
	c.draw_colored_polygon(pts, col)
	var outline := PackedVector2Array(pts)
	outline.append(pts[0])
	c.draw_polyline(outline, Color.BLACK, 1.0)


func _draw_minimap() -> void:
	if main.P == null:
		return
	var sz := mini.size
	var span := 60.0
	var C: float = wd.C
	var at: Vector3 = main.house.map_pos()
	var px: float = at.x / C
	var pz: float = at.z / C
	if crypt_tex != null and wd.in_crypt(main.P.x, main.P.z):
		mini.draw_rect(Rect2(Vector2.ZERO, sz), Color("#141210"))
		mini.draw_texture_rect_region(crypt_tex, Rect2(Vector2.ZERO, sz), Rect2(px - wd.CT0 - span / 2.0, pz - wd.CZ0 - span / 2.0, span, span))
	else:
		mini.draw_texture_rect_region(map_tex, Rect2(Vector2.ZERO, sz), Rect2(px - span / 2.0, pz - wd.TOP - span / 2.0, span, span))
	var sc := sz.x / span
	var ctr := sz / 2.0
	for e in main.ents:
		if e == main.P:
			continue
		var p := ctr + Vector2(e.x / C - px, e.z / C - pz) * sc
		if p.x < 0 or p.y < 0 or p.x > sz.x or p.y > sz.y:
			continue
		if e.kind == "npc":
			mini.draw_circle(p, 2.6, Color("#ffe36b"))
			if e.mark != null and e.mark.visible:
				mini.draw_string(ThemeDB.fallback_font, p + Vector2(-4, -4), e.mark.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, e.mark.modulate)
		elif e.kind == "mob":
			if not e.dead:
				var rk: String = main.elites.rank(e)
				if rk == "boss" or rk == "elite":
					_diamond(mini, p, 6.0 if rk == "boss" else 4.5, main.elites.name_color(e))
				else:
					mini.draw_circle(p, 2.0, Color("#f2d84a") if e.neutral else Color("#e33333"))
		else:
			mini.draw_circle(p, 1.8, Color("#d9b38a"))
	for l in wd.landmarks:
		if not main.disc.has(l["id"]):
			continue
		var lp := ctr + Vector2(float(l["x"]) - px, float(l["y"]) - pz) * sc
		if lp.x < 4 or lp.y < 4 or lp.x > sz.x - 4 or lp.y > sz.y - 4:
			continue
		_diamond(mini, lp, 5.0, Color.WHITE)
	_draw_braziers(mini, func(w: Vector2) -> Vector2: return ctr + Vector2(w.x / C - px, w.y / C - pz) * sc, 3.2)
	_draw_ways(mini, func(w: Vector2) -> Vector2: return ctr + Vector2(w.x / C - px, w.y / C - pz) * sc, 5.0, false)
	_draw_quest_areas(mini, func(w: Vector2) -> Vector2: return ctr + Vector2(w.x / C - px, w.y / C - pz) * sc, sc / C, true)
	main.guide.draw_small(mini, ctr, sc / C)
	_arrow(mini, ctr, main.P.face, 8.0, Color.WHITE)
	mini.draw_string(ThemeDB.fallback_font, Vector2(sz.x / 2.0 - 5, 15), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
	mini.draw_rect(Rect2(Vector2.ZERO, sz), LINE, false, 2.0)


func _stair(c: Control, at: Vector2, up: bool, s: float, col: Color) -> void:
	var k := -1.0 if up else 1.0
	var pts := PackedVector2Array([at + Vector2(0, s * k), at + Vector2(s, -s * 0.7 * k), at + Vector2(-s, -s * 0.7 * k)])
	c.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	c.draw_polyline(pts, Color.BLACK, 1.5)


const BRAZIER := Color("#ff8a3a")


## The braziers of this floor that the player has been near: bright when lit, a dark ring when not.
func _draw_braziers(c: Control, to_px: Callable, s: float) -> void:
	var cr = main.crypt
	if cr == null or cr.cb == null or _floor() == 0:
		return
	var box := Rect2(Vector2.ZERO, c.size).grow(-s)
	for b in cr.cb.beacons:
		if int(b["level"]) != _floor() or not (cr.deep["spotted"].has(str(b["id"])) or cr.ever_lit(b)):
			continue
		var p: Vector2 = to_px.call(Vector2(b["pos"].x, b["pos"].z))
		if box.has_point(p):
			c.draw_circle(p, s + 1.5, Color.BLACK)
			c.draw_circle(p, s, BRAZIER)
			if not b["lit"]:
				c.draw_circle(p, s * 0.6, Color("#2a1208"))


## A name on the map, kept inside its edges.
func _map_name(c: Control, at: Vector2, txt: String, col: Color) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var p := Vector2(clampf(at.x - w / 2.0, 4.0, maxf(4.0, c.size.x - w - 4.0)), at.y)
	c.draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
	c.draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


## The stairs and waystones where the player is: this crypt floor's, or the stones outdoors.
func _draw_ways(c: Control, to_px: Callable, s: float, named: bool) -> void:
	var cr = main.crypt
	if cr == null or cr.cb == null:
		return
	var fl := _floor()
	var box := Rect2(Vector2.ZERO, c.size).grow(-s)
	if fl > 0:
		var out: Array = []
		for st in cr.cb.stairs:
			if int(st["level"]) == fl:
				out.append([st["pos"], str(st["dir"]) == "up", str(st["label"]) + (" (sealed)" if cr.is_sealed(st) else "")])
		if fl == 1:
			var e: Dictionary = wd.cr["entrance"]
			out.append([wd.ct(float(e["exit_tile"][0]), float(e["exit_tile"][1])), true, str(e["exit_label"])])
		for o in out:
			var p: Vector2 = to_px.call(Vector2(o[0].x, o[0].z))
			if box.has_point(p):
				_stair(c, p, o[1], s, INK if o[1] else GOLD)
				if named:
					_map_name(c, p + Vector2(0, s + 16.0 if p.y < c.size.y - 30.0 else -s - 6.0), o[2], INK if o[1] else GOLD)
	for w in cr.ways():
		if int(w["level"]) != fl:
			continue
		var p: Vector2 = to_px.call(Vector2(w["pos"].x, w["pos"].z))
		if box.has_point(p):
			_diamond(c, p, s * 1.2, WAY_BLUE)
			if named:
				_map_name(c, p + Vector2(0, -s * 1.2 - 6.0), "Waystone", WAY_BLUE)
	var ember = main.portal.door()
	if ember != null and (fl > 0) == wd.in_crypt(ember.x, ember.z) and (fl == 0 or wd.crypt_level(ember.x / wd.C - wd.CT0) == fl):
		var p: Vector2 = to_px.call(Vector2(ember.x, ember.z))
		if box.has_point(p):
			_diamond(c, p, s * 1.2, main.portal.EMBER)
			if named:
				_map_name(c, p + Vector2(0, -s * 1.2 - 6.0), "Your candle's door", main.portal.EMBER)


## The floor of the crypt the player is on, as large as fits.
func _draw_crypt_map(fl: int) -> void:
	var li: Dictionary = wd.cr["level_info"][fl - 1]
	var from := Rect2(float(li["x"]), float(li["y"]), float(li["w"]), float(li["h"]))
	var sz := big_map.size
	big_map.draw_rect(Rect2(Vector2.ZERO, sz), Color("#141210"))
	var k := minf(sz.x / from.size.x, sz.y / from.size.y)
	var at := (sz - from.size * k) / 2.0
	big_map.draw_texture_rect_region(crypt_tex, Rect2(at, from.size * k), from)
	var C: float = wd.C
	var origin := Vector2(wd.CT0, wd.CZ0) + from.position
	var to_px := func(w: Vector2) -> Vector2: return at + (w / C - origin) * k
	_draw_quest_areas(big_map, to_px, k / C, false, fl)
	_draw_braziers(big_map, to_px, 5.0)
	_draw_ways(big_map, to_px, 9.0, true)
	_arrow(big_map, to_px.call(Vector2(main.P.x, main.P.z)), main.P.face, 10.0, Color("#ff5a3a"))


## Circles where open quest objectives are, and a "?" over whoever takes a finished quest: gold for the
## main story, turquoise for side quests. The side quests are drawn first, so the story lies on top.
func _draw_quest_areas(c: Control, to_px: Callable, px_per_m: float, small: bool, only_floor: int = -1) -> void:
	if qref == null:
		return
	var font := ThemeDB.fallback_font
	for a in qref.areas.filter(func(x): return not _story_area(x)) + qref.areas.filter(_story_area):
		var col: Color = qref.YELLOW if _story_area(a) else qref.SIDE_COL
		if only_floor > 0 and wd.crypt_level(a["p"].x / wd.C - wd.CT0) != only_floor:
			continue
		var p: Vector2 = to_px.call(a["p"])
		if bool(a["ready"]):
			var fs := 16 if small else 20
			c.draw_string_outline(font, p + Vector2(-4, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
			c.draw_string(font, p + Vector2(-4, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			continue
		var r: float = maxf(float(a["r"]) * px_per_m, 5.0)
		c.draw_circle(p, r, Color(col, 0.16))
		c.draw_arc(p, r, 0.0, TAU, 40, Color(col, 0.75), 1.5 if small else 2.0)


func _story_area(a: Dictionary) -> bool:
	return qref.is_main(qref.by_id.get(str(a.get("q", "")), {"id": ""}))


func _draw_big_map() -> void:
	if main.P == null:
		return
	var fl := _floor()
	if fl > 0 and crypt_tex != null:
		_draw_crypt_map(fl)
		return
	var sz := big_map.size
	big_map.draw_texture_rect(map_tex, Rect2(Vector2.ZERO, sz), false)
	var sx := sz.x / float(wd.W)
	var sy := sz.y / float(wd.H - wd.TOP)
	var top: float = wd.TOP
	var font := ThemeDB.fallback_font
	for l in wd.landmarks:
		var on: bool = main.disc.has(l["id"])
		var p := Vector2((float(l["x"]) + 0.5) * sx, (float(l["y"]) - top + 0.5) * sy)
		_diamond(big_map, p, 7.0, Color.WHITE if on else Color(1, 1, 1, 0.35))
		var t := str(l["name"]) if on else "?"
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		big_map.draw_string_outline(font, p + Vector2(-tw / 2.0, -11), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color.BLACK)
		big_map.draw_string(font, p + Vector2(-tw / 2.0, -11), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#ffe9a8") if on else Color("#bbbbbb"))
	var C: float = wd.C
	_draw_quest_areas(big_map, func(w: Vector2) -> Vector2: return Vector2(w.x / C * sx, (w.y / C - top) * sy), sx / C, false)
	_draw_ways(big_map, func(w: Vector2) -> Vector2: return Vector2(w.x / C * sx, (w.y / C - top) * sy), 5.0, false)
	main.guide.draw_big(big_map, func(w: Vector2) -> Vector2: return Vector2(w.x / C * sx, (w.y / C - top) * sy))
	var at: Vector3 = main.house.map_pos()
	_arrow(big_map, Vector2(at.x / C * sx, (at.z / C - top) * sy), main.P.face, 10.0, Color("#ff5a3a"))


# ---------------- quests ----------------
func setup_quests(q) -> void:
	qref = q
	dlg_box = _panel("dialog", "", 440, 470)
	var dp: Control = panels["dialog"]
	_place(dp, 0, 0.5, 0, 0.5, 20, -250, 460, 220)
	dp.grow_horizontal = Control.GROW_DIRECTION_END
	tracker = VBoxContainer.new()
	tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker.add_theme_constant_override("separation", 1)
	_place(tracker, 1, 0, 1, 0, -TRACKER_W - 12.0, 262, -12, 620)
	tracker.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # never past the right edge of the screen
	var th := Theme.new()   # a dark edge, so the words can be read against a bright wall or the sky
	th.set_constant("outline_size", "Label", 5)
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	tracker.theme = th
	game_box.add_child(tracker)
	tracker_line = _label("", 15, GOLD)
	tracker_line.theme = th
	tracker_line.clip_text = true
	tracker_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tracker_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker_line.visible = false
	_place(tracker_line, 1, 0, 1, 0, -TRACKER_W - 12.0, 262, -12, 286)
	game_box.add_child(tracker_line)
	_under_map(mini.get_parent().get_parent())
	journal = JournalUI.new()
	journal.setup(self, q)
	cast_bar = _bar(Color("#d9b048"), Vector2(260, 18))
	_place(cast_bar, 0.5, 1, 0.5, 1, -130, -214, 130, -194)
	cast_bar.visible = false
	game_box.add_child(cast_bar)


## The quest list starts just below the small map's panel.
func _under_map(mm: Control) -> void:
	# from where both would be had the player not moved them (ui_layout.gd)
	var y := maxf(262.0, mm.position.y - mm.get_meta("moved", Vector2.ZERO).y + mm.size.y + 8.0)
	var down: float = y - (tracker.offset_top - tracker.get_meta("moved", Vector2.ZERO).y)
	for c in [tracker, tracker_line]:
		c.offset_top += down
		c.offset_bottom += down


## How much of the quest list shows: all of it, one line while the player fights, nothing while a boss
## fight is on. main.calm_quests false (Settings) keeps it open.
func calm_tracker() -> void:
	if tracker == null or main.fights == null:
		return
	var want := QUESTS_ALL
	if main.calm_quests:
		want = QUESTS_NONE if main.fights.busy() else (QUESTS_LINE if main.combat.in_fight() else QUESTS_ALL)
	if want == QUESTS_LINE:
		tracker_line.text = _tracker_short()
	if want == tracker_state:
		return
	tracker_state = want
	if tracker_tween:
		tracker_tween.kill()
	tracker_tween = create_tween().set_parallel()
	for it in [[tracker, want == QUESTS_ALL], [tracker_line, want == QUESTS_LINE]]:
		var c: Control = it[0]
		if it[1]:
			if not c.visible:
				c.modulate.a = 0.0
			c.visible = true
		tracker_tween.tween_property(c, "modulate:a", 1.0 if it[1] else 0.0, TRACKER_FADE)
		if not it[1]:
			tracker_tween.tween_callback(c.hide).set_delay(TRACKER_FADE)


## The quest list in one line: the next step, or the first quest when there is none.
func _tracker_short() -> String:
	if not main.guide.step.is_empty():
		return "Next: " + str(main.guide.step["text"])
	var act: Array = qref.main_first(qref.active())
	return "" if act.is_empty() else qref.mark_of(act[0]) + str(act[0]["title"])


func set_cast(k: float, txt: String) -> void:
	if k < 0.0:
		cast_bar.visible = false
		return
	cast_bar.visible = true
	_set_bar(cast_bar, k, 1.0, txt)


func _clear(c: Control, keep: int = 0) -> void:
	var kids := c.get_children()
	for i in range(keep, kids.size()):
		kids[i].queue_free()


func _wrap(text: String, size: int, col: Color = INK) -> Label:
	var l := _label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	return l


func _obj_lines(q: Dictionary) -> Array:
	var out: Array = []
	var objs: Array = q["objectives"]
	for i in objs.size():
		var o: Dictionary = objs[i]
		var v: int = mini(qref.prog_of(str(q["id"]), i), int(o["count"]))   # a goal may have been lowered since
		out.append("%s: %d/%d" % [str(o["label"]), v, int(o["count"])])
	return out


func refresh_quests() -> void:
	if qref == null or tracker == null:
		return
	_clear(tracker, 1)   # the first line is the guide's (guide.gd)
	main.guide.refresh()
	var act: Array = qref.active()
	var n := 0
	# main story first under its own heading, then side quests: a filled amber diamond and a larger
	# serif title for the story, a hollow turquoise one for the rest (quests.gd is_main)
	var kind := -1
	for q in qref.main_first(act):
		if n >= 5:
			break
		n += 1
		var ready: bool = qref.is_ready(q)
		var story: bool = qref.is_main(q)
		if int(story) != kind:
			kind = int(story)
			var head := _label("MAIN STORY" if story else "SIDE QUESTS", 11, qref.colour_of(q).darkened(0.25))
			tracker.add_child(head)
		_tracker_line(qref.mark_of(q) + str(q["title"]) + ("  (Complete)" if ready else ""), 16 if story else 14, qref.colour_of(q), story)
		for line in _obj_lines(q):
			# the no-break space keeps the count on the same row as the last word
			_tracker_line("- " + line.replace(": ", ":\u00a0"), 13, Color("#9fe08a") if ready else INK, false, 18.0)
	journal.refresh()
	if panels.has("dialog") and panels["dialog"].visible and dlg_npc != null:
		_dialog_list()


## One tracker row, wrapped to the tracker's width. indent moves the wrapped rows in as well.
func _tracker_line(text: String, size: int, col: Color, heading: bool = false, indent: float = 0.0) -> void:
	var l := _label(text, size, col, heading)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(TRACKER_W, 0)
	if indent > 0.0:
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = indent
		l.add_theme_stylebox_override("normal", pad)
	tracker.add_child(l)


## say: what they have to say about a quest that sent the player to them, in place of a greeting.
func open_dialog(npc, say: String = "") -> void:
	dlg_npc = npc
	dlg_say = say
	panels["dialog"].visible = true
	_dialog_list()


func close_dialog() -> void:
	dlg_npc = null
	panels["dialog"].visible = false


func check_dialog_range() -> void:
	if dlg_npc == null or not panels["dialog"].visible:
		return
	if Vector2(dlg_npc.x - main.P.x, dlg_npc.z - main.P.z).length() > 7.0:
		close_dialog()


func _dialog_head(title: String) -> void:
	_clear(dlg_box)
	window_head(dlg_box, title, close_dialog)


var dlg_opts: Array = []


func dialog_open() -> bool:
	return dlg_npc != null and panels["dialog"].visible


## Picks line i (0 = the first) of the open talk window, as the number keys do.
func dialog_pick(i: int) -> void:
	if i >= 0 and i < dlg_opts.size():
		(dlg_opts[i] as Callable).call()


func _dialog_opt(text: String, cb: Callable, col: Color = INK) -> void:
	dlg_opts.append(cb)
	var b := _button("%d.  %s" % [dlg_opts.size(), text], cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", col)
	dlg_box.add_child(b)


func _dialog_list() -> void:
	var npc = dlg_npc
	_dialog_head(npc.name)
	dlg_opts = []
	if dlg_say != "":
		var said := _wrap(dlg_say, 16)
		said.custom_minimum_size = Vector2(360, 0)
		dlg_box.add_child(said)
	elif not npc.lines.is_empty():
		var greet := _wrap(str(npc.lines[npc.li % npc.lines.size()]), 15, DIM)
		greet.custom_minimum_size = Vector2(360, 0)
		dlg_box.add_child(greet)
	for q in qref.quests_for(npc.npc_id):
		var s: Dictionary = qref.st(str(q["id"]))
		var st := str(s.get("s", ""))
		if st == "d":
			continue
		var mark := "!"
		var col: Color = qref.mark_colour(q)
		if st == "a":
			var rdy: bool = qref.is_ready(q)
			mark = "?" if rdy else "..."
			col = col if rdy else DIM
		var qid := str(q["id"])
		_dialog_opt(mark + "  " + str(q["title"]), _dialog_quest.bind(qid), col)
	if main.items.is_vendor(str(npc.npc_id)):
		_dialog_opt("Let me browse your goods.", func():
			close_dialog()
			main.items.open_vendor(npc))
	for sv in main.npc_services(npc):
		_dialog_opt(str(sv.get("label", "...")), main.use_service.bind(npc, sv), Color("#9fd0ff"))
	_dialog_opt("Goodbye.", func(): close_dialog(), DIM)
	_fit_dialog.call_deferred()


## Shrinks the talk window to its options, so a short menu has no empty box under it.
func _fit_dialog() -> void:
	var p: PanelContainer = panels.get("dialog")
	if p == null:
		return
	p.reset_size()
	var h := clampf(p.get_combined_minimum_size().y, 120.0, 470.0)
	p.offset_top = -h / 2.0
	p.offset_bottom = h / 2.0


## Shows one answer in the talk window, with a way back to the list.
func dialog_say(title: String, text: String) -> void:
	if not dialog_open():
		return
	_dialog_head(title)
	var w := _wrap(text, 16)
	w.custom_minimum_size = Vector2(360, 0)
	dlg_box.add_child(w)
	dlg_opts = []
	_dialog_opt("Back", func(): _dialog_list(), DIM)
	_fit_dialog.call_deferred()


func _dialog_quest(qid: String) -> void:
	var q: Dictionary = qref.by_id[qid]
	var s: Dictionary = qref.st(qid)
	var active := str(s.get("s", "")) == "a"
	var ready: bool = active and qref.is_ready(q)
	_dialog_head(str(q["title"]))
	if q.has("chain"):
		dlg_box.add_child(_label(qref.chain_text(q), 13, DIM))
	if ready:
		dlg_box.add_child(_wrap(str(q.get("end", "Well done.")), 16))
	else:
		dlg_box.add_child(_wrap(qref.text_of(q), 16))
	dlg_box.add_child(_label("Objectives", 17, GOLD, true))
	if active:
		for line in _obj_lines(q):
			dlg_box.add_child(_wrap("  - " + line, 14))
	else:
		for o in q["objectives"]:
			dlg_box.add_child(_wrap("  - %s: %d" % [str(o["label"]), int(o["count"])], 14))
	dlg_box.add_child(_label("You will receive" if ready else "Rewards", 17, GOLD, true))
	dlg_box.add_child(RewardView.build(self, q, ready))
	if ready and not main.items.reward_fits(q):
		dlg_box.add_child(_wrap("Your bags are too full for this. Make some room, then press Complete.", 14, Color("#ff6a55")))
	if q.has("cost"):
		var short: bool = main.items.money < int(q["cost"])
		dlg_box.add_child(_wrap("The work costs %s, paid when it is done.%s" % [main.items.money_text(int(q["cost"])), " You have %s." % main.items.money_text(main.items.money) if short else ""], 14, Color("#ff6a55") if short else GOLD))
	dlg_opts = []
	if not active:
		_dialog_opt("Accept", _on_accept.bind(qid), Color("#ffd24a"))
	elif ready:
		_dialog_opt("Complete", _on_complete.bind(qid), Color("#ffd24a"))
	_dialog_opt("Back", func(): _dialog_list(), DIM)
	_fit_dialog.call_deferred()


func _on_accept(qid: String) -> void:
	qref.accept(qid)
	_after_choice()


func _on_complete(qid: String) -> void:
	qref.complete(qid)
	if str(qref.st(qid).get("s", "")) != "d":
		_dialog_quest(qid)   # no room for the reward, or no money for the work: it says so
		return
	_after_choice()


func _after_choice() -> void:
	if dlg_npc != null and qref.has_business(dlg_npc.npc_id):
		_dialog_list()
	else:
		close_dialog()
