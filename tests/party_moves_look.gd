extends "res://tests/spells_look.gd"
## Pictures of each companion's skills as they really use them, and a check that each one draws something
## and leaves nothing behind. Run like spells_look.gd (window, fixed clock), or headless with "still".
##   -- out=/tmp/shots  at=crypt  only=sweep,nova


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var out := _arg("out=", "user://")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var cb = game.combat
	var P = game.P
	var party = game.party
	P.lv = cb.level_for_power(20)
	if _arg("at=", "") == "crypt":
		var en: Dictionary = game.wd.cr["entrance"]
		game.teleport(game.wd.ct(float(en["inside_tile"][0]), float(en["inside_tile"][1])), deg_to_rad(float(en.get("inside_face_deg", 180))))
	else:
		var fs := _clearing(game.wd.tw(game.wd.W * 0.5, game.wd.H * 0.6))
		P.x = fs.x
		P.z = fs.y
		P.y = game.wd.floor_y(fs.x, fs.y)
	game.time_of_day = 0.42
	for x in cb.mobs:
		x.dead = true
		x.respawn_at = INF
		(x.m["root"] as Node3D).visible = false
	var m = cb.mobs.filter(func(x): return x.mob_type == "barrow_skeleton" or x.mob_type == "wolf")[0]
	var only := _arg("only=", "").split(",", false)
	var still := args.has("still")
	var face: float = P.face
	var before := _leftovers()
	game.set_process(true)
	root.disable_3d = true
	for cls in ["warrior", "arcanist", "stalker", "cleric"]:
		var e = party.advs.filter(func(a): return a.cls_id == cls)[0]
		for mv in party.data["moves"][cls]:
			var id := str(mv["id"])
			if not only.is_empty() and not only.has(id):
				continue
			for a in party.advs:
				a.in_party = a == e
				a.buffs = []
				a.ex = {}
				(a.m["root"] as Node3D).visible = a == e
			e.lv = P.lv
			party._restat(e)
			e.hp = e.max_hp
			e.dead = false
			var far := 2.2 if cls in ["warrior", "stalker"] else 7.0
			e.x = P.x + sin(face) * 2.5 + cos(face) * 1.0
			e.z = P.z + cos(face) * 2.5 - sin(face) * 1.0
			e.y = game.wd.floor_y(e.x, e.z)
			e.face = face
			m.dead = false
			m.evading = false
			m.max_hp = 1.0e7
			m.hp = m.max_hp
			m.buffs = []
			m.threat = {e: 1.0}
			m.x = e.x + sin(face) * far
			m.z = e.z + cos(face) * far
			m.y = game.wd.floor_y(m.x, m.z)
			m.hx = m.x
			m.hz = m.z
			(m.m["root"] as Node3D).visible = true
			cb.buff(m, {"id": "held", "dur": 60.0, "stun": true})
			game.set_process(false)
			main_place(e)
			main_place(m)
			game.yaw = face + PI + 0.6
			game.pitch = 0.38
			game.set_process(true)
			# only this one skill, and the fight kept from running by itself
			var all: Array = party.data["moves"][cls]
			party.data["moves"][cls] = [mv.duplicate()]
			party.data["moves"][cls][0]["foes"] = 1
			await _frames(3)
			game.set_process(false)
			var n0 := _leftovers()
			var used := false
			e.ex = {}   # it may have used it by itself already
			e.buffs = []
			m.threat = {e: 1.0}
			m.evading = false
			m.dead = false
			if mv.has("below"):
				e.hp = e.max_hp * 0.2
			if str(mv.get("for", "foe")) == "ally":
				party.data["moves"][cls][0]["count"] = 1
				used = party.moves.help(e, [e], 100.0)
			else:
				used = party.moves.strike(e, m)
			party.data["moves"][cls] = all
			_ok(used, cls + " " + id + " was not used")
			var drew := 0
			var t := 0.0
			var shots := [0.2, 0.5]
			var i := 0
			while t < 2.9:
				party._place(e, STEP)
				cb.spells.tick(STEP)
				cb.strikes.tick(STEP)
				await _frames(1)
				t += STEP
				drew = maxi(drew, _leftovers() - n0 + cb.strikes._guards.size())
				if i < shots.size() and t >= shots[i]:
					if not still:
						root.disable_3d = false
						await _frames(1)
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_jpg("%s/%s_%s_%d.jpg" % [out, cls, id, i], 0.9)
						root.disable_3d = true
					i += 1
			e.buffs = []
			for k in 30:
				cb.spells.tick(STEP)
				cb.strikes.tick(STEP)
				await _frames(1)
			print("[moves] %-8s %-12s nodes at most %d, %d left behind" % [cls, id, drew, _leftovers() - before])
			_ok(drew > 0, cls + " " + id + " draws nothing")
			_ok(_leftovers() - before <= 0, cls + " " + id + " leaves nodes in the world")
			game.set_process(true)
	print("[moves] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	game.queue_free()
	await _frames(2)
	quit(1 if fails > 0 else 0)


func main_place(e) -> void:
	e.y = game.floor_of(e)
	game._place(e, 0.1, 0.0)
