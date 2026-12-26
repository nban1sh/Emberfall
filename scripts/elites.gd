extends RefCounted
## Elite monsters: now and then a spawn point holds a tougher version of its creature, with one or two
## random powers, worth more experience and better loot. All the numbers are in data/elites.json.
##
## An elite is a creature whose "elite" list (main.gd Ent) holds the ids of its powers; it is empty for
## everything else. promote(m) turns any creature into one, for example a guard in a hidden room:
##     main.elites.promote(m)                          random powers for where it stands
##     main.elites.promote(m, ["burning", "swift"])    these powers
## combat.gd calls roll() where creatures spawn, tick() while one fights, and on_deal() and on_kill().
## Everything an elite puts on the player is an ordinary combat.buff(), so its icon shows by itself.

const Comfort = preload("res://scripts/comfort.gd")
const SILVER := Color("#e3ecff")
const GOLD := Color("#ffb52e")

var main
var data: Dictionary = {}
var powers: Dictionary = {}
var circles: Array = []         # warning circles that go off: src, x, z, t, power, node, mat
var busy := false               # a circle's own blow sets off no burn, chill or healing
var _glow: Dictionary = {}      # power id -> the shared rim material
var _dome_mesh: SphereMesh


func load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/elites.json"))
	if parsed is Dictionary:
		data = parsed
		powers = data["powers"]
	else:
		push_error("elites.json missing or broken")


# ---------------- what a creature is ----------------
## "boss", "elite" (powers, or a named rare), "normal", or "object" for a thing to be destroyed.
func rank(e) -> String:
	if e.kind != "mob":
		return "normal"
	var d: Dictionary = main.combat.ed["types"].get(e.mob_type, {})
	if d.get("object", false):
		return "object"
	if d.get("boss", false) or d.get("echo", false):   # a boss's double looks the part
		return "boss"
	return "elite" if e.rare or not e.elite.is_empty() else "normal"


## The word after the level: "Boss", "Rare", "Elite" or nothing.
func rank_text(e) -> String:
	if rank(e) == "boss":
		return "Boss"
	return "Rare" if e.rare else ("Elite" if not e.elite.is_empty() else "")


func name_color(e) -> Color:
	match rank(e):
		"boss":
			return GOLD
		"elite":
			return SILVER
	return Color("#f2d84a") if e.neutral else Color("#ff6a5a")


## Its powers as entries for the icon row (status_row.gd): they stay for the whole fight.
func shown(e) -> Array:
	return e.elite.map(func(id):
		var p: Dictionary = powers[id]
		return {"name": p["name"], "tex": main.hud.painting(p["icon"][1], p["icon"][0]), "good": true, "text": "%s\n%s" % [p["name"], p["text"]], "left": -1.0, "part": 1.0, "n": 1})


# ---------------- making one ----------------
## Maybe turns a creature that just spawned into an elite.
func roll(m) -> void:
	var cb = main.combat
	var wd = main.wd
	var d: Dictionary = cb.ed["types"][m.mob_type]
	if rank(m) != "normal" or not m.elite.is_empty() or d.get("no_elite", false) or m.ex.get("add", false):
		return
	if m.lv < int(data["min_level"]):
		return
	var crypt: bool = wd.has_crypt() and wd.in_crypt(m.hx, m.hz)
	if cb.rng.randf() >= float(data["chance"]["crypt" if crypt else "outdoors"]) * main.omens.elite_odds(m):
		return
	if crypt:
		var fl: int = wd.crypt_level(m.hx / wd.C - wd.CT0)
		if fl > 0:
			var s: Array = wd.cr["level_info"][fl - 1]["start"]
			var p: Vector3 = wd.ct(float(s[0]), float(s[1]))
			if Vector2(p.x - m.hx, p.z - m.hz).length() < float(data["clear"]):
				return
	for o in cb.mobs if main.crypt == null else main.crypt.all_mobs():
		if o != m and not o.dead and not o.elite.is_empty() and Vector2(o.hx - m.hx, o.hz - m.hz).length() < float(data["apart"]):
			return
	promote(m)


func promote(m, ids: Array = []) -> void:
	if not m.elite.is_empty():
		return
	if ids.is_empty():
		ids = _pick(m)
	# always in the same order, so the first one can name the creature
	ids = data["order"].filter(func(id): return id in ids)
	if ids.is_empty():
		return
	m.elite = ids
	var hp: float = float(data["hp_mult"])
	m.max_hp = roundf(m.max_hp * hp)
	m.hp = roundf(m.hp * hp)
	m.dmg *= float(data["dmg_mult"])
	m.ex["base_dmg"] = float(m.ex.get("base_dmg", 0.0)) * float(data["dmg_mult"])
	if "swift" in ids:
		m.speed *= float(powers["swift"]["speed"])
		m.swing_time *= float(powers["swift"]["swing"])
	m.name = str(powers[ids[0]]["name"]) + " " + m.name
	var root: Node3D = m.m["root"]
	root.scale *= float(data["scale"])
	if m.label != null:
		m.label.modulate = name_color(m)
		m.label.text = m.name + "\nLevel " + str(m.lv) + " Elite"
		m.label.set_meta("full", m.label.text)
	_light_up(root, str(ids[0]))


func _pick(m) -> Array:
	var cb = main.combat
	var wd = main.wd
	var sec := 0
	if wd.has_crypt() and wd.in_crypt(m.hx, m.hz):
		var fl: int = wd.crypt_level(m.hx / wd.C - wd.CT0)
		if fl > 0:
			sec = int(wd.cr["level_info"][fl - 1].get("section", 1))
	var n: Array = data["powers_by_section"][sec]
	var pool: Array = powers.keys()
	var out: Array = []
	for i in cb.rng.randi_range(int(n[0]), int(n[1])):
		var id: String = pool.pop_at(cb.rng.randi() % pool.size())
		out.append(id)
		for pair in data["never_together"]:
			if id in pair:
				pool = pool.filter(func(x): return not x in pair)
	return out


## A glow round its edges in the colour of its first power. Costs no light, so it is cheap.
func _light_up(root: Node3D, id: String) -> void:
	if not _glow.has(id):
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode blend_add, unshaded, cull_back, shadows_disabled;\nuniform vec3 tint : source_color;\nvoid fragment() {\n\tfloat f = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.2);\n\tALBEDO = tint * f * (0.75 + 0.25 * sin(TIME * 2.5));\n}\n"
		var mt := ShaderMaterial.new()
		mt.shader = sh
		mt.set_shader_parameter("tint", Color(str(powers[id]["color"])))
		_glow[id] = mt
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).material_overlay == null:
			mi.material_overlay = _glow[id]


# ---------------- fighting ----------------
## Called every frame while an elite fights tgt and can act.
func tick(m, _tgt, dt: float) -> void:
	var cb = main.combat
	for id in m.elite:
		var p: Dictionary = powers[id]
		if id == "commanding":
			m.ex["el_cmd"] = float(m.ex.get("el_cmd", 0.0)) - dt
			if m.ex["el_cmd"] <= 0.0:
				m.ex["el_cmd"] = 1.0
				for o in cb.mobs:
					if o != m and not o.dead and not o.threat.is_empty() and o.elite.is_empty() and cb.dist(o, m) < float(p["radius"]):
						cb.buff(o, {"id": "commanded", "name": "Commanded", "icon": ["shout", 30, "war_cry"], "dur": 1.6, "more": float(p["more"]), "text": "An elite nearby drives it on."})
		if not p.has("every"):
			continue
		var key := "el_" + str(id)
		m.ex[key] = float(m.ex.get(key, p["first"])) - dt
		if m.ex[key] > 0.0:
			continue
		m.ex[key] = float(p["every"])
		if id == "shielded":
			cb.buff(m, {"id": "elite_ward", "name": "Ward", "icon": ["shield", 210, "ward"], "dur": float(p["dur"]), "absorb": roundf(m.max_hp * float(p["absorb"]))})
			cb.float_text(m, "Warded", Color(str(p["color"])))
			_dome(m)
		elif id == "freezing":
			_circle(m, id)


## More damage for a creature driven on by a commanding elite (combat.deal).
func rally(src) -> float:
	for b in src.buffs:
		if b["id"] == "commanded":
			return 1.0 + float(b["more"])
	return 1.0


## After an elite's own blow has landed on t for a damage (not a burn's tick, not a circle's).
func on_deal(src, t, a: int) -> void:
	if busy or src.elite.is_empty() or a <= 0 or src.dead:
		return
	var cb = main.combat
	if "vampiric" in src.elite and src.hp < src.max_hp:
		cb.heal(src, a * float(powers["vampiric"]["leech"]))
	if t.dead:
		return
	if "burning" in src.elite:
		var p: Dictionary = powers["burning"]
		# a burn already going keeps its beat, or a fast attacker would put it off for ever
		var acc := 0.0
		for b in t.buffs:
			if b["id"] == "elite_burn":
				acc = float(b["acc"])
		cb.buff(t, {"id": "elite_burn", "status": "burn", "dur": float(p["dur"]), "dot": src.dmg * float(p["dot"]), "tick": float(p["tick"]), "acc": acc, "src": src, "thr": 0.0})
	if "freezing" in src.elite:
		cb.buff(t, {"id": "elite_chill", "status": "slow", "dur": float(powers["freezing"]["slow_dur"]), "slow": float(powers["freezing"]["slow"])})


func on_kill(t) -> void:
	if "volatile" in t.elite:
		_circle(t, "volatile")


# ---------------- warning circles ----------------
func _circle(m, id: String) -> void:
	var p: Dictionary = powers[id]
	var col := Color(str(p["color"]))
	var d := disc(m.x, m.z, float(p["radius"]), Comfort.ground(col))
	circles.append({"src": m, "x": m.x, "z": m.z, "t": float(p["fuse"]), "all": float(p["fuse"]), "id": id, "node": d["node"], "mat": d["mat"], "col": col})


## A marked circle lying on the ground: its node, and the material to darken as its time runs out.
func disc(x: float, z: float, r: float, col: Color) -> Dictionary:
	var node := Node3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.04
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col, 0.12)
	cm.material = mat
	var disc := MeshInstance3D.new()
	disc.mesh = cm
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(disc)
	node.add_child(main.combat._ground_ring(r, Color(col, 0.9)))
	main.world_root.add_child(node)
	node.position = Vector3(x, main.wd.wet_y(x, z) + 0.08, z)
	return {"node": node, "mat": mat}


## Every frame, for the circles on the ground: they outlive the creature that left them.
func tick_circles(dt: float) -> void:
	var cb = main.combat
	for c in circles.duplicate():
		c["t"] -= dt
		(c["mat"] as StandardMaterial3D).albedo_color = Color(c["mat"].albedo_color, lerpf(0.5, 0.12, clampf(c["t"] / c["all"], 0.0, 1.0)))
		if c["t"] > 0.0:
			continue
		circles.erase(c)
		c["node"].queue_free()
		var p: Dictionary = powers[c["id"]]
		var src = c["src"]
		if c["id"] == "freezing" and src.dead:
			continue   # its frost dies with it
		var at := {"x": c["x"], "y": main.wd.floor_y(c["x"], c["z"]), "z": c["z"]}
		cb.attacks.land(str(p.get("look", "spirit")), p, Vector3(at["x"], at["y"], at["z"]), 0.0, c["col"])
		for e in [main.P] + main.party.members():
			if not cb.alive(e) or Vector2(e.x - c["x"], e.z - c["z"]).length() > float(p["radius"]):
				continue
			busy = true
			cb.cause = {"move": circle_name(c), "marked": float(c["all"]), "tip": "Step out of the circle."}
			cb.deal(src, e, src.dmg * float(p["mult"]))
			busy = false
			if p.has("root") and cb.alive(e):
				cb.buff(e, {"id": "elite_frost", "status": "root", "dur": float(p["root"]), "root": true})
			if e == main.P:
				main.shake(0.15)


## What the warning and the death window call one of those circles.
func circle_name(c: Dictionary) -> String:
	return str(powers[c["id"]].get("burst", powers[c["id"]]["name"]))


## Takes the circles away, for a new game.
func clear() -> void:
	for c in circles:
		c["node"].queue_free()
	circles = []


## A faint bubble while the ward holds.
func _dome(m) -> void:
	var root: Node3D = m.m["root"]
	if root.has_node("EliteWard"):
		return
	if _dome_mesh == null:
		_dome_mesh = SphereMesh.new()
		_dome_mesh.radial_segments = 24
		_dome_mesh.rings = 12
		_dome_mesh.material = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode blend_add, unshaded, cull_back, shadows_disabled;\nvoid fragment() {\n\tfloat f = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);\n\tALBEDO = vec3(0.35, 0.65, 1.0) * (f * 0.9 + 0.05);\n}\n"
		_dome_mesh.material.shader = sh
	var mi := MeshInstance3D.new()
	mi.name = "EliteWard"
	mi.mesh = _dome_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var h: float = m.label.position.y if m.label != null else 1.6
	mi.scale = Vector3(1.6, h, 1.6) if h > 1.7 else Vector3(1.8, 1.5, 1.8)
	mi.position.y = h * 0.42
	root.add_child(mi)
	# watched here rather than in the fight, so it also goes when the creature dies or gives up
	var tw := mi.create_tween().set_loops()
	tw.tween_interval(0.1)
	tw.tween_callback(func():
		if m.dead or not m.buffs.any(func(b): return b["id"] == "elite_ward" and float(b["absorb"]) > 0.0):
			mi.queue_free())
