## What waits in the hidden rooms that are more than a chest (data/secrets.json "kind"):
##   puzzle  four candle stands that flare one after another, to be lit in the same order;
##   vault   a gate that drops and spikes that sweep the floor until the lock gives way;
##   ghost   somebody who never left, and lets go of the chest for money or for two pieces of gear.
## crypt_secrets.gd owns the rooms and their walls. It calls begin() when the player uses what is in
## reach, and tick() every frame for an open room whose chest is still sealed. Whatever happens here ends
## in secrets.unseal(). The numbers and the ghosts' words are in secrets.json.
## What is made during play goes under main.world_root, so that quitting to the title takes it along.
extends RefCounted

const Comfort = preload("res://scripts/comfort.gd")
const PALE := Color("#a9c4ff")
const FLAME := Color("#ffb45a")
const DANGER := Color("#ff4a30")
const STANDS := [-3.3, -1.1, 1.1, 3.3]   # where the candle stands are, to the right of the chest (m)
const STAND_OUT := 3.0                    # and how far in front of it
const TOUCH := 1.9                        # how near the player must be to light one
const FLARE := 0.62                       # seconds a flame shows the way, and the dark after it
const DARK := 0.28
const PATIENCE := 12.0                    # seconds without a flame lit until they show the order again
const GHOST_NEAR := 3.4

static var _ghost_m: ShaderMaterial

var secrets                 # crypt_secrets.gd
var main
var wd
var data := {}
var games := {}             # puzzle id -> {"order", "mode": "wait" | "show" | "play" | "out", "t", "at"}
var runs := {}              # vault id -> {"t", "beat", "up", "tiles", "spikes", "discs", "gate", "hit"}
var ghosts := {}            # ghost id -> {"m", "root", "t", "fade"}


func setup(secrets_ref) -> void:
	secrets = secrets_ref
	main = secrets.main
	wd = secrets.wd
	data = wd.load_json("res://data/secrets.json")
	# a puzzle's chest is its section's treasure chest with more in it
	var loot: Dictionary = main.items.data["loot"]
	for n in range(1, 6):
		var t: Dictionary = loot["secret_%d" % n].duplicate(true)
		t["varied"]["count"] = int(data["puzzle"]["pieces"])
		loot["puzzle_%d" % n] = t


func _section(s: Dictionary) -> int:
	return int(wd.cr["level_info"][int(s["level"]) - 1]["section"])


func _out(s: Dictionary) -> Vector3:
	return Vector3(-float(s["dir"][0]), 0, -float(s["dir"][1]))


func _tile() -> Vector2i:
	return Vector2i(int(floor(main.P.x / wd.C)) - wd.CT0, int(floor(main.P.z / wd.C)) - wd.CZ0)


func _inside(s: Dictionary) -> bool:
	var r: Array = s["room"]
	return Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])).has_point(_tile())


## Takes a share of the player's health. least: what it always leaves them.
func _hurt(share: float, move: String, tip: String, least: float) -> void:
	var P = main.P
	if P.dead or main.god_mode:
		return
	var a := mini(roundi(P.max_hp * share), maxi(0, int(P.hp - least)))
	if a <= 0:
		return
	P.hp -= a
	main.combat.hurt_log.note(null, a, {"move": move, "tip": tip})
	main.combat.float_text(P, str(a), Color("#ff5a4a"))
	main.sfx_own("hurt")
	if P.hp <= 0.0:
		main.combat.kill(P)


# ---------------- for crypt_secrets.gd ----------------
## What the player can do here from where they stand, for the prompt, or "".
func prompt(s: Dictionary) -> String:
	match str(s["kind"]):
		"puzzle":
			var g: Dictionary = games.get(str(s["id"]), {})
			return "Light this candle" if g.get("mode", "") == "play" and _stand_near(s) >= 0 else ""
		"vault":
			return "Open the chest" if not runs.has(str(s["id"])) and secrets._away(secrets._chest(s)) < secrets.REACH else ""
		"ghost":
			return "Speak to the ghost" if secrets._away(secrets._chest(s)) < GHOST_NEAR else ""
	return ""


func begin(s: Dictionary) -> void:
	main.click_target = false
	match str(s["kind"]):
		"puzzle":
			_light(s, _stand_near(s))
		"vault":
			_spring(s)
		"ghost":
			_offer(s)


## Where a click on this room's sealed thing should land: [place, ...].
func marks(s: Dictionary) -> Array:
	if str(s["kind"]) == "puzzle":
		return STANDS.map(func(x): return stand_at(s, x) + Vector3(0, 1.2, 0))
	return [secrets._chest(s) + Vector3(0, 0.4 if str(s["kind"]) == "vault" else 1.0, 0)]


## Every frame while the room is open. sealed: its chest hasn't been won yet.
func tick(s: Dictionary, h: Dictionary, sealed: bool, dt: float) -> void:
	match str(s["kind"]):
		"puzzle":
			if sealed:
				_play(s, dt)
			_show_flames(s, h, sealed)
		"vault":
			if runs.has(str(s["id"])):
				_sweep(s, dt)
		"ghost":
			_haunt(s, sealed, dt)


## Everything back as it was: a game has been loaded.
func reset() -> void:
	games = {}
	for id in runs.keys():
		_end_run(secrets.by_id(id))
	for g in ghosts.values():
		if is_instance_valid(g["root"]):
			g["root"].queue_free()
	ghosts = {}


# ---------------- building ----------------
## The things of this room, besides what crypt_secrets.gd puts into every one. node: turned so that +z is
## toward the door, and x to its right.
static func furnish(builder, s: Dictionary, node: Node3D) -> void:
	if str(s["kind"]) != "puzzle":
		return
	for i in STANDS.size():
		var stand: Mesh = builder.decor.mesh("candelabra", builder.theme)
		var top := 1.45
		var holder := Node3D.new()
		holder.name = "stand_%d" % i
		holder.position = Vector3(STANDS[i], 0, STAND_OUT)
		node.add_child(holder)
		if stand != null:
			var mi := MeshInstance3D.new()
			mi.mesh = stand
			holder.add_child(mi)
			top = stand.get_aabb().end.y
		var fire := Node3D.new()
		fire.name = "fire"
		fire.position.y = top - 0.05
		fire.visible = false
		holder.add_child(fire)
		for core in [false, true]:
			var k := 0.4 if core else 0.8
			builder.wb.part(fire, builder._flame_shape(core), builder._flame_shape_material(core), Vector3.ZERO, Vector3.ZERO, Vector3(k, 0.32 if core else 0.48, k), false)
		var l := OmniLight3D.new()
		l.light_color = FLAME
		l.light_energy = 1.8
		l.omni_range = 4.0
		l.position = Vector3(0, 0.35, 0.3)
		fire.add_child(l)


# ---------------- the candles ----------------
func stand_at(s: Dictionary, x: float) -> Vector3:
	var out := _out(s)
	return secrets._chest(s) + out * STAND_OUT + Vector3(out.z, 0, -out.x) * x


## The stand the player is beside, or -1.
func _stand_near(s: Dictionary) -> int:
	var best := -1
	var bd := TOUCH
	for i in STANDS.size():
		var d: float = secrets._away(stand_at(s, STANDS[i]))
		if d < bd:
			bd = d
			best = i
	return best


func _new_order(s: Dictionary) -> Array:
	var out: Array = []
	for i in int(data["puzzle"]["flames"][_section(s) - 1]):
		var k := randi() % STANDS.size()
		while not out.is_empty() and k == out[-1]:
			k = randi() % STANDS.size()
		out.append(k)
	return out


func _play(s: Dictionary, dt: float) -> void:
	var id := str(s["id"])
	if not games.has(id):
		games[id] = {"order": _new_order(s), "mode": "wait", "t": 0.0, "at": 0, "told": false}
	var g: Dictionary = games[id]
	if not _inside(s):
		g.merge({"mode": "wait", "t": 0.0, "at": 0}, true)
		return
	g["t"] += dt
	match g["mode"]:
		"wait":
			if g["t"] > 1.0:
				g.merge({"mode": "show", "t": 0.0, "at": 0}, true)
				if not g["told"]:
					g["told"] = true
					main.hud.event("The candles light by themselves, one after another. Watch the order.")
		"show":
			if g["t"] >= g["order"].size() * (FLARE + DARK):
				g.merge({"mode": "play", "t": 0.0, "at": 0}, true)
				main.hud.event("Now light them in the same order.")
			else:
				var n := int(g["t"] / (FLARE + DARK))
				if n != int(g.get("heard", -1)):
					g["heard"] = n
					main.sfx("brazier", 0.45)
		"play":
			if g["t"] > PATIENCE:
				g.merge({"mode": "wait", "t": 0.0, "at": 0}, true)
		"out":
			if g["t"] > 1.6:
				g.merge({"mode": "show", "t": 0.0, "at": 0}, true)
	if g["mode"] != "show":
		g["heard"] = -1


func _light(s: Dictionary, i: int) -> void:
	var g: Dictionary = games.get(str(s["id"]), {})
	if i < 0 or g.get("mode", "") != "play":
		return
	if i != int(g["order"][g["at"]]):
		g.merge({"order": _new_order(s), "mode": "out", "t": 0.0, "at": 0}, true)
		main.sfx("gust")
		main.hud.event("A cold breath puts out every flame, and the order changes.")
		_hurt(float(data["puzzle"]["hurt"]), "Grave Cold", "Light the candles in the order they show you.", 1.0)
		return
	g["last"] = i
	g["t"] = 0.0
	g["at"] = int(g["at"]) + 1
	main.sfx("brazier", 0.7)
	if int(g["at"]) >= g["order"].size():
		games.erase(str(s["id"]))
		secrets.unseal(s, "The candles burn", "The chest is yours", "The last flame catches, and the lock on the chest falls open.")


## Which flames burn now: the one that shows the way, the one lit last, or all once it is done.
func _show_flames(s: Dictionary, h: Dictionary, sealed: bool) -> void:
	var g: Dictionary = games.get(str(s["id"]), {})
	var one := -1
	if g.get("mode", "") == "show" and fmod(g["t"], FLARE + DARK) < FLARE:
		one = int(g["order"][mini(int(g["t"] / (FLARE + DARK)), g["order"].size() - 1)])
	elif g.get("mode", "") == "play" and int(g["at"]) > 0 and g["t"] > 0.08:
		one = int(g["last"])
	for i in STANDS.size():
		var fire: Node3D = h["room"].get_node("stand_%d/fire" % i)
		fire.visible = not sealed or i == one
		if fire.visible:
			fire.rotation.y = secrets.crypt.clock * 2.0
			fire.scale = Vector3.ONE * (1.0 + 0.07 * sin(secrets.crypt.clock * 9.0 + i * 2.0))


# ---------------- the trapped vault ----------------
## The gate drops behind the player, and the floor comes alive.
func _spring(s: Dictionary) -> void:
	var id := str(s["id"])
	if runs.has(id) or not _inside(s):
		return
	var tiles: Array = []
	var r: Array = s["room"]
	for y in range(int(r[1]), int(r[1]) + int(r[3])):
		for x in range(int(r[0]), int(r[0]) + int(r[2])):
			tiles.append(Vector2i(x, y))
	runs[id] = {"t": 0.0, "beat": 0, "up": false, "tiles": tiles, "now": [], "last": -1, "spikes": {}, "discs": [], "gate": _gate(s)}
	_shut(s, true)
	main.sfx("chain_drop")
	main.shake(0.12)
	main.hud.banner("The vault is trapped", "Keep off the marked floor until the lock gives way")
	main.hud.chat("sys", "A gate drops behind you, and the floor begins to click.")
	_mark(s)


## The neck of the room, shut or open to walk through.
func _shut(s: Dictionary, on: bool) -> void:
	var n: Array = s["neck"]
	for y in range(int(n[1]), int(n[1]) + int(n[3])):
		for x in range(int(n[0]), int(n[0]) + int(n[2])):
			wd._cset(x, y, wd.WL if on else wd.ST)


## Iron bars across the way out, falling into place.
func _gate(s: Dictionary) -> Node3D:
	var g := Node3D.new()
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#3b3734")
	iron.metallic = 0.4
	iron.roughness = 0.5
	var width := float(wd.C) * 2.0 + 0.5
	var bar := CylinderMesh.new()
	bar.top_radius = 0.06
	bar.bottom_radius = 0.06
	bar.height = 3.8
	bar.radial_segments = 6
	bar.material = iron
	var rail := BoxMesh.new()
	rail.size = Vector3(width, 0.12, 0.09)
	rail.material = iron
	for i in 11:
		_piece(g, bar, Vector3(-width / 2.0 + width * i / 10.0, 1.9, 0))
	for y in [0.5, 1.6, 2.7]:
		_piece(g, rail, Vector3(0, y, 0))
	main.world_root.add_child(g)
	var out := _out(s)
	# on the line between the room and its neck
	g.position = secrets._mid(s, "neck") - out * wd.C
	g.rotation.y = atan2(out.x, out.z)
	var y: float = g.position.y
	g.position.y = y + 4.2
	secrets.crypt.create_tween().tween_property(g, "position:y", y, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return g


func _piece(parent: Node3D, mesh: Mesh, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)


## Whether pattern k covers tile t: every other row, column or square, each both ways round. Wherever the
## player stands, there is safe floor one step away.
static func covers(k: int, t: Vector2i) -> bool:
	match k / 2:
		0:
			return posmod(t.x, 2) == k % 2
		1:
			return posmod(t.y, 2) == k % 2
	return posmod(t.x + t.y, 2) == k % 2


## Shows where the spikes come up next. Nobody can stand still for two beats: floor the last spikes missed
## under the player is marked now.
func _mark(s: Dictionary) -> void:
	var r: Dictionary = runs[str(s["id"])]
	var here := _tile()
	var spared: bool = int(r["last"]) >= 0 and not r["now"].has(here)
	var ways: Array = range(6).filter(func(q): return q != int(r["last"]) and (not spared or covers(q, here)))
	var k: int = ways[randi() % ways.size()]
	r["last"] = k
	r["now"] = r["tiles"].filter(func(t): return covers(k, t))
	r["t"] = 0.0
	r["up"] = false
	for t: Vector2i in r["now"]:
		var p: Vector3 = wd.ct(float(t.x), float(t.y))
		r["discs"].append(main.elites.disc(p.x, p.z, 0.92, Comfort.ground(DANGER)))


## Seconds of warning before the spikes of beat n: a little less each time.
func warning(n: int) -> float:
	var w: Array = data["vault"]["warning"]
	return lerpf(float(w[0]), float(w[1]), float(n) / maxf(1.0, float(data["vault"]["beats"]) - 1.0))


func _sweep(s: Dictionary, dt: float) -> void:
	var id := str(s["id"])
	var r: Dictionary = runs[id]
	if main.P.dead or not _inside(s):
		_end_run(s)
		if not main.P.dead:
			main.hud.event("The gate lifts, and the vault sets its trap again.")
		return
	r["t"] += dt
	var warn := warning(int(r["beat"]))
	if not r["up"]:
		for d in r["discs"]:
			(d["mat"] as StandardMaterial3D).albedo_color = Color(d["mat"].albedo_color, lerpf(0.12, 0.5, clampf(r["t"] / warn, 0.0, 1.0)))
		if r["t"] < warn:
			return
		r["up"] = true
		r["t"] = 0.0
		_clear_discs(r)
		main.sfx("spikes")
		if r["now"].has(_tile()):
			_hurt(float(data["vault"]["hurt"]), "Vault Spikes", "Step onto floor that isn't marked before the spikes come up.", 0.0)
			if main.P.dead:
				return
	# up fast, hold, and down again
	var stay := float(data["vault"]["stay"])
	var rise := minf(1.0, r["t"] / 0.07) if r["t"] < stay * 0.6 else maxf(0.0, 1.0 - (r["t"] - stay * 0.6) / (stay * 0.4))
	for t: Vector2i in r["now"]:
		_spike(r, t).position.y = wd.ct(float(t.x), float(t.y)).y - 0.9 + 0.9 * rise
	if r["t"] < stay:
		return
	r["beat"] += 1
	if int(r["beat"]) < int(data["vault"]["beats"]):
		_mark(s)
		return
	_end_run(s)
	secrets.unseal(s, "The lock gives way", "The chest is yours", "The clicking stops, the gate lifts, and the chest falls open.")


func _spike(r: Dictionary, t: Vector2i) -> Node3D:
	if not r["spikes"].has(t):
		var n := Node3D.new()
		main.world_root.add_child(n)
		n.position = wd.ct(float(t.x), float(t.y))
		var b = secrets.cb
		var mesh: Mesh = b.decor.mesh("trap_spikes", str(wd.cr["level_info"][secrets.crypt.level - 1]["theme"]))
		if mesh != null:
			_piece(n, mesh, Vector3.ZERO)
		else:
			for i in 9:
				b.wb.part(n, b.wb.cyl(0.0, 0.07, 0.7, 6), b.wb.mat("#4a4540", "", 0.35), Vector3(-0.6 + (i % 3) * 0.6, 0.35, -0.6 + (i / 3) * 0.6), Vector3.ZERO, Vector3.ONE, false)
		r["spikes"][t] = n
	return r["spikes"][t]


func _clear_discs(r: Dictionary) -> void:
	for d in r["discs"]:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	r["discs"] = []


## The gate lifts and the spikes are gone, whether or not the lock gave way.
func _end_run(s: Dictionary) -> void:
	var id := str(s["id"])
	var r: Dictionary = runs[id]
	runs.erase(id)
	_clear_discs(r)
	for n in r["spikes"].values():
		if is_instance_valid(n):
			n.queue_free()
	_shut(s, false)
	var g = r["gate"]
	if is_instance_valid(g):
		var tw: Tween = secrets.crypt.create_tween()
		tw.tween_property(g, "position:y", g.position.y + 4.2, 0.9)
		tw.tween_callback(g.queue_free)
		main.sfx("chain_rattle")


# ---------------- the ghost ----------------
static func ghost_mat() -> ShaderMaterial:
	if _ghost_m == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, unshaded, cull_back, fog_disabled;
uniform vec4 tint : source_color = vec4(0.66, 0.77, 1.0, 1.0);
instance uniform float strength = 1.0;
varying float up;
void vertex() { up = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y; }
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	float feet = smoothstep(0.0, 0.9, up);
	ALBEDO = tint.rgb * (0.34 + 0.85 * rim);
	ALPHA = clamp((0.42 + 0.55 * rim) * feet * strength, 0.0, 1.0);
}
"""
		_ghost_m = ShaderMaterial.new()
		_ghost_m.shader = sh
		_ghost_m.set_shader_parameter("tint", PALE)
	return _ghost_m


func _make_ghost(s: Dictionary) -> Dictionary:
	var m: Dictionary = main.models.make_skeleton({"art_kind": "dead_soldier", "color": "#a9c4ff",
		"dead": {"wear": data["ghost"]["wear"][_section(s) - 1], "eyes": "#e8f0ff"}})
	var root: Node3D = m["root"]
	if root.has_meta("weapon_node"):
		root.get_meta("weapon_node").visible = false
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = ghost_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	main.world_root.add_child(root)
	var out := _out(s)
	root.position = secrets._chest(s) - out * 1.25 + Vector3(0, 0.12, 0)
	root.rotation.y = atan2(out.x, out.z)
	return {"m": m, "root": root, "t": 0.0, "fade": 1.0}


func _haunt(s: Dictionary, sealed: bool, dt: float) -> void:
	var id := str(s["id"])
	if not ghosts.has(id):
		if not sealed:
			return
		ghosts[id] = _make_ghost(s)
	var g: Dictionary = ghosts[id]
	g["t"] += dt
	var root: Node3D = g["root"]
	if not sealed:
		g["fade"] -= dt / 2.5
		if g["fade"] <= 0.0:
			root.queue_free()
			ghosts.erase(id)
			return
		root.position.y += dt * 0.5
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			mi.set_instance_shader_parameter("strength", g["fade"])
	main.models.animate(g["m"], g["t"], false, 1.0, dt)
	var p = secrets.crypt.panel
	if p != null and p.visible and p.get_meta("kind", "") == "ghost" and p.get_meta("room", "") == id and (main.P.dead or secrets._away(secrets._chest(s)) > GHOST_NEAR + 1.0):
		p.visible = false


func price(s: Dictionary) -> int:
	return int(data["ghost"]["price"][_section(s) - 1])


## The pieces of gear the ghost would take instead of money: rare ones from the bags, the least worth
## first, never a set piece or anything locked. Fewer than it asks for when there aren't enough.
func spares() -> Array:
	var it = main.items
	var out: Array = []
	for b in it.bags:
		if b == null or it.is_locked(str(b["id"])):
			continue
		var d: Dictionary = it.item(str(b["id"]))
		if d.has("slot") and not d.has("set") and str(d.get("rarity", "")) == "rare":
			for i in int(b["n"]):
				out.append(str(b["id"]))
	out.sort_custom(func(a, b): return it.sell_price(a) < it.sell_price(b))
	return out.slice(0, int(data["ghost"]["pieces"]))


func _offer(s: Dictionary) -> void:
	var it = main.items
	var cr = secrets.crypt
	var vb: VBoxContainer = cr._clear_panel()
	cr.panel.set_meta("kind", "ghost")
	cr.panel.set_meta("room", str(s["id"]))
	main.hud.window_head(vb, str(s["name"]), func(): cr.panel.visible = false)
	vb.add_child(main.hud._wrap(str(data["ghost"]["words"][_section(s) - 1]), 16))
	var cost := price(s)
	var pay := _choice(vb, "Pay %s\nYou have %s." % [it.money_text(cost), it.money_text(it.money)])
	pay.disabled = it.money < cost
	pay.pressed.connect(strike.bind(s, "money", []))
	var gear := spares()
	var need := int(data["ghost"]["pieces"])
	var give := _choice(vb, "Give %s" % " and ".join(PackedStringArray(gear.map(func(id): return str(it.item(id)["name"])))) if gear.size() >= need
		else "Give %d rare (blue) pieces of gear\nYou have %d to spare in your bags." % [need, gear.size()])
	give.disabled = gear.size() < need
	give.pressed.connect(strike.bind(s, "gear", gear))
	vb.add_child(main.hud._wrap("Either way the chest is yours: an epic piece of gear or better. Lock a piece in your bags and the ghost won't ask for it.", 14))
	cr.panel.visible = true


func _choice(vb: VBoxContainer, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(390, 64)
	vb.add_child(b)
	return b


## The bargain: how is "money" or "gear". gear is what the button named, in case the bags have changed since.
func strike(s: Dictionary, how: String, gear: Array) -> void:
	var it = main.items
	if not secrets._sealed(s) or main.P.dead:
		return
	if how == "money":
		if it.money < price(s):
			main.hud.error("You don't have enough money")
			return
		it.money -= price(s)
	else:
		if gear.size() < int(data["ghost"]["pieces"]) or gear != spares():
			_offer(s)
			return
		for id in gear:
			it.remove(id, 1)
			main.enchants.item_gone(id)
	it._changed()
	secrets.crypt.panel.visible = false
	secrets.unseal(s, "The bargain is struck", "The chest is yours", str(data["ghost"]["thanks"]))
