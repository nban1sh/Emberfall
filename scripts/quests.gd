extends RefCounted
## Quests, quest markers over villagers, and gathering nodes (mendroot).
## Quest text and objectives live in data/quests.json.

const YELLOW := Color("#ffd23a")
const GREY := Color("#b0b0b0")

var main
var hud
var wd
var qd: Dictionary = {}
var list: Array = []
var by_id: Dictionary = {}
var nodes: Array = []
var gather = null          # {"n": node, "t": seconds} while gathering
var t_marks := 0.0
var t_visit := 0.0


func load_data(world) -> void:
	wd = world
	var f := FileAccess.open("res://data/quests.json", FileAccess.READ)
	var parsed = JSON.parse_string(f.get_as_text()) if f != null else null
	qd = parsed if parsed is Dictionary else {}
	list = qd.get("quests", [])
	for q in list:
		by_id[str(q["id"])] = q
	var nd: Dictionary = qd.get("nodes", {})
	for k in nd:
		for pt in nd[k]["points"]:
			wd.clear_at(int(pt[0]), int(pt[1]), 0)


func setup(main_ref) -> void:
	main = main_ref
	hud = main.hud
	var nd: Dictionary = qd.get("nodes", {})
	for k in nd:
		var def: Dictionary = nd[k]
		for pt in def["points"]:
			var p: Vector3 = wd.tw(float(pt[0]), float(pt[1]))
			var n := {"type": str(k), "name": str(def.get("name", k)), "x": p.x, "z": p.z, "up": true, "t": 0.0}
			_make_node_mesh(n, def)
			nodes.append(n)


func _make_node_mesh(n: Dictionary, def: Dictionary) -> void:
	var models = main.models
	var root := Node3D.new()
	root.position = Vector3(n["x"], wd.ground_y(n["x"], n["z"]), n["z"])
	main.world_root.add_child(root)
	var leaf: StandardMaterial3D = models.mat(str(def.get("leaf", "#5fb0d8"))).duplicate()
	leaf.emission_enabled = true
	leaf.emission = Color(str(def.get("leaf", "#5fb0d8"))).darkened(0.5)
	for i in 5:
		var a := i * 1.26
		models.part(root, models.sphere(0.12), leaf, Vector3(cos(a) * 0.16, 0.3, sin(a) * 0.16), Vector3(0.5, 2.4, 0.5), Vector3(sin(a) * 0.45, 0, -cos(a) * 0.45))
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.albedo_color = Color(str(def.get("glow", "#c8f4ff")))
	var orb: MeshInstance3D = models.part(root, models.sphere(0.14), om, Vector3(0, 0.72, 0), Vector3.ONE, Vector3.ZERO, false)
	var tag: Label3D = main._tag(str(n["name"]), 1.25, Color("#bdf2ff"), 32)
	root.add_child(tag)
	n["mesh"] = root
	n["orb"] = orb
	n["tag"] = tag


# ---------------- state ----------------
func st(id: String) -> Dictionary:
	var s = main.quests.get(id, null)
	return s if s is Dictionary else {}


func prog_of(id: String, i: int) -> int:
	var s := st(id)
	if s.is_empty():
		return 0
	var p: Array = s.get("p", [])
	return int(p[i]) if i < p.size() else 0


func active() -> Array:
	var out: Array = []
	for q in list:
		if str(st(str(q["id"])).get("s", "")) == "a":
			out.append(q)
	return out


func is_ready(q: Dictionary) -> bool:
	var objs: Array = q["objectives"]
	for i in objs.size():
		if prog_of(str(q["id"]), i) < int(objs[i]["count"]):
			return false
	return true


func available(q: Dictionary) -> bool:
	if not st(str(q["id"])).is_empty():
		return false
	if q.has("requires") and str(st(str(q["requires"])).get("s", "")) != "d":
		return false
	return main.P.lv >= int(q.get("level", 1)) - 1


func turn_in_of(q: Dictionary) -> String:
	return str(q.get("turn_in", q["giver"]))


func done_count() -> int:
	var n := 0
	for q in list:
		if str(st(str(q["id"])).get("s", "")) == "d":
			n += 1
	return n


## "!" for a quest to give, "?" (yellow) to turn in, "?" (grey) in progress, "" for nothing.
func npc_mark(npc_id: String) -> Dictionary:
	if npc_id == "":
		return {}
	var m := {}
	for q in list:
		var s := st(str(q["id"]))
		var mine := turn_in_of(q) == npc_id
		if str(s.get("s", "")) == "a" and mine and is_ready(q):
			return {"s": "?", "c": YELLOW}
		if available(q) and str(q["giver"]) == npc_id:
			m = {"s": "!", "c": YELLOW}
		elif m.is_empty() and str(s.get("s", "")) == "a" and mine:
			m = {"s": "?", "c": GREY}
	return m


func has_business(npc_id: String) -> bool:
	return not npc_mark(npc_id).is_empty()


func quests_for(npc_id: String) -> Array:
	var out: Array = []
	for q in list:
		var s := st(str(q["id"]))
		if str(s.get("s", "")) == "a" and turn_in_of(q) == npc_id:
			out.append(q)
		elif available(q) and str(q["giver"]) == npc_id:
			out.append(q)
	return out


func gather_active() -> bool:
	for q in active():
		for o in q["objectives"]:
			if str(o["kind"]) == "gather":
				return true
	return false


# ---------------- progress ----------------
func prog(id: String, i: int, n: int) -> void:
	var s := st(id)
	if str(s.get("s", "")) != "a":
		return
	var q: Dictionary = by_id[id]
	var o: Dictionary = q["objectives"][i]
	var p: Array = s["p"]
	var v := mini(int(o["count"]), int(p[i]) + n)
	if v == int(p[i]):
		return
	p[i] = v
	hud.chat("sys", str(o["label"]) + ": " + str(v) + "/" + str(o["count"]))
	if is_ready(q):
		hud.chat("sys", str(q["title"]) + " (Complete)")
		hud.banner(str(q["title"]), "Objective complete")
	_changed()


func on_kill(mob) -> void:
	for q in active():
		var objs: Array = q["objectives"]
		for i in objs.size():
			var o: Dictionary = objs[i]
			if str(o["target"]) != mob.mob_type and not (o.get("also", []) as Array).has(mob.mob_type):
				continue
			if str(o["kind"]) == "kill":
				prog(str(q["id"]), i, 1)
			elif str(o["kind"]) == "loot" and prog_of(str(q["id"]), i) < int(o["count"]) and randf() < float(o.get("chance", 1.0)):
				hud.chat("loot", "You receive: " + str(o["item"]))
				prog(str(q["id"]), i, 1)


func on_talk(npc_id: String) -> void:
	for q in active():
		var objs: Array = q["objectives"]
		for i in objs.size():
			if str(objs[i]["kind"]) == "talk" and str(objs[i]["target"]) == npc_id:
				prog(str(q["id"]), i, 1)


func _check_visit() -> void:
	var tx: float = main.P.x / wd.C
	var ty: float = main.P.z / wd.C
	for q in active():
		var objs: Array = q["objectives"]
		for i in objs.size():
			var o: Dictionary = objs[i]
			if str(o["kind"]) != "visit" or prog_of(str(q["id"]), i) >= int(o["count"]):
				continue
			for l in wd.landmarks:
				if str(l["id"]) == str(o["target"]) and Vector2(tx - float(l["x"]) - 0.5, ty - float(l["y"]) - 0.5).length() <= float(l["r"]):
					prog(str(q["id"]), i, 1)


func accept(id: String) -> void:
	var q: Dictionary = by_id[id]
	var p: Array = []
	for o in q["objectives"]:
		p.append(0)
	main.quests[id] = {"s": "a", "p": p}
	hud.chat("sys", "Quest accepted: " + str(q["title"]))
	main.sfx("ui_ok")
	_check_visit()
	_changed()


func complete(id: String) -> void:
	var q: Dictionary = by_id[id]
	var s := st(id)
	if str(s.get("s", "")) != "a" or not is_ready(q):
		return
	s["s"] = "d"
	var P = main.P
	main.sfx("coin")
	var xp := int(q.get("xp", 0))
	var cb = main.combat
	if P.lv < cb.max_level() and xp > 0:
		P.xp += xp
		cb.float_text(P, "+" + str(xp) + " XP", Color("#c9a7ff"))
		hud.chat("sys", str(q["title"]) + " completed. +" + str(xp) + " experience.")
		cb.level_check()
	else:
		hud.chat("sys", str(q["title"]) + " completed.")
	main.items.grant_reward(q)
	_changed()


func abandon(id: String) -> void:
	main.quests.erase(id)
	_changed()


func _changed() -> void:
	refresh_marks()
	hud.refresh_quests()
	main._save()


# ---------------- gathering ----------------
func node_near(r: float):
	if not gather_active():
		return null
	var P = main.P
	for n in nodes:
		if n["up"] and Vector2(n["x"] - P.x, n["z"] - P.z).length() < r:
			return n
	return null


func try_gather() -> bool:
	var n = node_near(3.0)
	if n == null:
		return false
	if main.combat.in_combat():
		hud.error("You can't gather in combat")
		return true
	gather = {"n": n, "t": 0.0}
	main.click_target = false
	return true


# ---------------- per frame ----------------
func tick(dt: float) -> void:
	var P = main.P
	var now: float = main.combat.now
	if gather != null:
		if P.moving or P.dead or main.combat.in_combat():
			gather = null
			hud.set_cast(-1.0, "")
			hud.error("Interrupted")
		else:
			gather["t"] = float(gather["t"]) + dt
			var nd: Dictionary = gather["n"]
			var gt := float(qd["nodes"][nd["type"]].get("gather_time", 1.5))
			hud.set_cast(float(gather["t"]) / gt, "Gathering")
			if float(gather["t"]) >= gt:
				nd["up"] = false
				nd["t"] = now + float(qd["nodes"][nd["type"]].get("respawn", 40))
				gather = null
				hud.set_cast(-1.0, "")
				hud.chat("loot", "You receive: " + str(nd["name"]))
				for q in active():
					var objs: Array = q["objectives"]
					for i in objs.size():
						if str(objs[i]["kind"]) == "gather" and str(objs[i]["target"]) == str(nd["type"]):
							prog(str(q["id"]), i, 1)
	var on := gather_active()
	for n in nodes:
		if not n["up"] and now > float(n["t"]):
			n["up"] = true
		var root: Node3D = n["mesh"]
		root.visible = n["up"]
		var orb: MeshInstance3D = n["orb"]
		orb.visible = on
		var tag: Label3D = n["tag"]
		tag.visible = on and Vector2(n["x"] - P.x, n["z"] - P.z).length() < 25.0
		if n["up"]:
			root.rotation.y += dt * 0.4
	t_marks += dt
	if t_marks > 0.5:
		t_marks = 0.0
		refresh_marks()
	t_visit += dt
	if t_visit > 0.25:
		t_visit = 0.0
		_check_visit()
		hud.check_dialog_range()


func refresh_marks() -> void:
	for e in main.ents:
		if e.kind != "npc" or e.mark == null:
			continue
		var m := npc_mark(e.npc_id)
		if m.is_empty():
			e.mark.visible = false
		else:
			e.mark.text = m["s"]
			e.mark.modulate = m["c"]
			e.mark.visible = e.say_t <= 0.0
