extends SceneTree
## Game menu, Move Interface (ui_layout.gd): pieces move, stay on screen, are kept, and go back.
## Prints [layout] lines; exit code 1 if something fails. With shots=<folder> (not headless) it takes pictures.
var main
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.substr(6)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://emberfall_layout.json"))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[layout] ", "ok " if cond else "FAIL ", msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(n: String) -> void:
	if shots == "":
		return
	RenderingServer.render_loop_enabled = true
	await _frames(3)
	RenderingServer.render_loop_enabled = false
	root.get_texture().get_image().save_png(shots.path_join(n + ".png"))


func _run() -> void:
	if shots != "":
		RenderingServer.render_loop_enabled = false
	await _frames(5)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(10)
	var hud = main.hud
	var lay = hud.layout
	var pf: Vector2 = hud.pf_box.position
	var bar: Vector2 = hud.bar_row.position
	var quests: Vector2 = hud.tracker.position
	await _shot("usual")
	hud.toggle_panel("menu")
	await _shot("menu")
	lay.open()
	await _frames(3)
	_ok(lay.visible and paused, "unlocking pauses the game")
	_ok(lay.pieces().size() == 9, "nine pieces (%d)" % lay.pieces().size())
	await _shot("unlocked")

	# a real drag with the mouse
	var box: Control = lay._boxes["player"]
	var at: Vector2 = root.get_final_transform() * box.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	root.push_input(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = at + Vector2(200, 300)
	drag.relative = Vector2(200, 300)
	root.push_input(drag)
	var up := press.duplicate()
	up.pressed = false
	up.position = drag.position
	root.push_input(up)
	await _frames(2)
	_ok(hud.pf_box.position.x > pf.x + 50 and hud.pf_box.position.y > pf.y + 50, "dragging moves the player frame: %s" % (hud.pf_box.position - pf))

	lay.move_piece("bars", Vector2(-400, -300))
	lay.move_piece("quests", Vector2(-500, 100))
	lay.move_piece("map", Vector2(-700, 0))
	await _frames(3)
	_ok(hud.bar_row.position == bar + Vector2(-400, -300), "the action bars move")
	hud._under_map(hud.mini.get_parent().get_parent())
	_ok(hud.tracker.position == quests + Vector2(-500, 100), "the quest list stays where it was put")
	await _shot("moved")

	lay.move_piece("chat", Vector2(-5000, 5000))
	await _frames(2)
	_ok(Rect2(Vector2.ZERO, hud.ui_root.size).encloses(hud.chat_log.get_parent().get_rect()), "a piece cannot be dragged off screen")
	lay.move_piece("menu", Vector2(-5000, -5000))
	hud.close_panel("layout")
	await _frames(3)
	_ok(not paused and not lay.visible, "Lock starts the game again")
	await _shot("locked")

	var kept: Dictionary = lay.moves.duplicate()
	lay.moves = {}
	lay._load()
	_ok(lay.moves.size() == kept.size() and lay.moves["bars"].is_equal_approx(kept["bars"]), "the places are kept")
	main._apply_ui_scale()
	main.ui_scale = 1.5
	main._apply_ui_scale()
	await _frames(4)
	var screen := Rect2(Vector2.ZERO, hud.ui_root.size)
	for p in lay.pieces():
		if lay.moves.has(p["id"]):
			var r: Rect2 = p["box"]
			r.position += lay.moved(p["controls"][0])
			_ok(screen.grow(1).encloses(r), "still on screen at 150%%: %s %s" % [p["id"], r])
	main.ui_scale = 1.0
	main._apply_ui_scale()
	await _frames(4)
	_ok(hud.bar_row.position == bar + Vector2(-400, -300), "back to the chosen place at 100%")

	lay.reset()
	await _frames(3)
	_ok(hud.pf_box.position == pf and hud.bar_row.position == bar and hud.tracker.position == quests, "Standard Layout puts everything back")
	print("[layout] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)
