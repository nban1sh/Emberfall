extends RefCounted
## Quests, quest markers over villagers, and gathering nodes (mendroot).
## Quest text and objectives live in data/quests.json.

const Mendroot := preload("res://scripts/mendroot.gd")
const YELLOW := Color("#ffd23a")
const GREY := Color("#b0b0b0")
const MAIN_COL := Color("#ffae3d")   # main story quests in the log and the tracker: amber, with a gold diamond
const SIDE_COL := Color("#45e0cc")   # side quests: turquoise (waystones are blue), with a hollow diamond; also on the maps and over heads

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
var areas: Array = []      # where the open quest objectives are: {"p": Vector2 (world x, z), "r": metres, "ready": bool}
var t_areas := 0.0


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
		var mat := Mendroot.material(def)
		for pt in def["points"]:
			var p: Vector3 = wd.tw(float(pt[0]), float(pt[1]))
			var n := {"type": str(k), "name": str(def.get("name", k)), "x": p.x, "z": p.z, "up": true, "t": 0.0}
			_make_node_mesh(n, def, mat)
			nodes.append(n)


func _make_node_mesh(n: Dictionary, def: Dictionary, mat: Material) -> void:
	var root := Node3D.new()
	root.position = Vector3(n["x"], wd.ground_y(n["x"], n["z"]) - 0.03, n["z"])
	main.world_root.add_child(root)
	var plant: MeshInstance3D = Mendroot.build(mat, n["x"], n["z"])
	root.add_child(plant)
	var light := OmniLight3D.new()
	light.light_color = Color(str(def.get("leaf", "#5fb0d8")))
	light.light_energy = 0.4
	light.omni_range = 2.2
	light.shadow_enabled = false
	light.position.y = 0.6
	light.visible = false
	root.add_child(light)
	var tag: Label3D = main._tag(str(n["name"]), 1.35, Color("#bdf2ff"), 32)
	root.add_child(tag)
	n["mesh"] = root
	n["plant"] = plant
	n["light"] = light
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
	if not st("bounty").is_empty() and by_id.has("bounty"):
		out.append(by_id["bounty"])   # the contract from the bounty board (bounties.gd)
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
	if closed(q) or not missing(q).is_empty():
		return false
	return main.P.lv >= int(q.get("level", 1)) - 1


## The quests that come before this one ("requires": one id or several).
func needs(q: Dictionary) -> Array:
	var r = q.get("requires", [])
	return r if r is Array else [str(r)]


## Those of them that still stand in its way.
func missing(q: Dictionary) -> Array:
	return needs(q).filter(func(id): return not passed(str(id)))


## Whether the game has gone past this quest without it: it isn't offered once a quest in its "until" has been taken.
func closed(q: Dictionary) -> bool:
	return st(str(q["id"])).is_empty() and q.get("until", []).any(func(id): return not st(str(id)).is_empty())


## Finished, or no longer needed.
func passed(id: String) -> bool:
	return str(st(id).get("s", "")) == "d" or (by_id.has(id) and closed(by_id[id]))


## Where a quest stands in its chain ("The Names Below, part 2 of 5"), or "".
func chain_text(q: Dictionary) -> String:
	var nm := str(q.get("chain", ""))
	if nm == "":
		return ""
	var parts := list.filter(func(o): return str(o.get("chain", "")) == nm)
	return "%s, part %d of %d" % [nm, parts.find(q) + 1, parts.size()]


## Main story quests (quests.json "main", and "story" where there is one) come first in the quest log
## and the tracker and carry a gold diamond; every other quest is a side quest.
func is_main(q: Dictionary) -> bool:
	var m: Dictionary = qd.get("main", {})
	var id := str(q["id"])
	return str(q.get("chain", "")) in m.get("chains", []) or id in m.get("quests", []) or id in qd.get("story", [])


## What the giver says, with a word for the player's class where the text has {class}.
func text_of(q: Dictionary) -> String:
	# Where a quest has a remark about the class, a character with a background gets one about that instead.
	var line := str(q.get("class_line", {}).get(main.p_class, ""))
	if q.has("class_line") and main.backgrounds.vane() != "":
		line = main.backgrounds.vane()
	return str(q["text"]).replace("{class}", line)


## The diamond in front of a quest's title: filled for the main story, hollow for a side quest.
func mark_of(q: Dictionary) -> String:
	return "◆ " if is_main(q) else "◇ "


func colour_of(q: Dictionary) -> Color:
	return MAIN_COL if is_main(q) else SIDE_COL


## The colour of its marks on the maps and over people's heads.
func mark_colour(q: Dictionary) -> Color:
	return YELLOW if is_main(q) else SIDE_COL


## The same quests with the main story ones first, each kind kept in its own order.
func main_first(qs: Array) -> Array:
	return qs.filter(func(q): return is_main(q)) + qs.filter(func(q): return not is_main(q))


## The experience a quest pays now. One that belongs to a crypt section pays less past that
## section's level, as its monsters do.
func xp_of(q: Dictionary) -> int:
	return roundi(float(q.get("xp", 0)) * main.combat.section_share(int(q.get("section", 0))))


func turn_in_of(q: Dictionary) -> String:
	return str(q.get("turn_in", q["giver"]))


func done_count() -> int:
	var n := 0
	for q in list:
		if str(st(str(q["id"])).get("s", "")) == "d":
			n += 1
	return n


## "!" for a quest to give, "?" to turn in, "?" (grey) in progress, "" for nothing. Yellow for the main
## story, which comes first where someone has both, and turquoise for the rest.
func npc_mark(npc_id: String) -> Dictionary:
	return npc_marks().get(npc_id, {})


## The same for everybody at once: npc id -> mark. Ask once for all of them: it goes through every quest.
func npc_marks() -> Dictionary:
	var out := {}
	var rank := {}   # npc id -> twice 3 to hand in, 2 to offer, 1 under way, and one more for the main story
	for q in list:
		var who := ""
		var r := 0
		if str(st(str(q["id"])).get("s", "")) == "a":
			who = turn_in_of(q)
			r = 3 if is_ready(q) else 1
		elif available(q):
			who = str(q["giver"])
			r = 2
		var order := r * 2 + int(is_main(q))
		if who != "" and order > int(rank.get(who, 0)):
			rank[who] = order
			out[who] = {"s": "!" if r == 2 else "?", "c": GREY if r == 1 else mark_colour(q)}
	return out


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
	hud.chat("sys", str(o["label"]) + ": " + str(v) + "/" + str(int(o["count"])))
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
				hud.loot_feed.plain(str(o["item"]))
				prog(str(q["id"]), i, 1)


## Returns what they say about it, if a quest sent the player to them ("say" in quests.json).
func on_talk(npc_id: String) -> String:
	var say := ""
	for q in active():
		var objs: Array = q["objectives"]
		for i in objs.size():
			if str(objs[i]["kind"]) == "talk" and str(objs[i]["target"]) == npc_id:
				if prog_of(str(q["id"]), i) < int(objs[i]["count"]):
					say = str(objs[i].get("say", say))
					if str(q["id"]) == "welcome":
						say = main.backgrounds.say(npc_id, say)
				prog(str(q["id"]), i, 1)
	return say


## How far an objective in the crypt has come: a writing read, braziers burning on a floor, or a
## floor stood on; or the shrine's blessing, kept with them. What was read or lit before the quest was taken counts.
func _crypt_count(o: Dictionary) -> int:
	var cr = main.crypt
	if cr == null or not cr.deep_loaded:
		return 0
	match str(o["kind"]):
		"read":
			return 1 if cr.deep["read"].has(str(o["target"])) else 0
		"bless":
			return 1 if cr.has_mark(str(o["target"])) else 0
		"floor":
			return 1 if cr.level == int(o["target"]) else 0
	return cr.cb.beacons.filter(func(b): return int(b["level"]) == int(o["target"]) and cr.ever_lit(b)).size()


func _on_tower() -> bool:
	return main.P.up and wd.tower.on_deck(main.P.x, main.P.z)


func _check_visit() -> void:
	var tx: float = main.P.x / wd.C
	var ty: float = main.P.z / wd.C
	for q in active():
		var objs: Array = q["objectives"]
		for i in objs.size():
			var o: Dictionary = objs[i]
			var have := prog_of(str(q["id"]), i)
			if have >= int(o["count"]):
				continue
			if str(o["kind"]) == "temper":
				if main.tempering.has_tempered(str(o["target"])):
					prog(str(q["id"]), i, 1)
				continue
			if str(o["kind"]) in ["read", "light", "floor", "bless"]:
				var n := _crypt_count(o)
				if n > have:
					prog(str(q["id"]), i, n - have)
				continue
			if str(o["kind"]) != "visit":
				continue
			for l in wd.landmarks:
				if str(l["id"]) == str(o["target"]) and Vector2(tx - float(l["x"]) - 0.5, ty - float(l["y"]) - 0.5).length() <= float(l["r"]) and (not o.get("top", false) or _on_tower()):
					prog(str(q["id"]), i, 1)
					if o.has("rise"):
						_rise(o["rise"])


## The dead that climb out of the ground where a visit leads ("rise" in quests.json). They come once and are not replaced.
func _rise(r: Dictionary) -> void:
	var lv: Array = r["level"]
	var P = main.P
	# the nearest places the dead can run straight from, and not right at the player's feet
	var from := {}
	for pt in r["at"]:
		var p: Vector3 = wd.tw(float(pt[0]), float(pt[1]))
		var way := Vector2(P.x - p.x, P.z - p.z)
		var far := way.length()
		if far < 6.0:
			far += 200.0
		for i in int(way.length() * 2.0):
			var q := Vector2(p.x, p.z) + way.normalized() * i * 0.5
			if not wd.walkable(q.x, q.y, 0.5):
				far += 100.0
				break
		from[pt] = far
	var places: Array = r["at"].duplicate()
	places.sort_custom(func(a, b): return from[a] < from[b])
	for pt in places.slice(0, int(r["count"])):
		var m = main.combat.spawn_mob(str(r["type"]), [pt[0], pt[1], lv[0], lv[1]], r.get("over", {}))
		if not wd.walkable(m.x, m.z, 0.5):   # scattered up against a stone
			m.x = m.hx
			m.z = m.hz
		m.ex["add"] = true
		m.neutral = false
		main.combat.grow_in(m)
		main.combat.add_threat(m, main.P, 5.0)
	hud.banner(str(r["text"]), "")
	main.sfx("aggro")


func accept(id: String) -> void:
	var q: Dictionary = by_id[id]
	var p: Array = []
	for o in q["objectives"]:
		p.append(0)
	main.quests[id] = {"s": "a", "p": p}
	hud.chat("sys", "Quest accepted: " + str(q["title"]))
	main.sfx("ui_book")
	if main.fights != null:
		main.fights.locks.on_accept(id)   # a boss door this quest opens says so
	_check_visit()
	_changed()


func complete(id: String) -> void:
	var q: Dictionary = by_id[id]
	var s := st(id)
	if str(s.get("s", "")) != "a" or not is_ready(q):
		return
	if not main.items.reward_fits(q):   # the quest waits, so that no reward is lost
		hud.error("Your bags are full.")
		return
	var cost := int(q.get("cost", 0))
	if main.items.money < cost:
		hud.error("You need %s for this." % main.items.money_text(cost))
		return
	main.items.money -= cost
	s["s"] = "d"
	var P = main.P
	main.sfx("quest_done")
	var xp := xp_of(q)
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
	if id == main.bounties.ID:
		main.bounties.dropped()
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
				hud.loot_feed.plain(str(nd["name"]))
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
		if n.get("lit") != on:
			n["lit"] = on
			n["plant"].set_instance_shader_parameter("lit", 1.0 if on else 0.0)
		var near: bool = on and Vector2(n["x"] - P.x, n["z"] - P.z).length() < 25.0
		n["tag"].visible = near
		n["light"].visible = near
	t_marks += dt
	if t_marks > 0.5:
		t_marks = 0.0
		refresh_marks()
	t_areas -= dt
	if t_areas <= 0.0:
		t_areas = 1.0
		areas = objective_areas()
	t_visit += dt
	if t_visit > 0.25:
		t_visit = 0.0
		_check_visit()
		hud.check_dialog_range()
		main.temper_ui.check_range()
		main.bank_ui.check_range()


## Map circles for every open objective (WoW-style quest areas): where its monsters roam, where
## its plants grow, the place to reach or the person to see. A finished quest marks the person to hand it to.
func objective_areas() -> Array:
	var out: Array = []
	for q in active():
		out.append_array(quest_areas(q))
	return out


## The same for one quest under way; "i" is the objective a circle belongs to.
func quest_areas(q: Dictionary) -> Array:
	var out: Array = []
	var C: float = wd.C
	var qid := str(q["id"])
	if qid == main.bounties.ID:
		return main.bounties.areas()
	if is_ready(q):
		var e = _npc_ent(turn_in_of(q))
		if e != null:
			out.append({"p": Vector2(e.x, e.z), "r": 0.0, "ready": true, "q": qid})
		return out
	var objs: Array = q["objectives"]
	for i in objs.size():
		var o: Dictionary = objs[i]
		if prog_of(qid, i) >= int(o["count"]):
			continue
		var pts: Array = []
		var before := out.size()
		match str(o["kind"]):
			"kill", "loot":
				var types: Array = [str(o["target"])]
				types.append_array(o.get("also", []))
				for m in main.combat.mobs:
					if types.has(str(m.mob_type)):
						var sp: Array = m.spawn[1] if m.spawn is Array and m.spawn.size() > 1 and m.spawn[1] is Array else []
						if sp.size() >= 2:
							var w: Vector3 = wd.tw(float(sp[0]), float(sp[1]))
							pts.append(Vector2(w.x, w.z))
						else:
							pts.append(Vector2(m.x, m.z))
			"gather":
				for n in nodes:
					if str(n["type"]) == str(o["target"]):
						pts.append(Vector2(float(n["x"]), float(n["z"])))
			"visit", "bless":
				for l in wd.landmarks:
					if str(l["id"]) == str(o["target"]):
						out.append({"p": Vector2((float(l["x"]) + 0.5) * C, (float(l["y"]) + 0.5) * C), "r": 6.0 if o.get("top", false) else maxf(float(l["r"]) * C, 6.0), "ready": false})
			"read":
				for l in wd.cr.get("lore", []):
					if str(l["id"]) == str(o["target"]):
						var at: Vector3 = wd.ct(float(l["at"][0]), float(l["at"][1]))
						pts.append(Vector2(at.x, at.z))
			"light":
				for b in main.crypt.cb.beacons:
					if int(b["level"]) == int(o["target"]) and not main.crypt.ever_lit(b):
						pts.append(Vector2(b["pos"].x, b["pos"].z))
			"house":
				out.append({"p": Vector2(main.house.door.x, main.house.door.z), "r": 0.0, "ready": false})
			"talk", "temper":
				var e = _npc_ent(str(o["target"]) if str(o["kind"]) == "talk" else str(q["giver"]))
				if e != null:
					out.append({"p": Vector2(e.x, e.z), "r": 4.0, "ready": false})
		for c in _clusters(pts, 45.0):
			out.append(c)
		for k in range(before, out.size()):
			out[k]["i"] = i
			out[k]["q"] = qid
	return out


func _npc_ent(npc_id: String):
	for e in main.ents:
		if e.kind == "npc" and str(e.npc_id) == npc_id:
			return e
	return null


## Groups points that lie within reach metres of each other into circles round each group.
func _clusters(pts: Array, reach: float) -> Array:
	var groups: Array = []
	for p in pts:
		var placed := false
		for g in groups:
			if (g["c"] as Vector2).distance_to(p) < reach:
				g["pts"].append(p)
				var sum := Vector2.ZERO
				for q in g["pts"]:
					sum += q
				g["c"] = sum / float(g["pts"].size())
				placed = true
				break
		if not placed:
			groups.append({"c": p, "pts": [p]})
	var out: Array = []
	for g in groups:
		var r := 8.0
		for q in g["pts"]:
			r = maxf(r, (g["c"] as Vector2).distance_to(q) + 6.0)
		out.append({"p": g["c"], "r": r, "ready": false})
	return out


func refresh_marks() -> void:
	main.forge.refresh()
	var marks := npc_marks()
	for e in main.ents:
		if e.kind != "npc" or e.mark == null:
			continue
		var m: Dictionary = marks.get(str(e.npc_id), {})
		if m.is_empty():
			e.mark.visible = false
		else:
			if e.mark.text != m["s"]:
				e.mark.text = m["s"]
			e.mark.modulate = m["c"]
			e.mark.visible = e.say_t <= 0.0
