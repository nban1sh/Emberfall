extends SceneTree
## Talent window check: clicks only mark talents, a specialization and powers; nothing is taken until
## Accept is pressed. Presses the window's real buttons. Prints [tui] lines; exit code 1 if something
## fails. With a display, "-- shots=<folder>" also saves pictures.
var main
var tal
var ui
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()
	# a script error half-way ends _run without a word
	create_timer(60.0).timeout.connect(func():
		print("[tui] FAIL did not reach the end")
		quit(1))


func _ok(cond: bool, msg: String) -> void:
	print("[tui] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


## The window's button whose text, or first tooltip line, is or starts with txt.
func _find(txt: String) -> Button:
	for b in main.hud.panels["talents"].find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.is_queued_for_deletion() and (b.text.begins_with(txt) or b.tooltip_text.begins_with(txt + "\n")):
			return b
	return null


func _press(txt: String) -> void:
	await _frames()
	var b := _find(txt)
	_ok(b != null and not b.disabled, "'%s' can be pressed" % txt)
	if b != null and not b.disabled:
		b.pressed.emit()
	await _frames()


func _can_accept() -> bool:
	var b := _find("Accept")
	return b != null and not b.disabled


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	main.hud.close_panels()
	main.set_process(false)
	tal = main.talents
	ui = main.talent_ui
	main.P.lv = main.combat.level_for_power(20)
	main.P.combat_t = -1000.0
	tal.slain = {"gaoler": true}
	var hp: float = main.P.max_hp
	ui.toggle()
	await _frames()
	_ok(not _can_accept(), "nothing to accept before a choice")

	await _press("Thick Skin")
	_ok(tal.picks.is_empty() and main.P.max_hp == hp, "a click does not take the talent")
	_ok(_can_accept(), "a click opens Accept")
	await _press("Sharpened Edge")
	await _press("Accept")
	_ok(tal.picks.keys() == ["sharpened_edge"], "the other talent of the row can be chosen instead: %s" % [tal.picks.keys()])
	_ok(not _can_accept(), "Accept shuts again")
	await _press("Thick Skin")
	_ok(not _can_accept(), "an accepted row can't be changed")

	await _press("Battle Rhythm")
	await _press("Battle Rhythm")
	_ok(not _can_accept(), "a second click takes the mark off")
	await _press("Battle Rhythm")
	await _press("Clear choices")
	_ok(not _can_accept(), "Clear choices takes every mark off")

	# a specialization, its own rows and a boss power, all in one go
	await _press("Become a Reaver")
	_ok(tal.spec == "" and main.combat.kit.size() == 7, "a click does not choose the specialization")
	await _press("Cruel Steel")
	await _press("Become a Bulwark")
	_ok(ui.plan["picks"].is_empty(), "changing branch drops the marks on the old branch")
	await _press("Become a Reaver")
	await _press("Cruel Steel")
	await _press("Battle Rhythm")
	var pw: Dictionary
	for b in tal.tree()["boss_powers"]:
		if b["boss"] == "gaoler":
			pw = b["options"][0]
	await _press(str(pw["name"]))
	_ok(tal.powers.is_empty(), "a click does not take the power")
	await _shot("planned")

	main.P.combat_t = main.combat.now
	await _press("Accept")
	_ok(tal.spec == "" and tal.picks.size() == 1 and _can_accept(), "a fight blocks Accept and keeps the marks")
	main.P.combat_t = -1000.0
	await _press("Accept")
	_ok(tal.spec == "reaver" and tal.powers == {"gaoler": str(pw["id"])}, "Accept takes the specialization and the power")
	_ok(tal.picks.has("cruel_steel") and tal.picks.has("battle_rhythm"), "and the talents, those of the new branch too")
	_ok("reave" in main.combat.kit, "and the new abilities work")
	await _shot("accepted")

	await _press("Heavy Hand")
	ui.toggle()
	ui.toggle()
	await _frames()
	_ok(not _can_accept() and not tal.picks.has("heavy_hand"), "closing the window drops the marks")

	await _press("Bitter Edge")
	main.items.money = 0
	await _press("Reset talents")
	_ok(tal.spec == "reaver" and _can_accept(), "a reset you can't pay for changes nothing")
	main.items.money = 100000
	await _press("Reset talents")
	_ok(tal.spec == "" and tal.picks.is_empty() and not _can_accept(), "a reset drops the marks too")
	print("[tui] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
