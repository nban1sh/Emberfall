extends SceneTree
## The "Keep it smooth" setting (scripts/keep_smooth.gd) against a pretended graphics card, its switch in the
## Settings window, and the settings file. Prints [smooth] lines; exit code 1 if something fails.
##   godot --headless --path . --script res://tests/keep_smooth_check.gd
const Smooth = preload("res://scripts/keep_smooth.gd")
var main
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[smooth] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


## Plays a scene that costs the card `fixed` ms plus `pixels` ms with the whole picture. Gives how often it changed.
func _play(s, fixed: float, pixels: float, code: float, looks: int) -> int:
	var changes := 0
	for i in looks:
		var was: int = s.step
		var card: float = fixed + pixels * pow(Smooth.STEPS[s.step], 2.0)
		s.look(maxf(card + 3.0, code), card)
		changes += int(s.step != was)
	return changes


func _run() -> void:
	var s = Smooth.new()
	_ok(_play(s, 5.0, 15.0, 10.0, 30) == 0, "a fast scene keeps every pixel")
	_ok(_play(s, 5.0, 15.0, 60.0, 30) == 0, "slow game code doesn't cost any pixels")
	_play(s, 6.0, 28.0, 10.0, 30)
	_ok(s.step > 0, "a scene too heavy for the card gets fewer pixels")
	_ok(_play(s, 6.0, 28.0, 10.0, 60) == 0, "and then stays as it is")
	_play(s, 60.0, 60.0, 10.0, 30)
	_ok(s.step == Smooth.STEPS.size() - 1, "never fewer than the last step")
	_play(s, 5.0, 15.0, 10.0, 30)
	_ok(s.step == 0, "all pixels are back once there is room")
	var worst := 0
	for pixels in range(10, 60):
		var one = Smooth.new()
		_play(one, 6.0, pixels, 10.0, 20)
		worst = maxi(worst, _play(one, 6.0, pixels, 10.0, 60))
	_ok(worst == 0, "no steady scene makes it go back and forth (%d changes)" % worst)

	for i in 3:
		await process_frame
	main.start_new("Tester", main.p_skin, main.p_hair)
	for i in 3:
		await process_frame
	var ui = main.hud.settings
	_ok(not main.smooth.on and ui.smooth_btn.text.ends_with("Off"), "it is off unless asked for")
	ui.smooth_btn.pressed.emit()
	_ok(main.smooth.on and ui.smooth_btn.text.ends_with("On"), "the switch in Settings turns it on")
	main.smooth.on = false
	main._load_settings()
	_ok(main.smooth.on, "the settings file keeps it")
	main.smooth.step = 1
	main.apply_gfx()
	_ok(is_equal_approx(root.scaling_3d_scale, 0.9), "another graphics preset keeps the step")
	main.smooth.full(root)
	_ok(is_equal_approx(root.scaling_3d_scale, 1.0), "the speed test gets the full picture")
	main.smooth.step = 1
	main.apply_gfx()
	ui.smooth_btn.pressed.emit()
	_ok(not main.smooth.on and is_equal_approx(root.scaling_3d_scale, 1.0), "switched off, every pixel is back at once")
	quit(1 if fails > 0 else 0)
