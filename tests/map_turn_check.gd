extends SceneTree
## With the map open, the player can still turn by dragging the mouse: from beside the map and from on
## it. A captured mouse reports from the middle of the screen, where the map is. Prints [map] lines.
var main
var fails := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[map] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _button(at: Vector2, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _move(at: Vector2, by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = by
	e.button_mask = MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _drag(from: Vector2, what: String) -> void:
	var middle: Vector2 = main.get_viewport().get_visible_rect().size / 2.0
	var at: Vector2 = main.get_viewport().get_final_transform() * middle
	var before: float = main.yaw
	_button(from, MOUSE_BUTTON_RIGHT, true)
	await _frames(1)
	for i in 6:
		# the pointer moves off before it is captured
		_move(from + Vector2(0, 30) if i == 0 else at, Vector2(20, 0))
		await _frames(1)
	_ok(absf(main.yaw - before) > 0.1, "dragging from %s turns the camera (%.2f)" % [what, main.yaw - before])
	_button(at, MOUSE_BUTTON_RIGHT, false)
	await _frames(2)
	_ok(not main.dragging and main.press_btn == 0, "letting go ends the drag from " + what)


func _run() -> void:
	await _frames(3)
	main.start_new("Map", main.p_skin, main.p_hair)
	await _frames(5)
	main.hud.close_panels()
	main.hud.close_dialog()
	main.hud.toggle_panel("map")
	await _frames(3)
	var panel: Control = main.hud.panels["map"]
	var xf: Transform2D = main.get_viewport().get_final_transform()
	var rect := panel.get_global_rect()
	await _drag(xf * Vector2(rect.position.x - 60.0, rect.get_center().y), "beside the map")
	await _drag(xf * rect.get_center(), "on the map")
	_ok(panel.visible, "the map stays open")
	print("[map] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
