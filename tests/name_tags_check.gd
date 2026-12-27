extends SceneTree
## Names over people and creatures (scripts/name_tags.gd): they don't grow on the screen when the camera comes
## near, fade right by it, don't cover each other, and speech and quest marks stay over them. Prints [names]
## lines; exit code 1 if something fails. "-- shots=<folder>" (needs a display) saves pictures.
const NameTags = preload("res://scripts/name_tags.gd")
var main
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[names] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


## The name's height on the screen with the camera this far in front of it.
func _tall(cam: Camera3D, l: Label3D, away: float) -> float:
	for i in 2:      # again once the name has come down from any stack it stood in
		cam.global_position = l.global_position + Vector3(0, 0, away)
		cam.look_at(l.global_position)
		_settle()
	cam.global_position = l.global_position + Vector3(0, 0, away)
	var up := Vector3(0, l.font_size * l.pixel_size * l.global_transform.basis.get_scale().y, 0)
	return absf(cam.unproject_position(l.global_position).y - cam.unproject_position(l.global_position + up).y)


## Names slide to their places, so give them the time.
func _settle() -> void:
	for i in 400:
		NameTags.place(main)


func _run() -> void:
	for i in 5:
		await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 5:
		await process_frame
	main.hud.close_panels()
	paused = true
	main.process_mode = Node.PROCESS_MODE_DISABLED      # nobody walks off or takes the camera back
	var cam := Camera3D.new()
	cam.fov = 55.0
	root.add_child(cam)
	cam.make_current()
	var people: Array = main.ents.filter(func(e): return e.kind == "npc" and e.label.is_visible_in_tree())
	_ok(people.size() > 2, "people with names stand near the start (%d)" % people.size())
	var e = people[0]
	var l: Label3D = e.label
	var at9 := _tall(cam, l, 9.0)
	var at3 := _tall(cam, l, 3.0)
	_ok(absf(at3 / at9 - 1.0) < 0.15, "a name is as tall on the screen from 3 m as from 9 m (%.0f and %.0f)" % [at3, at9])
	_ok(_tall(cam, l, 20.0) < at9 * 0.6, "and smaller from 20 m")
	_tall(cam, l, 0.9)
	_ok(l.modulate.a < 0.01, "right by the camera it is gone")
	_tall(cam, l, 4.0)
	_ok(l.modulate.a > 0.99, "and back from 4 m")
	e.mark.visible = true
	_tall(cam, l, 3.0)
	_ok(e.mark.global_position.y > l.global_position.y and e.mark.global_position.y - l.global_position.y < 0.35, "the quest mark sits just over the name")

	# two people in one place
	var b = people[1]
	b.m["root"].global_position = e.m["root"].global_position + Vector3(0.1, 0, -0.2)
	_tall(cam, l, 7.0)
	var gap: float = b.label.global_position.y - l.global_position.y
	_ok(gap > 0.3, "the name behind goes above the nearer one (%.2f m)" % gap)
	# side by side, now one a little nearer and now the other: the names stay where they are
	var br: Node3D = b.m["root"]
	var er: Node3D = e.m["root"]
	var flips := 0
	var jump := 0.0
	var above: bool = b.label.global_position.y > l.global_position.y
	var at: float = b.label.position.y
	for i in 40:
		br.global_position = er.global_position + Vector3(0.1, 0, 0.2 if i % 2 == 0 else -0.2)
		NameTags.place(main)
		if (b.label.global_position.y > l.global_position.y) != above:
			flips += 1
		jump = maxf(jump, absf(b.label.position.y - at))
		at = b.label.position.y
	_ok(flips == 0 and jump < 0.1, "names side by side don't change places back and forth (%d times, %.2f m at once)" % [flips, jump])
	br.global_position = er.global_position + Vector3(0.1, 0, 2.0)
	_settle()
	_ok(b.label.global_position.y < l.global_position.y, "but someone who steps well in front gets the lower place")
	br.global_position = er.global_position + Vector3(0.1, 0, -0.2)
	if shots != "":
		for spot in [["near", 3.0], ["far", 9.0]]:
			_tall(cam, l, spot[1])
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(shots.path_join("names_%s.png" % spot[0]))
	print("[names] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
