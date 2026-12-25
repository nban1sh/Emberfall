extends Node
## The first scene. A model or picture that came in with a pull and has not been imported yet fails to
## load, and the game then runs half built (a dead waystone and stair, 2026-12-25). So look first, and
## say so instead. Preload nothing here: this has to run when other things can't load.

const GAME := "res://scenes/main.tscn"
const IMPORTED := "res://.godot/imported"


func _ready() -> void:
	# An exported game carries its imports with it.
	var missing := unimported() if OS.has_feature("editor") else PackedStringArray()
	if missing.is_empty():
		get_tree().change_scene_to_file.call_deferred(GAME)
		return
	push_error("Files not imported yet (%d): %s" % [missing.size(), ", ".join(missing)])
	_tell(missing)


## Source files whose imported copy is not there. It reads folder listings only; a .import file is
## opened just for a file that looks missing, so a whole project costs next to nothing.
static func unimported() -> PackedStringArray:
	var have := {}
	for f in DirAccess.get_files_at(IMPORTED):
		if not f.ends_with(".md5"):   # that one is a note beside the copy, not the copy
			have[f.left(f.rfind("-") + 33)] = true   # "<name>-<md5 of its path>"
	var out := PackedStringArray()
	_look("res://", have, out)
	return out


static func _look(dir: String, have: Dictionary, out: PackedStringArray) -> void:
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".import"):
			continue
		var src := dir.path_join(f.trim_suffix(".import"))
		if have.has(src.get_file() + "-" + src.md5_text()) or not FileAccess.file_exists(src):
			continue
		var cfg := ConfigFile.new()
		if cfg.load(dir.path_join(f)) != OK:
			continue
		for d in cfg.get_value("deps", "dest_files", []):
			if not FileAccess.file_exists(d):
				out.append(src.trim_prefix("res://"))
				break
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			_look(dir.path_join(d), have, out)


func _tell(missing: PackedStringArray) -> void:
	get_window().title = "Files not imported yet"
	var back := ColorRect.new()
	back.color = Color("#14111a")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size.x = 640
	centre.add_child(box)
	var names := ""
	for i in mini(missing.size(), 6):
		names += "\n    " + missing[i]
	if missing.size() > 6:
		names += "\n    and %d more" % (missing.size() - 6)
	for t in [["Files not imported yet", 30, "#ffd23f"],
			["The game has new files that Godot has not imported, so it can't start properly. Your characters are safe.", 18, "#e8e2d4"],
			["1. Close the game and Godot completely.\n2. Open the project in Godot again and wait until the import progress bar is gone.\n3. Press F5.\n\nIf you see this again, close Godot, delete the .godot folder inside the game folder, and open the project again. That import takes a few minutes.", 18, "#ffffff"],
			["Missing (%d):%s" % [missing.size(), names], 13, "#9a93a8"]]:
		var l := Label.new()
		l.text = t[0]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", t[1])
		l.add_theme_color_override("font_color", Color(t[2]))
		box.add_child(l)
	var quit := Button.new()
	quit.text = "Close the game"
	quit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quit.pressed.connect(func(): get_tree().quit())
	box.add_child(quit)
