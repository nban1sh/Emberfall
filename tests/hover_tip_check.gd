extends SceneTree
## Mouse-over cards: puts the player beside a person, a creature, a plant, a body and some things, looks
## where each is on the screen and checks what the card says, then the marks on the map. Prints [hover]
## lines; exit code 1 if something fails. With a display, "-- shots=<folder>" saves a picture of each.
var main
var tip
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1920, 1080)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[hover] ", "ok   " if cond else "FAIL ", msg)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _said() -> String:
	return " | ".join(tip.shown.map(func(l): return l[0]))


## Stands the player d metres south of p, looking at it.
func _stand(p: Vector3, d: float) -> void:
	main.teleport(Vector3(p.x, 0, p.z + d), PI)
	main.yaw = 0.0
	main.pitch = 0.5
	main.dist = 8.0
	await _frames(20)


func _look(p: Vector3, want: String, what: String, picture: String = "") -> void:
	var mp: Vector2 = main.cam.unproject_position(p)
	tip.look(mp, null)
	_ok(_said().contains(want), "%s: %s" % [what, _said()])
	if shots != "" and picture != "":
		await _shot(picture, mp)
	tip.clear()


func _shot(nm: String, mp: Vector2) -> void:
	var ui: Control = main.hud.ui_root
	var at: Vector2 = ui.get_global_transform().affine_inverse() * mp
	tip.position = at + Vector2(22, 20)
	var mark := TextureRect.new()
	mark.texture = ImageTexture.create_from_image(tip.cog_picture())
	mark.position = at - Vector2(15, 15)
	mark.visible = tip.use
	ui.add_child(mark)
	RenderingServer.render_loop_enabled = true
	await _frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))
	RenderingServer.render_loop_enabled = false
	mark.queue_free()


func _run() -> void:
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
		RenderingServer.render_loop_enabled = false
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(10)
	main.hud.close_panels()
	tip = main.hud.ui_root.get_node("HoverTip")
	tip.set_process(false)
	var up := Vector3(0, 1.0, 0)

	var npc = main.ents.filter(func(e): return e.kind == "npc" and e.npc_id == "vane")[0]
	await _stand(Vector3(npc.x, 0, npc.z), 3.0)
	await _look(Vector3(npc.x, npc.y, npc.z) + up, "Captain Elsbeth Vane", "a person", "person")

	main.combat.spawn_rest()
	var wolf = main.combat.mobs.filter(func(m): return m.mob_type == "wolf" and not m.dead)[0]
	main.god_mode = true
	await _stand(Vector3(wolf.x, 0, wolf.z), 4.0)
	await _look(Vector3(wolf.x, wolf.y + 0.6, wolf.z), "Health", "a creature", "creature")

	main.qs.accept("mendroot")
	var node = main.qs.nodes[0]
	var nat := Vector3(node["x"], main.wd.ground_y(node["x"], node["z"]) + 0.4, node["z"])
	await _stand(nat, 3.0)
	await _look(nat, "Quest: ", "a plant a quest wants", "plant")
	_ok(tip.use, "the cog over the plant")

	for m in main.combat.mobs:   # the rest of its pack would stand over the body
		if m != wolf and Vector2(m.x - wolf.x, m.z - wolf.z).length() < 30.0:
			m.dead = true
			m.m["root"].visible = false
	main.combat.kill(wolf)
	var own: Array = main.items.corpses.filter(func(c): return c["e"] == wolf)
	var body: Dictionary = own[0] if not own.is_empty() else main.items.corpses[0]   # a wolf can leave nothing
	var be = body["e"]
	be.x = wolf.x
	be.z = wolf.z
	be.y = wolf.y
	var at_body := Vector3(wolf.x, wolf.y + 0.3, wolf.z)
	await _stand(at_body, 3.0)
	for m in main.combat.mobs:   # whoever wandered up since
		if m != wolf:
			m.dead = true
			m.respawn_at = INF
			m.m["root"].visible = false
	await _look(at_body, "loot", "a body", "body")

	var chest: Vector2 = main.bank_ui.chest
	var cat := Vector3(chest.x, main.wd.ground_y(chest.x, chest.y) + 0.6, chest.y)
	await _stand(cat, 3.0)
	await _look(cat, "Your chest", "the bank chest")

	var alt: Vector3 = main.shrine.root.position + Vector3(0, 1.3, 0)
	await _stand(alt, 3.5)
	await _look(alt, "Ember shrine", "the shrine", "shrine")
	_ok(Input.get_current_cursor_shape() == Input.CURSOR_HELP or DisplayServer.get_name() == "headless", "the cog over the shrine")

	var b = main.crypt.cb.beacons.filter(func(x): return int(x["level"]) == 1)[0]
	await _stand(b["pos"], 2.5)
	await _look(b["pos"] + Vector3(0, 1.0, 0), "Brazier", "a brazier below ground", "brazier")
	await _stand(nat, 3.0)

	main.hud.toggle_panel("map")
	main.hud.refresh_map()
	await _frames(5)
	var wd = main.wd
	var sz: Vector2 = main.hud.big_map.size
	var l = wd.landmarks[0]
	var at := Vector2((float(l["x"]) + 0.5) * sz.x / wd.W, (float(l["y"]) - wd.TOP + 0.5) * sz.y / (wd.H - wd.TOP))
	tip.show_card(tip.map_card(at))
	_ok(not tip.shown.is_empty(), "a place on the map: " + _said())
	if shots != "":
		await _shot("map", main.hud.big_map.get_global_transform() * at)
	_ok(tip.map_card(Vector2(-50, -50)).is_empty(), "nothing where there is no mark")
	await _frames(40)
	var circles = main.qs.areas.filter(func(a): return str(a.get("q", "")) == "mendroot")
	_ok(not circles.is_empty(), "the plant quest has circles")
	if not circles.is_empty():
		var c: Vector2 = (circles[0]["p"] / wd.C - Vector2(0, wd.TOP)) * Vector2(sz.x / wd.W, sz.y / (wd.H - wd.TOP))
		tip.show_card(tip.map_card(c))
		_ok(_said().contains("(0/"), "a quest circle: " + _said())
		if shots != "":
			await _shot("map_quest", main.hud.big_map.get_global_transform() * c)

	print("[hover] %d failed" % fails)
	quit(1 if fails > 0 else 0)
