extends PanelContainer
## The Sync Saves window on the title screen: picks the shared folder and asks which copy to play when a
## character is not the same here and there. The work is done in save_sync.gd.

var hud
var sync
var body: VBoxContainer
var picker: FileDialog
var told := ""            # what the last click led to
var asked_once := false   # the player has seen the questions and may play without an answer


func setup(hud_ref) -> void:
	hud = hud_ref
	sync = hud.main.sync
	visible = false
	add_theme_stylebox_override("panel", hud.UiSkin.new("window"))
	hud._place(self, 0.5, 0.5, 0.5, 0.5, -400, -330, 400, 390)
	var v := VBoxContainer.new()
	add_child(v)
	hud.window_head(v, "Sync Saves", func(): visible = false)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	scroll.add_child(body)
	picker = FileDialog.new()
	picker.use_native_dialog = true   # the computer's own window, which knows its cloud drives
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.title = "Pick a folder both computers share"
	picker.dir_selected.connect(picked)
	add_child(picker)


func toggle() -> void:
	visible = not visible
	if visible:
		told = ""
		refresh()


func open_if_asking() -> void:
	if not sync.questions.is_empty() or sync.trouble != "":
		visible = true
		refresh()


## Play looks once more, since a cloud drive may have brought something while the title screen was open.
## With a question open, the first press shows it and the next one plays anyway.
func stops_play() -> bool:
	if not sync.on():
		return false
	_check()
	if sync.questions.is_empty() or asked_once:
		visible = false
		return false
	told = "Choose before you play, or press Play again to decide later."
	visible = true
	refresh()
	asked_once = true
	return true


func picked(dir: String) -> void:
	told = sync.choose(dir)
	if told == "":
		_check()
	refresh()


func refresh() -> void:
	hud._clear(body)
	if not sync.on():
		_intro()
		return
	if told != "":
		_line(told, 16, hud.GOLD)
	if sync.trouble != "":
		_line(sync.trouble, 16, Color("#ffb04a"))
	for s in sync.said:
		_line(s, 16)
	for q in sync.questions:
		_question(q)
	if sync.trouble == "" and sync.questions.is_empty():
		_line("Your characters here are up to date.", 16)
	if not sync.waiting.is_empty():
		_line("In the folder, but not on this computer", 17, hud.GOLD)
		for c in sync.waiting:
			var row := HBoxContainer.new()
			body.add_child(row)
			var l: Label = hud._label(_who(c), 15)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var b: Button = hud._button("Bring here", func(): _done(sync.bring(c)))
			row.add_child(b)
			if sync.free_slot() == 0:
				b.disabled = true
				b.tooltip_text = "Every slot is taken. Delete a character first."
	_line("Shared folder: " + sync.folder, 14, hud.DIM)
	_line("Before you switch computers, quit the game and let your cloud drive finish. Get the newest version of the game on both. Settings are not shared.", 14, hud.DIM)
	_buttons([["Check again", func():
			told = ""
			_check()
			refresh()],
		["Open folder", func(): OS.shell_open(sync.folder)],
		["Change folder", pick],
		["Stop syncing", func():
			sync.stop()
			told = ""
			refresh()]])


func _intro() -> void:
	_line("Play the same characters on more than one computer.", 18)
	_line("Pick a folder that both computers share, for example in iCloud Drive, Google Drive or OneDrive, or on a USB stick. Do this once on each computer, with the same folder.", 16)
	_line("The game puts your characters there each time you quit, and looks for newer ones when it starts. After that it works by itself. It only asks when both computers have played the same character.", 16)
	if told != "":
		_line(told, 16, Color("#ffb04a"))
	_buttons([["Choose folder", pick]])


func pick() -> void:
	var at := _cloud_drive()
	if at != "":
		picker.current_dir = at
	picker.popup_centered(Vector2i(900, 600))


## Where the window opens: the first cloud drive found on this computer.
func _cloud_drive() -> String:
	var me := OS.get_environment("USERPROFILE" if OS.get_name() == "Windows" else "HOME").replace("\\", "/")
	var at: Array = [me.path_join("Library/Mobile Documents/com~apple~CloudDocs"), me.path_join("iCloudDrive"),
		OS.get_environment("OneDrive").replace("\\", "/"), me.path_join("Dropbox"), "G:/My Drive" if OS.get_name() == "Windows" else ""]
	for d in at:
		if d != "" and DirAccess.dir_exists_absolute(d):
			return d
	return ""


func _question(q: Dictionary) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", hud._sb(Color(0, 0, 0, 0.3), hud.LINE, 6, 1, 14.0))
	body.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	var nm: String = q["here"]["name"]
	var why := {"newer": "%s has been played on the other computer since." % nm,
		"split": "%s has been played on both computers. Only one can go on as %s, or you can keep both." % [nm, nm],
		"same_name": "There is a %s here and a %s in the folder, and they are not the same." % [nm, nm]}
	v.add_child(hud._wrap(why[q["kind"]], 17, hud.GOLD))
	v.add_child(hud._label("In the folder:  " + _who(q["there"]), 15))
	v.add_child(hud._label("On this computer:  " + _who(q["here"]), 15))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var take: Button = hud._button("Use the newer one" if q["kind"] == "newer" else "Use the one in the folder", func(): _done(sync.answer(q, "take")))
	row.add_child(take)
	var keep: Button = hud._button("Keep this computer's", func(): _done(sync.answer(q, "keep")))
	row.add_child(keep)
	var both: Button = hud._button("Keep both", func(): _done(sync.answer(q, "both")))
	row.add_child(both)
	if q["kind"] == "newer":
		hud.mark(take)
	var small := "The one you don't use is put in a backup folder first."
	if sync.too_new(q["there"]):
		take.disabled = true
		both.disabled = true
		small = "The one in the folder was saved by a newer version of the game. Get the newest version on this computer to use it."
	elif sync.free_slot() == 0:
		both.disabled = true
		both.tooltip_text = "Every slot is taken. Delete a character first."
	v.add_child(hud._wrap(small, 13, hud.DIM))


## "Aldric, level 12 Cleric, saved on a Mac, December 26, 8:14 PM"
func _who(c: Dictionary) -> String:
	var cls := str(hud.main.combat.class_data(c["class"]).get("name", c["class"].capitalize()))
	var t := Time.get_datetime_dict_from_unix_time(int(c["at"]) + int(Time.get_time_zone_from_system()["bias"]) * 60)
	const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	return "%s, %s%s, saved on %s, %s %d, %d:%02d %s" % [c["name"], "level %d " % c["lv"] if c["lv"] > 0 else "", cls, c["from"],
		MONTHS[t["month"] - 1], t["day"], (t["hour"] + 11) % 12 + 1, t["minute"], "AM" if t["hour"] < 12 else "PM"]


func _check() -> void:
	sync.run()
	_stand()


func _done(problem: String) -> void:
	told = problem
	_stand()
	refresh()


## The character by the title screen may be another one now.
func _stand() -> void:
	if sync.changed and not sync.local(hud.main.slot).is_empty():
		hud.main.select_slot(hud.main.slot)


func _line(text: String, size: int, col = null) -> void:
	body.add_child(hud._wrap(text, size, hud.INK if col == null else col))


func _buttons(list: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	for b in list:
		row.add_child(hud._button(b[0], b[1]))
