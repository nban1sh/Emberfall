extends SceneTree
## Status effect icons check: what abilities, bites and boss powers put on the player and the target
## shows under the right health bar with the right name, order and time, and goes away again.
## Prints [status] lines; exit code 1 if something fails. "-- shots=<folder>" (needs a display) saves pictures.
var main
var cb
var hud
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


func _ok(cond: bool, msg: String) -> void:
	print("[status] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames(2)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


func _names(row) -> Array:
	return row.shown.map(func(s): return s["name"])


func _run() -> void:
	await _frames(5)
	hud = main.hud
	hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.close_panels()
	cb = main.combat
	var P = main.P
	P.max_hp = 100000.0
	P.hp = P.max_hp
	_ok(not hud.pf_status.visible and not hud.tf_status.visible, "nothing shows without effects")

	# every entry of the table has its painting
	var defs: Dictionary = hud.StatusRow.defs()
	var bare := defs.keys().filter(func(k): return hud.painting(defs[k]["icon"][1], defs[k]["icon"][0]) == null)
	_ok(bare.is_empty(), "every effect has a painted icon, missing " + str(bare))

	var m = cb.mobs.filter(func(x): return cb.alive(x) and x.elite.is_empty())[0]
	m.max_hp = 100000.0
	m.hp = m.max_hp
	P.target = m
	# every class: what its abilities put on the target and on the player
	var want := {"dot": ["Bleeding", "Burning", "Poisoned"], "stun": ["Stunned"], "slow": ["Slowed"], "root": ["Held in place"]}
	for cls in cb.class_ids():
		main.p_class = cls
		main.talents.reset()
		cb.set_class(cls)
		for id in cb.kit:
			var a: Dictionary = cb.abil[id]
			m.buffs = []
			cb._debuff(id, a, m, 1.0)
			hud.tf_status.show_for(m, hud.tf_status.position)
			for k in want:
				if a.has(k) and not a.get("charge", false):
					var got: Array = hud.tf_status.shown.filter(func(s): return s["name"] in want[k] and not s["good"] and str(a["name"]) in s["text"])
					_ok(got.size() == 1 and got[0]["tex"] != null, "%s: %s shows as %s" % [cls, a["name"], _names(hud.tf_status)])
		for id in cb.kit:
			var a: Dictionary = cb.abil[id]
			if ["hot", "absorb", "dr", "guard", "leech"].any(func(k): return a.has(k)):
				var b := {"id": id, "from": id, "t": 5.0, "dur": 10.0, "tick": 3.0}
				b.merge(a)
				if b.has("absorb"):
					b["absorb"] = 40.0
				var s: Dictionary = hud.pf_status.describe(b)
				_ok(s["name"] == a["name"] and s["good"] and s["tex"] != null, "%s: %s shows with its own icon" % [cls, a["name"]])
	main.p_class = "warrior"
	cb.set_class("warrior")
	m.buffs = []

	# running game: order, time left, stacks, tooltips
	P.buffs = []
	cb.buff(P, {"id": "wall", "dur": 10.0, "dr": 0.5})
	cb.buff(P, {"id": "thanes_guard", "dur": 30.0, "absorb": 50.0})
	cb.buff(P, {"id": "bleed_wolf", "status": "bleed", "dur": 6.0, "dot": 1.0, "tick": 2.0, "acc": 0.0, "src": m, "thr": 0.0})
	main.talents.crown = 2
	main.talents.crown_t = 14.0
	cb.buff(m, {"id": "stun", "from": "bash", "dur": 3.0, "stun": true})
	cb.buff(m, {"id": "slow", "from": "thunder", "dur": 6.0, "slow": 0.5})
	cb.buff(m, {"id": "ember_blood", "status": "burn", "dur": 6.0, "dot": 1.0, "tick": 2.0, "acc": 0.0, "src": P, "thr": 1.0})
	cb.buff(m, {"id": "test_venom", "status": "poison", "dur": 8.0, "dot": 1.0, "tick": 2.0, "acc": 0.0, "src": P, "thr": 1.0, "stacks": 3})
	cb.buff(m, {"id": "garrote", "dur": 12.0, "dot": 1.0, "tick": 3.0, "acc": 0.0, "src": P, "thr": 1.0})
	m.dmg = float(m.ex["base_dmg"]) * 1.4
	m.ex["enraged"] = true
	await _frames(3)
	_ok(_names(hud.pf_status) == ["Bleeding", "Ironclad", "Hollow Crown", "Thane's Guard"], "on the player, harmful first, then what ends soonest: %s" % [_names(hud.pf_status)])
	_ok(_names(hud.tf_status) == ["Stunned", "Slowed", "Burning", "Poisoned", "Bleeding", "Enraged"] or _names(hud.tf_status) == ["Stunned", "Burning", "Slowed", "Poisoned", "Bleeding", "Enraged"], "on the target: %s" % [_names(hud.tf_status)])
	_ok(hud.tf_status.shown[3]["n"] == 3 and hud.tf_status.shown[5]["left"] < 0.0, "stacks, and a rage without an end")
	var own: Dictionary = hud.pf_status.describe({"id": "ench_x", "name": "Frostbite", "icon": ["frost", 200, "lance"], "text": "Cold.", "t": 3.0, "dur": 3.0, "slow": 0.2})
	_ok(own["name"] == "Frostbite" and own["tex"] == hud.painting("lance") and own["text"].ends_with("Cold.") and not own["good"], "an effect can bring its own name, icon and words")
	_ok("50% less" in hud.pf_status._get_tooltip(Vector2(40, 10)), "pointing at an icon explains it")
	for r in [[hud.pf_status, hud.pf_box], [hud.tf_status, hud.tf_box]]:
		_ok(r[0].visible and not r[0].get_rect().intersects(r[1].get_rect()) and r[0].position.y < r[1].get_rect().end.y + 10.0, "the row is just under its frame")
	_ok(hud.pf_status.get_rect().end.y <= 146.0 and hud.pf_status.get_rect().end.x < hud.tf_box.position.x, "and clear of the party's and target's frames")
	hud.set_fps(60)
	await _shot("status")

	# and they go away
	P.target = P
	await _frames(2)
	_ok(_names(hud.tf_status) == _names(hud.pf_status), "targeting yourself shows your own effects")
	P.target = null
	await _frames(2)
	_ok(not hud.tf_status.visible, "no target, no icons")
	P.target = m
	for i in 130:
		cb._tick_buffs(P, 0.25)
		cb._tick_buffs(m, 0.25)
	main.talents.crown = 0
	await _frames(2)
	_ok(not hud.pf_status.visible and _names(hud.tf_status) == ["Enraged"], "they leave when their time is up")
	print("[status] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
