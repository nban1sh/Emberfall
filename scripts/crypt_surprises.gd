## Surprises on the crypt's floors, rolled once a trip (data/surprises.json holds every number and name):
##   a shrine that trades health for power until the player leaves the floor;
##   pools of lamp oil to lure monsters into and set alight (spikes and fire vents hurt them too);
##   on some floors a hunter that stalks the player, strikes, and slips away twice before it can be killed;
##   on others a prisoner to free and lead back to where the floor begins.
## crypt.gd runs it: enter() when the floor changes, tick() every frame, use() and click() for the "interact" key
## and the mouse. new_trip() puts everything back; omens.gd calls it when it draws a new trip, and
## without omens it happens when the player walks in from outside.
## Places are picked from the built floor itself, so they follow any change to the layout.
extends RefCounted

const WD := preload("res://scripts/world_data.gd")
const NEAR := 3.2           # how close the player stands to use a shrine or free a prisoner
const RED := Color("#ff4a34")
const SHRINE := {"barrow": "altar", "gaol": "altar", "deep": "carving_stone", "court": "altar", "vault": "ember_altar"}

var crypt
var main
var wd
var cb
var data := {}
var rng := RandomNumberGenerator.new()
var plan := {}              # floor -> {"shrine", "oils", "hunts", "captive", "node"}; what this trip put there
var floor_n := 0
var bargain := {}           # the bargain in force, one of data shrine.bargains
var hunt := {}              # the hunter on the player's track: {"e", "state", "t", "seen", "phase", "sec", ...}
var escort := {}            # the prisoner on this floor: {"e", "who", "state", "waves", "trail", ...}
var pending = null          # Vector3 of what the player is walking over to use
var _maps := {}             # floor -> {tile index: [steps from the floor's start, the tile before it]}


func setup(crypt_ref) -> void:
	crypt = crypt_ref
	main = crypt.main
	wd = crypt.wd
	cb = crypt.cb
	data = WD.load_json("res://data/surprises.json")
	rng.randomize()


# ---------------- trips and floors ----------------
## Everything is used up, killed or freed no longer: every floor is rolled afresh.
func new_trip() -> void:
	_end_bargain()
	_drop_hunter()
	_drop_captive()
	for n in plan:
		_clear_floor(plan[n])
	plan = {}
	_maps = {}
	if floor_n > 0:
		_begin(floor_n)


## The player quits to the title screen, which keeps wd (main.gd leave_to_title): nothing solid of ours stays.
func tidy() -> void:
	floor_n = 0
	new_trip()


## The player is now on floor n (0: outside). Called before the other floors' creatures are parked.
func enter(n: int) -> void:
	var was := floor_n
	floor_n = n
	pending = null
	_end_bargain()
	_drop_captive()
	if was == 0 and n > 0 and main.get("omens") == null:
		floor_n = 0
		new_trip()
		floor_n = n
	# a hunter that has shown itself comes along to the next floor of its section
	if not hunt.is_empty():
		_hide_hunter()
		if n == 0 or hunt["seen"] == 0 or _section(n) != int(hunt["sec"]):
			_drop_hunter()
	if n > 0:
		_begin(n)


func _begin(n: int) -> void:
	if not plan.has(n):
		plan[n] = _roll(n)
	var p: Dictionary = plan[n]
	if not hunt.is_empty():
		hunt["state"] = "wait"
		hunt["t"] = rng.randf_range(15.0, 25.0)
		main.hud.event("Behind you, on the stair, something else takes a step.")
	elif p["hunts"]:
		hunt = {"e": null, "state": "wait", "t": _between(data["hunter"]["first"]), "seen": 0, "phase": 0, "sec": _section(n), "home": n}
	if not p["captive"].is_empty():
		_put_captive(p["captive"])


func _omen() -> Dictionary:
	return main.omens.current() if main.get("omens") != null else {}


func _roll(n: int) -> Dictionary:
	cb.build_level(n)
	var p := {"shrine": {}, "oils": [], "hunts": false, "captive": {}, "node": Node3D.new()}
	(p["node"] as Node3D).name = "Surprises"
	cb.levels[n].add_child(p["node"])
	var taken: Array = _kept_clear(n)
	var homes: Array = crypt._homes(n)
	var at = _spot(n, taken, 1.5, 14, 999, homes, 7.0, 999.0, true, true)
	if at != null:
		taken.append([at, 6.0])
		p["shrine"] = _build_shrine(p["node"], at, n)
		_maps.erase(n)   # ways round it from here on
	for i in int(data["oil"]["count"]):
		at = _spot(n, taken, float(data["oil"]["radius"]) * 0.75, 8, 999, homes, 4.0, 15.0, false)
		if at != null:
			taken.append([at, 24.0])
			p["oils"].append(_build_oil(p["node"], at, n))
	var om := _omen()
	var r := rng.randf()
	var ch: Dictionary = data["chance"]
	if r < float(ch["hunter"]):
		p["hunts"] = n >= int(data["hunter_from_floor"]) and not om.get("no_hunter", false)
	elif r < float(ch["hunter"]) + float(ch["prisoner"]) and not om.get("no_prisoner", false):
		p["captive"] = _roll_captive(n, taken, homes)
	return p


## Puts a prisoner or a hunter on the floor the player is on, whatever was rolled ("hunter" or
## "prisoner"). For tests.
func force(what: String) -> void:
	_drop_captive()
	_drop_hunter()
	var p: Dictionary = plan[floor_n]
	p["hunts"] = what == "hunter"
	p["captive"] = _roll_captive(floor_n, _kept_clear(floor_n), crypt._homes(floor_n)) if what == "prisoner" else {}
	_begin(floor_n)


func _clear_floor(p: Dictionary) -> void:
	if not p["shrine"].is_empty():
		var t: Vector2i = p["shrine"]["tile"]
		wd._cset(t.x, t.y, p["shrine"]["was"])
	if is_instance_valid(p["node"]):
		p["node"].queue_free()


# ---------------- places ----------------
func _section(n: int) -> int:
	return int(wd.cr["level_info"][n - 1]["section"])


func _between(r: Array) -> float:
	return rng.randf_range(float(r[0]), float(r[1]))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _me() -> Vector3:
	return Vector3(main.P.x, main.P.y, main.P.z)


func _pos(e) -> Vector3:
	return Vector3(e.x, e.y, e.z)


func _tile(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / wd.C)) - wd.CT0, int(floor(p.z / wd.C)) - wd.CZ0)


## Every tile that can be walked to from where floor n begins, without boss rooms and hidden rooms:
## how many steps away it is and the tile before it on the way.
func _reached(n: int) -> Dictionary:
	if _maps.has(n):
		return _maps[n]
	var li: Dictionary = wd.cr["level_info"][n - 1]
	var shut: Array = []
	for a in wd.cr.get("arenas", []):
		if int(a["level"]) == n:
			shut.append(Rect2i(int(a["x"]) - 1, int(a["y"]) - 1, int(a["w"]) + 2, int(a["h"]) + 3))
	for s in wd.secrets:
		if int(s["level"]) == n:
			for k in ["neck", "room"]:
				shut.append(Rect2i(int(s[k][0]), int(s[k][1]), int(s[k][2]), int(s[k][3])))
	var start := Vector2i(int(li["start"][0]), int(li["start"][1]))
	var out := {start: [0, start]}
	var queue: Array = [start]
	var i := 0
	while i < queue.size():
		var t: Vector2i = queue[i]
		i += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = t + d
			if out.has(q) or not wd.crypt_floor(q.x, q.y) or shut.any(func(r): return r.has_point(q)):
				continue
			var p: Vector3 = wd.ct(q.x, q.y)
			if not wd.walkable(p.x, p.z, 0.45):
				continue
			out[q] = [int(out[t][0]) + 1, t]
			queue.append(q)
	_maps[n] = out
	return out


## What nothing may be put on top of: [place, metres to keep away].
func _kept_clear(n: int) -> Array:
	var out: Array = [[wd.ct(float(wd.cr["level_info"][n - 1]["start"][0]), float(wd.cr["level_info"][n - 1]["start"][1])), 8.0]]
	for list in [cb.stairs, cb.chests, cb.waystones, cb.lore, cb.beacons]:
		for x in list:
			if int(x["level"]) == n:
				out.append([x["pos"], 4.0])
	for list in [cb.urns, cb.traps]:
		for x in list:
			out.append([x["pos"], 2.5])
	for s in wd.secrets:
		if int(s["level"]) == n:
			out.append([crypt.secrets._mouth(s), 5.0])
	for e in main.ents:
		if e.kind == "npc" and wd.in_crypt(e.x, e.z):
			out.append([Vector3(e.x, 0, e.z), 4.0])
	for c in wd.cr.get("camps", {}).get("list", []):   # a safe camp keeps its ground to itself
		if int(c["level"]) == n:
			out.append([wd.ct(float(c["at"][0]), float(c["at"][1])), float(c["r"]) * wd.C + 4.0])
	return out


## A place on floor n with open floor for room metres round it, lo to hi steps from the start, and the
## nearest monster's home between near and far metres off. by_wall: with rock close behind it.
## solid: what goes there blocks its tile, so it may not cut off any part of the floor.
## Asks for less when nothing fits; null if there is nowhere at all.
func _spot(n: int, taken: Array, room: float, lo: int, hi: int, homes: Array, near: float, far: float, by_wall: bool, solid := false):
	var got := _reached(n)
	var tiles: Array = got.keys().filter(func(t): return int(got[t][0]) >= lo and int(got[t][0]) <= hi)
	for ease in 3:
		for i in 400:
			if tiles.is_empty():
				return null
			var t: Vector2i = tiles[rng.randi() % tiles.size()]
			var p: Vector3 = wd.ct(t.x, t.y)
			if not wd.walkable(p.x, p.z, room) or taken.any(func(k): return _flat(k[0], p) < float(k[1])):
				continue
			var d := INF
			for h in homes:
				d = minf(d, Vector2(p.x - h.x, p.z - h.y).length())
			if ease < 2 and (d < near or d > far):
				continue
			if by_wall and ease < 1 and _wall_dir(t, 2) == Vector2i.ZERO:
				continue
			if solid and _cuts_off(n, t):
				continue
			return p
	return null


## Whether something solid on tile t would leave any other place on floor n out of reach. The tiles right
## beside it don't count: it is only too tight to stand there.
func _cuts_off(n: int, t: Vector2i) -> bool:
	var before := _reached(n)
	var was: int = wd.cmap[t.y * wd.CW + t.x]
	wd._cset(t.x, t.y, WD.RO)
	_maps.erase(n)
	var after := _reached(n)
	wd._cset(t.x, t.y, was)
	_maps[n] = before
	return before.keys().any(func(q): return not after.has(q) and maxi(absi(q.x - t.x), absi(q.y - t.y)) > 1)


## Toward the nearest rock from tile t, up to reach tiles off, or zero.
func _wall_dir(t: Vector2i, reach: int) -> Vector2i:
	for k in range(1, reach + 1):
		for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
			if not wd.crypt_floor(t.x + d.x * k, t.y + d.y * k):
				return d
	return Vector2i.ZERO


## Can someone walk straight from a to b?
func _open_line(a: Vector3, b: Vector3) -> bool:
	var n := maxi(1, int(_flat(a, b) / 0.8))
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		if not wd.walkable(p.x, p.z, 0.4):
			return false
	return true


## A spot lo to hi metres from c with a clear way to it, one behind the player if there is one.
func _around(c: Vector3, lo: float, hi: float):
	var best = null
	var back := -INF
	var reach := _reached(floor_n)
	for i in 40:
		var a := rng.randf() * TAU
		var p := c + Vector3(sin(a), 0, cos(a)) * rng.randf_range(lo, hi)
		if not reach.has(_tile(p)) or not wd.walkable(p.x, p.z, 0.6) or not _open_line(p, c):
			continue
		var b := -cos(a - main.P.face)
		if b > back:
			back = b
			best = p
	return best


# ---------------- shrines ----------------
func _build_shrine(node: Node3D, at: Vector3, n: int) -> Dictionary:
	var theme := str(wd.cr["level_info"][n - 1]["theme"])
	var d := _wall_dir(_tile(at), 3)
	var turn := atan2(-float(d.x), -float(d.y)) if d != Vector2i.ZERO else 0.0
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = turn
	node.add_child(holder)
	for q in [[SHRINE[theme], 0.0, 0.0, 1.0], ["candles_a", -1.25, 0.35, 1.2], ["candles_b", 1.25, 0.35, 1.2], ["skull", 0.55, 0.95, 1.2]]:
		_model(holder, theme, q[0], Vector3(q[1], 0, q[2]), 0.0, q[3])
	# a flame that hangs over the stone while the shrine still has something to give
	var heart := Node3D.new()
	heart.position = Vector3(0, 1.5, 0)
	holder.add_child(heart)
	for core in [false, true]:
		var k := 0.55 if core else 1.0
		cb.wb.part(heart, cb._flame_shape(core), cb._flame_shape_material(core), Vector3.ZERO, Vector3.ZERO, Vector3(k, 0.65, k), false)
		cb.wb.part(heart, cb._flame_shape(core), cb._flame_shape_material(core), Vector3.ZERO, Vector3(PI, 0.8, 0), Vector3(k, 0.3, k), false)
	var l := OmniLight3D.new()
	l.light_color = RED
	l.light_energy = 1.6
	l.omni_range = 7.0
	l.position = Vector3(0, 0.3, 0.6)
	heart.add_child(l)
	# its tile blocks the way, like a coffin's, until the trip is over
	var t := _tile(at)
	var was: int = wd.cmap[t.y * wd.CW + t.x]
	wd._cset(t.x, t.y, WD.RO)
	var pool: Array = data["shrine"]["bargains"].duplicate()
	var offers: Array = []
	for i in int(data["shrine"]["offers"]):
		offers.append(pool.pop_at(rng.randi() % pool.size()))
	return {"pos": at, "heart": heart, "tile": t, "was": was, "offers": offers, "used": false}


func _model(parent: Node3D, theme: String, nm: String, at: Vector3, ry: float, sc: float) -> void:
	var mesh: Mesh = cb.decor.mesh(nm, theme)
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation.y = ry
	mi.scale = Vector3.ONE * sc
	mi.visibility_range_end = 45.0
	parent.add_child(mi)


func _open_shrine(s: Dictionary) -> void:
	main.click_target = false
	var vb: VBoxContainer = crypt._clear_panel()
	crypt.panel.set_meta("kind", "shrine")
	main.hud.window_head(vb, "Shrine of the Hungry Dead", func(): crypt.panel.visible = false)
	var txt := "Give something up, and the shrine gives something back. The bargain holds until you leave this floor or die."
	if not bargain.is_empty():
		txt += "\n\nIt takes the place of %s." % str(bargain["name"])
	vb.add_child(main.hud._wrap(txt, 16))
	for b in s["offers"]:
		var bt := Button.new()
		bt.text = "%s\nLose %s. Gain %s." % [b["name"], cost(b), b["gain"]]
		bt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bt.custom_minimum_size = Vector2(390, 64)
		bt.pressed.connect(strike_bargain.bind(s, b))
		vb.add_child(bt)
	crypt.panel.visible = true


## What a bargain takes, in words.
func cost(b: Dictionary) -> String:
	return str(b["cost"]) if b.has("cost") else "%d%% of your maximum health" % roundi(float(b["health"]) * 100.0)


func strike_bargain(s: Dictionary, b: Dictionary) -> void:
	if s["used"] or main.P.dead or _flat(s["pos"], _me()) > NEAR + 1.5:
		return
	_end_bargain()
	s["used"] = true
	s["heart"].visible = false
	bargain = b
	crypt.panel.visible = false
	var mark := {"id": "bargain", "name": b["name"], "icon": ["", 0, b["icon"]], "dur": 1e9, "lasting": true,
		"text": "You gave up %s for %s. Holds until you leave this floor." % [cost(b), b["gain"]]}
	mark.merge(b.get("buff", {}))
	main.combat.buff(main.P, mark)
	if b.has("rescue"):   # an effect of its own, as it is gone once used
		main.combat.buff(main.P, {"id": "bargain_rescue", "name": b["name"], "icon": ["", 0, b["icon"]], "dur": 1e9, "lasting": true,
			"rescue": float(b["rescue"]), "says": b["name"], "text": "The next killing blow leaves you at %d%% health instead." % roundi(float(b["rescue"]) * 100.0)})
	main.items._refresh_stats()
	main.sfx("wraith_aggro")
	main.combat.fx(main.P, RED, 1.8)
	main.hud.banner(str(b["name"]), "The bargain is struck")
	main.hud.chat("sys", "The shrine takes its share: %s. In return, %s until you leave this floor." % [cost(b), b["gain"]])


func _end_bargain() -> void:
	if bargain.is_empty():
		return
	bargain = {}
	if main.P != null:
		main.P.buffs = main.P.buffs.filter(func(b): return not b["id"] in ["bargain", "bargain_rescue"])
		main.items._refresh_stats()


## What the bargain in force adds to one of the player's bonuses (talents.gd mod).
func mod(key: String) -> float:
	if bargain.is_empty():
		return 0.0
	return float(bargain["mods"].get(key, 0.0)) - (float(bargain["health"]) if key == "max_hp" else 0.0)


# ---------------- traps ----------------
## Takes a share of m's health for a trap, a smaller one from an elite and none from a boss. The kill
## counts as the player's when m was fighting them.
func hurt(m, share: float) -> void:
	var cmb = main.combat
	if m.dead or m.evading or m.threat.is_empty() or main.fights.owns(m):
		return
	match main.elites.rank(m):
		"boss", "object":
			return
		"elite":
			share *= float(data["traps"]["elite"])
	var a := maxi(1, roundi(m.max_hp * share))
	m.hp -= a
	m.combat_t = cmb.now
	if m.tag == "" and m.threat.keys().any(func(e): return cmb.on_side(e)):
		m.tag = "p"
	cmb.float_text(m, str(a), Color("#ffb04a"))
	main.models.hit_react(m.m)
	if m.hp <= 0.0:
		cmb.kill(m)


## The spikes or vent t are up: whatever is fighting on top of them is hurt, at most once a second.
func trap_bites(t: Dictionary) -> void:
	var p: Vector3 = t["pos"]
	for m in main.combat.mobs.duplicate():
		if absf(m.x - p.x) < 1.2 and absf(m.z - p.z) < 1.2 and crypt.clock >= float(m.ex.get("trap_t", 0.0)):
			m.ex["trap_t"] = crypt.clock + 1.0
			hurt(m, float(t["damage"]) * float(data["traps"]["mult"]))


func _build_oil(node: Node3D, at: Vector3, n: int) -> Dictionary:
	var r := float(data["oil"]["radius"])
	# an uneven brown pool, its skin rippled so that it catches the light, amber where it thins out
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var turn := rng.randf() * TAU
	var rings := [[0.0, Color(0.15, 0.085, 0.028, 0.94)], [0.3, Color(0.16, 0.09, 0.03, 0.94)], [0.55, Color(0.19, 0.11, 0.036, 0.92)],
		[0.78, Color(0.27, 0.155, 0.05, 0.88)], [0.92, Color(0.44, 0.27, 0.09, 0.8)], [1.0, Color(0.4, 0.24, 0.08, 0.0)]]
	for q in rings:
		for k in 33:
			var a := TAU * (k % 32) / 32.0
			var d: float = r * float(q[0]) * (0.9 + 0.08 * sin(a * 3.0 + turn) + 0.05 * sin(a * 7.0 + turn * 2.0))
			st.set_normal(Vector3(sin(a * 5.0 + float(q[0]) * 23.0) * 0.16, 1.0, cos(a * 4.0 + float(q[0]) * 31.0) * 0.16).normalized())
			st.set_color(q[1])
			st.add_vertex(Vector3(sin(a) * d, 0, cos(a) * d))
	for i in rings.size() - 1:
		for k in 32:
			var a := i * 33 + k
			for v in [a, a + 34, a + 1, a, a + 33, a + 34]:
				st.add_index(v)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.2
	m.metallic_specular = 1.0
	var holder := Node3D.new()
	holder.position = at
	node.add_child(holder)
	var pool: MeshInstance3D = cb.wb.part(holder, st.commit(), m, Vector3(0, 0.05, 0), Vector3.ZERO, Vector3.ONE, false)
	var theme := str(wd.cr["level_info"][n - 1]["theme"])
	_model(holder, theme, "barrel_broken", Vector3(sin(turn), 0, cos(turn)) * (r * 0.95), turn, 0.9)
	return {"pos": at, "pool": pool, "mat": m, "state": "ready", "t": 0.0, "tick": 0.0}


## The oil the player could set alight from here: the pool with most monsters in it, then the nearest.
func oil_in_reach():
	var best = null
	var top := -INF
	for o in plan.get(floor_n, {}).get("oils", []):
		var d := _flat(o["pos"], _me())
		if o["state"] != "ready" or d > float(data["oil"]["reach"]) or not _open_line(_me(), o["pos"]):
			continue
		var v := _in_oil(o).size() * 100.0 - d
		if v > top:
			top = v
			best = o
	return best


func _in_oil(o: Dictionary) -> Array:
	return main.combat.mobs.filter(func(m): return not m.dead and not m.threat.is_empty() and _flat(o["pos"], _pos(m)) < float(data["oil"]["radius"]) + 0.2)


func light_oil(o: Dictionary) -> void:
	var c: Dictionary = data["oil"]
	if _flat(o["pos"], _me()) < float(c["radius"]):
		main.hud.error("You are standing in the oil")
		return
	o["state"] = "burning"
	o["t"] = float(c["burn"])
	main.sfx("fire_burst")
	main.combat.spells._flame_field(o["pos"], float(c["radius"]), 26, float(c["burn"]) + 0.8, 0.5)
	main.combat.spells._light(o["pos"], Color("#ff8a3a"), 3.0, 11.0, float(c["burn"]))


func _burn(o: Dictionary, dt: float) -> void:
	var c: Dictionary = data["oil"]
	o["t"] -= dt
	o["tick"] -= dt
	if o["tick"] <= 0.0:
		o["tick"] = float(c["tick"])
		for m in _in_oil(o):
			hurt(m, float(c["monster"]))
		var P = main.P
		if not P.dead and not main.god_mode and _flat(o["pos"], _me()) < float(c["radius"]):
			var a := roundi(P.max_hp * float(c["player"]))
			P.hp -= a
			main.combat.hurt_log.note(null, a, {"move": "Burning Oil", "pool": true})
			main.combat.took(a)
			main.sfx_own("hurt")
			if P.hp <= 0.0:
				main.talents.casters.rescue(P)
			if P.hp <= 0.0:
				main.combat.kill(P)
	if o["t"] <= 0.0:
		o["state"] = "spent"
		o["mat"].albedo_color = Color(0.12, 0.12, 0.13, 0.6)     # soot
		o["mat"].roughness = 1.0
		o["mat"].metallic_specular = 0.1


# ---------------- the hunter ----------------
func _make_hunter(at: Vector3) -> void:
	var c: Dictionary = data["hunter"]["sections"][int(hunt["sec"]) - 1]
	var lvr: Array = wd.cr["level_info"][floor_n - 1]["mob_levels"]
	var top := int(lvr[1])
	var e = main.combat.spawn_mob(str(c["type"]), [at.x / wd.C - 0.5, at.z / wd.C - 0.5, top, top], c["over"])
	e.ex["add"] = true           # it is not replaced when it dies
	e.ex["no_omen"] = true
	e.ex["luck"] = float(data["hunter"]["luck"])
	crypt._floor_toughness(e)
	main.elites.promote(e, [str(c["power"])])
	e.dmg *= float(data["hunter"]["dmg"])
	e.ex["base_dmg"] = e.dmg
	e.name = str(c["over"]["name"])
	e.label.set_meta("full", "%s\nLevel %d Elite" % [e.name, e.lv])
	e.label.text = e.name
	hunt["e"] = e
	_hide_hunter()


## Out of the world: not drawn, not to be found by any other creature or the player.
func _hide_hunter() -> void:
	var e = hunt.get("e")
	if e == null or e.dead:
		return
	main.combat.mobs.erase(e)
	main.ents.erase(e)
	main.ents_changed = true
	e.m["root"].visible = false
	e.m["root"].process_mode = Node.PROCESS_MODE_DISABLED
	e.threat.clear()
	e.buffs = []
	e.evading = false
	e.chase_stuck = 0.0
	if e.ex.has("mv_cur"):
		main.combat._move_end(e)
	var P = main.P
	if P != null:
		for k in ["target", "auto", "charging"]:
			if P.get(k) == e:
				P.set(k, null)
		if main.approach == e:
			main.approach = null


func _show_hunter(at: Vector3) -> void:
	var e = hunt["e"]
	e.x = at.x
	e.z = at.z
	e.hx = at.x
	e.hz = at.z
	e.y = wd.floor_y(at.x, at.z)
	e.has_target = false
	e.moving = false
	e.face = atan2(main.P.x - at.x, main.P.z - at.z)
	e.m.erase("was_at")
	main.ents.append(e)
	main.ents_changed = true
	e.m["root"].visible = true
	e.m["root"].process_mode = Node.PROCESS_MODE_INHERIT


func _drop_hunter() -> void:
	var e = hunt.get("e")
	if e != null and not e.dead:
		_hide_hunter()
		e.m["root"].queue_free()
	hunt = {}


func _by_fire(p: Vector3) -> bool:
	if not wd.camp_at(p.x, p.z).is_empty():   # a safe camp's fire keeps it off too
		return true
	for b in cb.beacons:
		if int(b["level"]) == floor_n and b["lit"] and _flat(b["pos"], p) < float(data["hunter"]["light"]["radius"]):
			return true
	return false


func _stalk(dt: float) -> void:
	var c: Dictionary = data["hunter"]
	var P = main.P
	var e = hunt["e"]
	if e != null and e.dead:
		main.hud.banner("The hunter is dead", "")
		main.hud.chat("sys", "%s will not follow anyone again." % e.name)
		plan[int(hunt["home"])]["hunts"] = false
		hunt = {}
		return
	var state: String = hunt["state"]
	if state == "strike":
		_strike(dt)
		return
	hunt["t"] -= dt
	if state == "glimpse":
		# seen for a moment at the edge of the light
		if not e.threat.is_empty():
			_attack()
		elif hunt["t"] <= 0.0 or _flat(_pos(e), _me()) < 8.0:
			main.combat.strikes._dust(_pos(e), 1.0, 14)
			_hide_hunter()
			hunt["state"] = "wait"
			hunt["t"] = _between(c["glimpse_gap"])
		return
	if hunt["t"] > 0.0 or main.fights.busy():
		return
	if hunt["seen"] < int(c["glimpses"]) + int(hunt["phase"]):
		var at = _around(_me(), 12.0, 17.0)
		if at == null:
			hunt["t"] = 2.0
			return
		if e == null:
			_make_hunter(at)
			main.hud.event("Something is following you.")
			main.sfx("crypt_whisper")
		hunt["seen"] += 1
		_show_hunter(at)
		hunt["e"].label.layers = 0        # no name over it until it strikes
		hunt["state"] = "glimpse"
		hunt["t"] = float(c["glimpse_secs"])
		return
	# it comes when the player is not already fighting and not by a fire, but it won't wait for ever
	var held: float = -float(hunt["t"])
	if _by_fire(_me()):
		if not hunt.get("told", false):
			hunt["told"] = true
			if wd.camp_at(_me().x, _me().z).is_empty():
				main.hud.event("It waits past the edge of the firelight. It will not come near a burning brazier.")
			else:
				main.hud.event("It waits past the edge of the camp's firelight. It will not come in among the goblins.")
		return
	if main.combat.in_combat() and held < float(c["patience"]):
		return
	var from = _around(_me(), float(c["from"][0]), float(c["from"][1]))
	if from != null:
		_show_hunter(from)
		_attack()


func _attack() -> void:
	var e = hunt["e"]
	e.label.layers = 1
	hunt["state"] = "strike"
	hunt["fire"] = false
	if not main.combat.mobs.has(e):
		main.combat.mobs.append(e)
	e.neutral = false
	main.combat.add_threat(e, main.P, 5.0)
	main.sfx(str(data["hunter"]["sections"][int(hunt["sec"]) - 1]["sound"]))
	main.hud.banner(e.name, "The hunter strikes" if hunt["phase"] == 0 else "The hunter returns")


func _strike(_dt: float) -> void:
	var e = hunt["e"]
	var c: Dictionary = data["hunter"]
	# it goes where it likes: no home to be called back to
	e.hx = e.x
	e.hz = e.z
	var gates: Array = c["withdraws_at"]
	var gate: float = float(gates[hunt["phase"]]) if hunt["phase"] < gates.size() else 0.0
	if e.hp <= e.max_hp * gate:
		hunt["phase"] += 1
		_withdraw("%s breaks off and melts into the dark. It isn't finished with you." % e.name)
		return
	if e.evading or e.chase_stuck > 2.5 or e.threat.is_empty() or main.fights.busy() or _flat(_pos(e), _me()) > 38.0:
		_withdraw("%s falls back into the dark." % e.name)
		return
	var lit := _by_fire(_pos(e))
	if lit:
		var li: Dictionary = c["light"]
		main.combat.buff(e, {"id": "firelight", "name": "Shrinking from the fire", "icon": ["", 0, "scorch"], "dur": 0.6, "slow": float(li["slow"]), "dr": -float(li["more"]),
			"text": "Takes %d%% more damage near a lit brazier." % roundi(float(li["more"]) * 100.0)})
		if not hunt["fire"]:
			hunt["fire"] = true
			main.hud.event("%s shrinks from the brazier's light." % e.name)


func _withdraw(txt: String) -> void:
	var e = hunt["e"]
	main.combat.strikes._dust(_pos(e), 2.0, 26)
	main.sfx("gust")
	_hide_hunter()
	hunt["state"] = "wait"
	hunt["t"] = _between(data["hunter"]["again"])
	hunt["told"] = false
	main.hud.event(txt)


# ---------------- the prisoner ----------------
func _roll_captive(n: int, taken: Array, homes: Array) -> Dictionary:
	var c: Dictionary = data["prisoner"]
	var at = _spot(n, taken, 1.2, int(c["far"][0]), int(c["far"][1]), homes, 5.0, 999.0, true)
	if at == null:
		return {}
	return {"at": at, "who": _pick_captive(), "done": false, "tries": 0}


## Anyone who hasn't been led out already; once they all have, somebody passing through.
func _pick_captive() -> Dictionary:
	var c: Dictionary = data["prisoner"]
	var left: Array = c["people"].filter(func(w): return not crypt.deep["rescued"].has(w["name"]))
	if left.is_empty():
		left = c["others"]
	return left[rng.randi() % left.size()]


func _look_of(who: Dictionary) -> Dictionary:
	return {"uniform": who["uniform"], "skin": who["skin"], "hair": who["hair"], "female": who["female"], "long": who["female"], "role": "villager"}


## Puts everyone who has been led out where they live now, in the fort.
func settle() -> void:
	for w: Dictionary in data["prisoner"]["people"]:
		var id := "rescued_" + str(w["name"]).to_lower()
		if not crypt.deep["rescued"].has(w["name"]) or main.ents.any(func(o): return o.npc_id == id):
			continue
		var h: Dictionary = w["home"]
		var at: Vector3 = wd.tw(float(h["x"]), float(h["y"]))
		var e = main._make_npc(str(w["name"]), str(h["title"]), _look_of(w), h["lines"], at.x, at.z)
		e.npc_id = id
		e.home_face = deg_to_rad(float(h["face"]))
		e.face = e.home_face
		main._add_ent(e)
		main.ents_changed = true


func _put_captive(p: Dictionary) -> void:
	if p["done"]:
		return
	if crypt.deep["rescued"].has(p["who"]["name"]):
		p["who"] = _pick_captive()    # led out of another floor on this same trip
	var who: Dictionary = p["who"]
	var e = main._make_npc(str(who["name"]), str(who["title"]), _look_of(who), [], p["at"].x, p["at"].z)
	e.kind = "adv"               # monsters can hurt it, and it is on the player's side
	e.lv = main.P.lv
	e.label.modulate = Color("#9fd8ff")
	main._add_ent(e)
	var node := Node3D.new()
	node.position = p["at"]
	plan[floor_n]["node"].add_child(node)
	var theme := str(wd.cr["level_info"][floor_n - 1]["theme"])
	_model(node, theme, "ball_chain", Vector3(0.55, 0, 0.35), 0.6, 1.0)
	_model(node, theme, "straw_a", Vector3(-0.2, 0, -0.1), 0.0, 1.1)
	escort = {"e": e, "p": p, "who": who, "state": "bound", "trail": [], "waves": [], "irons": node, "call": 0.0, "t": 0.0}
	_restat_captive()
	main.hud.event("Somewhere on this floor, a living voice is calling for help.")


func _restat_captive() -> void:
	var e = escort["e"]
	e.max_hp = roundf(main.P.max_hp * float(data["prisoner"]["health"]))
	e.hp = e.max_hp
	e.armor = main.P.armor * float(data["prisoner"]["armor"])


func _drop_captive() -> void:
	if escort.is_empty():
		return
	var e = escort["e"]
	if escort["state"] != "saved":      # their thanks can be read after they have gone up the stair
		main.hud.speech.hush()
	for m in main.combat.mobs:
		m.threat.erase(e)
	main.ents.erase(e)
	main.ents_changed = true
	if main.P != null and main.P.target == e:
		main.P.target = null
	e.dead = true
	e.m["root"].queue_free()
	if is_instance_valid(escort["irons"]):
		escort["irons"].queue_free()
	escort = {}


func free_captive() -> void:
	main.click_target = false
	escort["state"] = "led"
	escort["p"]["tries"] += 1
	_restat_captive()
	var e = escort["e"]
	# the way back, and where the dead lie in wait along it
	var way: Array = []
	var got := _reached(floor_n)
	var t := _tile(_pos(e))
	while got.has(t) and int(got[t][0]) > 0:
		way.append(wd.ct(t.x, t.y))
		t = got[t][1]
	escort["way"] = way
	escort["waves"] = data["prisoner"]["ambush_at"].map(func(k): return way[int(float(k) * (way.size() - 1))]) if not way.is_empty() else []
	escort["wave"] = 0
	escort["scared"] = false
	# the same places as steps left to the stair, so that going round by another hall doesn't dodge them
	escort["steps"] = data["prisoner"]["ambush_at"].map(func(k): return int((1.0 - float(k)) * way.size()))
	main.sfx("trap_set")
	_say(str(escort["who"]["freed"]))
	main.hud.banner("%s is free" % e.name, "Lead them back to where this floor begins")
	main.hud.chat("sys", "Lead %s back to the stair you came down by. Keep the dead off them." % e.name)


func _say(txt: String) -> void:
	var e = escort["e"]
	main.hud.chat("say", "%s says: %s" % [e.name, txt])
	main.hud.speech.say(e.name, txt)
	e.say_t = 5.0


func _exit() -> Vector3:
	var s: Array = wd.cr["level_info"][floor_n - 1]["start"]
	return wd.ct(float(s[0]), float(s[1]))


func _lead(dt: float) -> void:
	var e = escort["e"]
	var P = main.P
	var cmb = main.combat
	if e.say_t > 0.0:
		e.say_t -= dt
	escort["t"] += dt
	if e.dead:
		_place_captive(dt)
		if escort["state"] != "lost":
			escort["state"] = "lost"
			escort["t"] = 0.0
			escort["p"]["done"] = true
			main.hud.banner("%s is dead" % e.name, "")
			main.hud.speech.hush()
		elif escort["t"] > 20.0:
			_drop_captive()
		return
	cmb._tick_buffs(e, dt)
	e.moving = false
	var d := _flat(_pos(e), _me())
	if escort["state"] == "bound":
		escort["call"] -= dt
		if d < 26.0 and d > 4.0 and escort["call"] <= 0.0:
			escort["call"] = 14.0
			_say(str(escort["who"]["call"]))
		if d < 10.0:
			e.face = lerp_angle(e.face, atan2(P.x - e.x, P.z - e.z), minf(1.0, dt * 4.0))
	elif escort["state"] == "led":
		_follow(e, d, dt)
		if cmb.now - e.combat_t > 5.0:
			e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.03 * dt)
		var k: int = escort["wave"]
		if k < escort["waves"].size() and not escort["scared"] and _steps_left(e) <= int(escort["steps"][k]):
			escort["wave"] = k + 1
			_ambush(k)
		if _flat(_exit(), _pos(e)) < 5.0 and not cmb.in_combat():
			_delivered()
	elif escort["state"] == "saved" and escort["t"] > 3.0:
		# they have said their thanks, and go up the stair
		var out := _exit()
		if main._move_toward(e, out.x, out.z, float(data["prisoner"]["speed"]) * 0.6, dt) or _flat(out, _pos(e)) < 0.8 or escort["t"] > 9.0:
			_drop_captive()
			return
	_place_captive(dt)


func _place_captive(dt: float) -> void:
	var e = escort["e"]
	e.y = wd.floor_y(e.x, e.z)
	main._place(e, dt, e.cur_speed / 7.5 if e.moving else 0.0)
	if e.dead:
		e.m["root"].rotation.x = lerpf(e.m["root"].rotation.x, -1.45, minf(1.0, dt * 6.0))
	e.label.visible = not e.dead and _flat(_pos(e), _me()) < 30.0


## How many tiles the prisoner still has to walk to the stair.
func _steps_left(e) -> int:
	var got := _reached(floor_n)
	var t := _tile(_pos(e))
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if got.has(t + d):
			return int(got[t + d][0])
	return 9999


## Whether something awake is close enough to the prisoner to keep them from walking on.
func _hemmed_in(e) -> bool:
	var r := float(data["prisoner"]["fear"])
	return main.combat.mobs.any(func(m): return not m.dead and (m.threat.has(main.P) or m.threat.has(e)) and _flat(_pos(m), _pos(e)) < r)


## Walks in the player's own footsteps, so no corner or pillar can hold it up. Stands still when the
## player is close or has run too far ahead, and won't take a step while the dead are at them: the way
## out has to be fought for, not run (Nick, Dec 24).
func _follow(e, d: float, dt: float) -> void:
	var trail: Array = escort["trail"]
	if trail.is_empty() or _flat(trail[-1], _me()) > 1.5:
		trail.append(_me())
	var scared := _hemmed_in(e)
	if scared and not escort["scared"]:
		_say("They're here! I'm not moving till they're dead!")
	escort["scared"] = scared
	if scared:
		return
	escort["call"] -= dt
	if d > float(data["prisoner"]["leash"]):
		if escort["call"] <= 0.0:
			escort["call"] = 8.0
			_say("Wait! Don't leave me here!")
		return
	if d < 3.0:
		trail.clear()
		return
	if _open_line(_pos(e), _me()):
		trail.clear()
		trail.append(_me())
	if main._move_toward(e, trail[0].x, trail[0].z, float(data["prisoner"]["speed"]) * main.combat.speed_mult(e), dt) or _flat(trail[0], _pos(e)) < 0.8:
		trail.pop_front()


func _ambush(k: int) -> void:
	var e = escort["e"]
	var kinds: Array = []
	for t in wd.cr["spawns"]:
		var td: Dictionary = main.combat.ed["types"][t]
		if td.get("boss", false) or td.get("rare", false):
			continue
		if wd.cr["spawns"][t].any(func(p): return wd.crypt_level(float(p[0])) == floor_n):
			kinds.append(t)
	var lvr: Array = wd.cr["level_info"][floor_n - 1]["mob_levels"]
	for i in int(data["prisoner"]["ambush_size"][_section(floor_n) - 1][k]):
		var at = _around(_pos(e), 8.0, 12.0)
		if at == null:
			at = _around(_pos(e), 2.0, 8.0)
		if at == null:
			at = escort["waves"][k]       # a tight corner: up from the floor right there
		if kinds.is_empty():
			return
		var m = main.combat.spawn_mob(kinds[rng.randi() % kinds.size()], [at.x / wd.C - 0.5, at.z / wd.C - 0.5, int(lvr[0]), int(lvr[1])])
		m.ex["add"] = true
		m.ex["no_xp"] = escort["p"]["tries"] > 1     # no living to be made from trying again and again
		m.neutral = false
		crypt._floor_toughness(m)
		main.combat.add_threat(m, main.P, 1.0)
		if i == 0:
			# the first goes for the prisoner until the player has hit it a few times
			main.combat.add_threat(m, e, main.P.max_hp * float(data["prisoner"]["hate"]))
		main.combat.fx(m, RED, 1.6)
	main.sfx("aggro")
	main.hud.banner("Ambush", "Protect %s" % e.name)


func _delivered() -> void:
	var e = escort["e"]
	var P = main.P
	var cmb = main.combat
	escort["state"] = "saved"
	escort["t"] = 0.0
	escort["p"]["done"] = true
	if escort["who"].has("home"):
		crypt.deep["rescued"].append(escort["who"]["name"])
		settle()
		crypt._save_deep()
	for m in cmb.mobs:
		m.threat.erase(e)
	_say(str(escort["who"]["thanks"]))
	main.sfx("quest_done")
	main.hud.banner("%s is safe" % e.name, "")
	var worth := float(data["prisoner"]["kills_worth"])
	var lvr: Array = wd.cr["level_info"][floor_n - 1]["mob_levels"]
	var lv: float = (cmb.power(float(lvr[0])) + cmb.power(float(lvr[1]))) * 0.5
	var pay := roundi((2.0 + lv) * worth)
	pay = main.backgrounds.coins(pay)
	main.items.money += pay
	main.items._changed()
	main.hud.chat("loot", "%s gives you %s." % [e.name, main.items.money_text(pay)])
	var xp := roundi((cmb.rf("xp_base", 14) + lv * cmb.rf("xp_per_level", 7)) * worth * cmb.section_xp(P.x, P.z))
	if xp > 0 and P.lv < cmb.max_level():
		P.xp += xp
		cmb.float_text(P, "+%d XP" % xp, Color("#c9a7ff"))
		main.hud.chat("xp", "You led %s to safety. +%d experience." % [e.name, xp])
		cmb.level_check()


# ---------------- every frame, keys and clicks ----------------
func tick(dt: float) -> void:
	if floor_n == 0:
		return
	if main.P.dead:
		_end_bargain()
		if hunt.get("state", "") in ["strike", "glimpse"]:
			_withdraw("%s has what it came for, for now." % hunt["e"].name)
		if escort.get("state", "") == "led":
			# back in irons, to be tried for again
			var p: Dictionary = escort["p"]
			_drop_captive()
			_put_captive(p)
		return
	for o in plan[floor_n]["oils"]:
		if o["state"] == "burning":
			_burn(o, dt)
	var s: Dictionary = plan[floor_n]["shrine"]
	if not s.is_empty() and not s["used"]:
		s["heart"].position.y = 1.5 + 0.06 * sin(crypt.clock * 1.7)
		s["heart"].rotation.y = crypt.clock
	if crypt.panel != null and crypt.panel.visible and crypt.panel.get_meta("kind", "") == "shrine" and (s.is_empty() or _flat(s["pos"], _me()) > NEAR + 1.0):
		crypt.panel.visible = false
	if not hunt.is_empty():
		_stalk(dt)
	if not escort.is_empty():
		_lead(dt)
	if pending != null and _flat(pending, _me()) < NEAR - 0.3:
		pending = null
		use()


## A shrine or a bound prisoner beside the player: "shrine", "captive" or "".
func _beside() -> String:
	var s: Dictionary = plan.get(floor_n, {}).get("shrine", {})
	if not s.is_empty() and not s["used"] and _flat(s["pos"], _me()) < NEAR:
		return "shrine"
	if escort.get("state", "") == "bound" and _flat(_pos(escort["e"]), _me()) < NEAR:
		return "captive"
	return ""


## The "interact" key beside a shrine or a prisoner. True if there was one.
func use() -> bool:
	pending = null
	match _beside():
		"shrine":
			_open_shrine(plan[floor_n]["shrine"])
			return true
		"captive":
			if main.combat.in_combat():
				main.hud.error("Not while you are fighting")
			else:
				free_captive()
			return true
	return false


## The "interact" key with oil in reach. busy: only if a monster stands in it.
func use_oil(busy: bool) -> bool:
	var o = oil_in_reach()
	if o == null or (busy and _in_oil(o).is_empty()):
		return false
	light_oil(o)
	return true


## A click on a shrine or a bound prisoner: use it, or walk over to it first.
func click(mp: Vector2, cam: Camera3D) -> bool:
	pending = null
	var spots: Array = []
	var s: Dictionary = plan.get(floor_n, {}).get("shrine", {})
	if not s.is_empty() and not s["used"]:
		spots.append(s["pos"])
	if escort.get("state", "") == "bound":
		spots.append(_pos(escort["e"]))
	for at in spots:
		var p: Vector3 = at + Vector3(0, 1.0, 0)
		if cam.is_position_behind(p) or p.distance_to(cam.position) > 40.0 or cam.unproject_position(p).distance_to(mp) > 60.0:
			continue
		if _flat(at, _me()) >= NEAR or not use():
			pending = at
			main.approach = null
			main.ctx = at.x
			main.ctz = at.z
			main.click_target = true
		return true
	return false


func hud_text() -> String:
	var t := ""
	if escort.get("state", "") == "led":
		var e = escort["e"]
		t += "\nLead %s back to the stair you came down by    Health %d%%" % [e.name, ceili(e.hp / e.max_hp * 100.0)]
	match _beside():
		"shrine":
			t += main.keys.fill("\n[{interact}] Bargain with the shrine")
		"captive":
			t += main.keys.fill("\n[{interact}] Free ") + str(escort["e"].name)
		_:
			var o = oil_in_reach()
			if o != null and crypt._cold_brazier() == null:
				var n := _in_oil(o).size()
				if n > 0:
					t += main.keys.fill("\n[{interact}] Set fire to the oil now! (%d %s in it)" % [n, "monster" if n == 1 else "monsters"])
				else:
					t += main.keys.fill("\nLamp oil: lure monsters into it, then [{interact}] to set it alight")
	return t
