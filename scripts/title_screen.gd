extends Control
## The first screen of the game: Play, Settings, Sync Saves, What's New and Exit over the title picture, with the
## changes since the player last played beside them (updates.gd).

const TitleArt = preload("res://scripts/title_art.gd")
const Updates = preload("res://scripts/updates.gd")
const SyncUi = preload("res://scripts/sync_ui.gd")

var hud
var list: Array = []
var news := {}
var news_box: PanelContainer
var notes: RichTextLabel
var news_btn: Button
var play_btn: Button
var sync_ui: SyncUi


func setup(hud_ref) -> void:
	hud = hud_ref
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var art := TitleArt.new()
	art.game_name = str(hud.game.get("title", art.game_name))
	add_child(art)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 14)
	hud._place(menu, 0, 0.5, 0, 0.5, 96, -60, 396, 240)
	add_child(menu)
	play_btn = _choice(menu, "Play", play)
	hud.mark(play_btn)
	_choice(menu, "Settings", open_settings)
	_choice(menu, "Sync Saves", func(): sync_ui.toggle())
	news_btn = _choice(menu, "What's New", func(): news_box.visible = not news_box.visible)
	_choice(menu, "Exit Game", func(): hud.main.quit_game())
	var hint: Label = hud._label("F11 toggles fullscreen.", 14, Color("#cdbf9f"))
	hud._place(hint, 0, 1, 0, 1, 98, -48, 398, -24)
	add_child(hint)

	news_box = PanelContainer.new()
	news_box.add_theme_stylebox_override("panel", hud.UiSkin.new("window"))
	hud._place(news_box, 1, 0, 1, 1, -620, 236, -56, -64)
	add_child(news_box)
	var v := VBoxContainer.new()
	news_box.add_child(v)
	hud.window_head(v, "What's New", func(): news_box.visible = false)
	notes = RichTextLabel.new()
	notes.bbcode_enabled = true
	notes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notes.add_theme_font_size_override("normal_font_size", 16)
	notes.add_theme_constant_override("line_separation", 3)
	notes.add_theme_constant_override("paragraph_separation", 5)
	v.add_child(notes)

	sync_ui = SyncUi.new()
	add_child(sync_ui)
	sync_ui.setup(hud)


func _choice(into: Container, text: String, cb: Callable) -> Button:
	var b: Button = hud._button(text, cb)
	b.custom_minimum_size = Vector2(300, 58)
	b.add_theme_font_override("font", hud.serif)
	b.add_theme_font_size_override("font_size", 23)
	into.add_child(b)
	return b


## The list opens by itself only when there is something the player has not read.
func open() -> void:
	list = Updates.all()
	news = Updates.fresh(list, hud.main.slot_list().any(func(c): return not c.is_empty()))
	var n := Updates.count(list.filter(func(d): return news.has(d["id"])))
	news_btn.text = "What's New" + (" (%d)" % n if n > 0 else "")
	notes.text = hud.main.keys.fill(Updates.text(list, news))
	news_box.visible = n > 0
	visible = true
	sync_ui.open_if_asking()


func play() -> void:
	if sync_ui.stops_play():
		return
	Updates.mark_seen(list)
	hud.show_select()


## The Settings window belongs to the game's interface, which is hidden here: borrow it while it is open.
func open_settings() -> void:
	var p: Control = hud.panels["settings"]
	p.reparent(self, false)
	if not p.visibility_changed.is_connected(_settings_shut):
		p.visibility_changed.connect(_settings_shut)
	p.visible = true
	hud.settings.refresh()


func _settings_shut() -> void:
	var p: Control = hud.panels["settings"]
	if not p.visible:
		p.visibility_changed.disconnect(_settings_shut)
		p.reparent.call_deferred(hud.game_box, false)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hud.close_panel("settings")
		sync_ui.visible = false
		get_viewport().set_input_as_handled()
