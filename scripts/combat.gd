extends RefCounted
## Combat: creatures, threat, the classes' abilities, casting, damage over time,
## experience and death. All the numbers live in data/enemies.json and data/classes.json.

const CryptFallen = preload("res://scripts/crypt_fallen.gd")
const Comfort = preload("res://scripts/comfort.gd")
const Detour = preload("res://scripts/detour.gd")
const SWING_ANIM := 0.35

var main
var wd
var models
var hud
var ed: Dictionary = {}
var cd: Dictionary = {}
var cls_id := "warrior"
var cls: Dictionary = {}
var abil: Dictionary = {}
var kit: Array = []
var rules: Dictionary = {}
var mobs: Array = []
var now := 0.0
var rng := RandomNumberGenerator.new()
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D
var bolt_mesh: SphereMesh
var spell_swing := false   # the last swing let a spell go: no blade ribbon behind the staff
var spells = preload("res://scripts/spell_fx.gd").new()
var status_looks = preload("res://scripts/status_looks.gd").new()   # flames, blood and ice on those who burn, bleed or freeze
var strikes = preload("res://scripts/strike_fx.gd").new()
var attacks = preload("res://scripts/attack_fx.gd").new()   # what enemies' area attacks look like
var impact = preload("res://scripts/impact.gd").new()       # how the player's blows feel
var hurt_log = preload("res://scripts/hurt_log.gd").new()   # what hurt the player, for the death window
var cause := {}            # what the next blow dealt is, when it isn't a plain swing (fields: hurt_log.gd)


func load_data(world) -> void:
	wd = world
	ed = _load("res://data/enemies.json")
	cd = _load("res://data/classes.json")
	rules = ed.get("rules", {})
	rng.randomize()
	# Spawn points must be clear of trees and rocks before the world is built.
	var spawns: Dictionary = ed.get("spawns", {})
	for t in spawns:
		for pt in spawns[t]:
			wd.clear_at(int(pt[0]), int(pt[1]), 1)


func setup(main_ref) -> void:
	main = main_ref
	models = main.models
	hud = main.hud
	set_class(str(cd.get("default_class", "warrior")))
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.05
	tm.rings = 24
	tm.ring_segments = 6
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.23, 0.18, 0.85)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.material = ring_mat
	ring = MeshInstance3D.new()
	ring.mesh = tm
	ring.scale = Vector3(1, 0.15, 1)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	main.world_root.add_child(ring)
	bolt_mesh = SphereMesh.new()
	bolt_mesh.radius = 0.16
	bolt_mesh.height = 0.32
	bolt_mesh.radial_segments = 10
	bolt_mesh.rings = 5
	spells.setup(self)
	status_looks.setup(self)
	strikes.setup(self)
	attacks.setup(self)
	impact.setup(self)
	hurt_log.setup(self)


func class_ids() -> Array:
	return cd.get("order", cd.get("classes", {}).keys())


func class_data(id: String) -> Dictionary:
	return cd.get("classes", {}).get(id, {})


## Switches the player's class: abilities, resource and action bar.
func set_class(id: String) -> void:
	_mana_due = -1.0
	_fought = -100.0
	var all: Dictionary = cd.get("classes", {})
	if not all.has(id):
		id = "warrior"
	cls_id = id
	cls = all[id]
	abil = cls["abilities"]
	kit = cls["kit"]
	if main != null and main.talents != null:
		main.talents.rebuild()
	elif hud != null and hud.has_method("setup_combat"):
		hud.setup_combat(self)


func _load(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Missing " + path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func rf(key: String, def: float) -> float:
	return float(rules.get(key, def))


func cf(key: String, def: float) -> float:
	return float(cd.get(key, def))


# ---------------- player ----------------
## How strong a level is. classes.json power_curve maps a level to the power that stats, creatures,
## experience and coin are worked out from, as [level, power] points joined by straight lines, so
## the crypt can run from level 4 to 20 with the strength the old levels 4 to 40 had. Past the last
## point the last line goes on.
func power(lv: float) -> float:
	var pts: Array = cd.get("power_curve", [])
	if pts.size() < 2:
		return lv
	var i := 1
	while i < pts.size() - 1 and lv > float(pts[i][0]):
		i += 1
	var a: Array = pts[i - 1]
	var b: Array = pts[i]
	return float(a[1]) + (lv - float(a[0])) * (float(b[1]) - float(a[1])) / (float(b[0]) - float(a[0]))


## The level whose power is nearest pw (the higher one on a tie): for instance the level that has
## the strength an old save's or an old check's level had.
func level_for_power(pw: float) -> int:
	var best := 1
	for lv in range(1, max_level() + 1):
		if absf(power(lv) - pw) <= absf(power(best) - pw) + 0.0001:
			best = lv
	return best


func stat(key: String, lv: int) -> float:
	var s = cls["stats"][key]
	if s is Array:
		return float(s[0]) + (power(lv) - 1.0) * float(s[1])
	return float(s)


## Experience for one step of the old level curve (xp_to_level: the "early" list's own number for the
## first levels, then base + per_level for each level).
func _xp_step(k: int) -> float:
	var x: Dictionary = cd.get("xp_to_level", {})
	var early: Array = x.get("early", [])
	if k >= 1 and k <= early.size():
		return float(early[k - 1])
	return float(x.get("base", 100)) + float(k - 1) * float(x.get("per_level", 95))


## Experience it takes to grow from power 1 to power p on that curve.
func _xp_to_power(p: float) -> float:
	var total := 0.0
	var k := 1
	while float(k + 1) <= p:
		total += _xp_step(k)
		k += 1
	return total + (p - float(k)) * _xp_step(k)


## Experience for the next level: the old curve's experience between this level's power and the next's,
## so a level that is worth two old levels takes the experience of both.
func xp_need(lv: int) -> int:
	return roundi(_xp_to_power(power(lv + 1)) - _xp_to_power(power(lv)))


func max_level() -> int:
	return int(cd.get("max_level", 10))


func class_name_text() -> String:
	return str(cls.get("name", "Warrior"))


func res_kind() -> String:
	return str(cls.get("resource", "rage"))


func res_name() -> String:
	return res_kind().capitalize()


func res_color() -> Color:
	return Color(str(cls.get("resource_color", "#b3261e")))


func init_player(p, lv: int, xp: int) -> void:
	p.lv = clampi(lv, 1, max_level())
	p.xp = maxi(xp, 0)
	_player_stats(p)
	p.hp = p.max_hp
	p.rage = 0.0 if res_kind() == "rage" else rage_max()
	p.swing = 0.5
	p.swing_off = 0.9
	p.cast = null
	_early = {}


func _player_stats(p) -> void:
	p.max_hp = roundf(stat("health", p.lv))
	p.power = stat("power", p.lv)
	p.armor = stat("armor", p.lv)
	p.wdmg = stat("weapon_damage", p.lv)
	p.swing_time = stat("swing_time", p.lv)
	if main != null and main.items != null:
		main.items.apply_stats(p)
	if main != null and main.talents != null:
		main.talents.apply_stats(p)


## The size of the player's resource pool (Rage, Mana or Energy).
func rage_max() -> float:
	var m = cls.get("resource_max", 100)
	if m is Array:
		var lv: int = main.P.lv if main != null and main.P != null else 1
		return (float(m[0]) + (power(lv) - 1.0) * float(m[1])) * (1.0 + (main.talents.mod("max_mana") if main != null and main.talents != null else 0.0))
	return float(m)


## How far the player's automatic attack reaches.
func auto_range(t) -> float:
	if cls.has("auto_range"):
		return float(cls["auto_range"])
	return 2.4 + (t.r if t != null else 0.5)


# ---------------- creatures ----------------
var _to_spawn: Array = []   # [type, spawn point] of the creatures still to come, last one first


## Lists the creatures to come. Then spawn_some() puts them in the world a few a frame, or spawn_rest() all.
func plan_spawns() -> void:
	_to_spawn = []
	var spawns: Dictionary = ed.get("spawns", {})
	for t in spawns:
		for pt in spawns[t]:
			_to_spawn.append([str(t), pt])
	# the Barrow of the Stones: local crypt tiles to world tiles
	if wd.has_crypt():
		var cs: Dictionary = wd.cr.get("spawns", {})
		for t in cs:
			if not ed["types"].has(t):
				continue
			for pt in cs[t]:
				# [x, y] or [x, y, lowest level, highest level] (crypt thread)
				var q: Array = [float(wd.CT0) + float(pt[0]), float(wd.CZ0) + float(pt[1])]
				if pt.size() >= 4:
					q.append_array([int(pt[2]), int(pt[3])])
				_to_spawn.append([str(t), q, CryptFallen.key(str(t), pt)])
	_to_spawn.reverse()


## Spawns for about ms milliseconds, at least one creature while any are left.
func spawn_some(ms: float) -> void:
	var from := Time.get_ticks_usec()
	while not _to_spawn.is_empty():
		var s: Array = _to_spawn.pop_back()
		var m = spawn_mob(s[0], s[1])
		m.spawn = s   # with its key, for one of the crypt's own (crypt_fallen.gd)
		main.elites.roll(m)
		if Time.get_ticks_usec() - from >= ms * 1000.0:
			return


func spawn_rest() -> void:
	spawn_some(INF)


## Puts a creature on the list again, by its m.spawn.
func to_come(s: Array) -> void:
	_to_spawn.append(s)


func any_to_come() -> bool:
	return not _to_spawn.is_empty()


## over: entries that differ from the type's own in enemies.json, for a creature with a look and name of
## its own (crypt_surprises.gd's hunters) that still drops and counts as its type does.
func spawn_mob(type: String, pt: Array, over: Dictionary = {}):
	var d: Dictionary = ed["types"][type].merged(over, true)
	var lvr: Array = [pt[2], pt[3]] if pt.size() >= 4 else d.get("level", [1, 1])
	var lv := rng.randi_range(int(lvr[0]), int(lvr[1]))
	var p: Vector3 = wd.tw(float(pt[0]), float(pt[1]))
	var e = main.new_ent()
	e.kind = "mob"
	e.mob_type = type
	e.name = str(d.get("name", type))
	e.lv = lv
	e.x = p.x + rng.randf_range(-0.5, 0.5)
	e.z = p.z + rng.randf_range(-0.5, 0.5)
	if not wd.walkable(e.x, e.z, 0.3):
		e.x = p.x
		e.z = p.z
	e.hx = p.x
	e.hz = p.z
	e.neutral = bool(d.get("neutral", false))
	e.rare = bool(d.get("rare", false))
	# enemies.json "speed" scales the run speed per type: slow thralls, quick ghouls (crypt thread).
	e.speed = rf("run_speed", 6.4) * float(d.get("speed", 1.0))
	var sc := float(d.get("scale", 1.0))
	e.r = 0.7 if sc > 1.0 else 0.5
	e.face = rng.randf() * TAU
	e.wander_t = rng.randf_range(2.0, 8.0)
	e.swing = 1.0
	e.spawn = [type, pt]
	var pw := power(lv)
	var hp := (rf("hp_base", 45) + pw * rf("hp_per_level", 30)) * (rf("rare_hp_mult", 1.8) if e.rare else 1.0) * float(d.get("hp_mult", 1.0))
	e.dmg = (rf("damage_base", 3) + pw * rf("damage_per_level", 2.4)) * (rf("rare_damage_mult", 1.25) if e.rare else 1.0) 
	if not wd.in_crypt(p.x, p.z):   # the crypt's floors have numbers of their own (barrow.json level_info)
		hp *= _woods("hp", lv)
		e.dmg *= _woods("dmg", lv)
	e.max_hp = roundf(hp)
	e.hp = e.max_hp
	e.armor = pw * rf("armor_per_level", 8)
	e.swing_time = float(d.get("swing_time", rf("swing_time", 2.0)))
	e.ex = {"base_dmg": e.dmg}
	if bool(d.get("boss", false)):
		e.r = 0.9
	if d.get("object", false):
		e.m = main.fights.make_object(d)
	else:
		var look := d.duplicate()
		look["variant"] = rng.randi() % 7
		e.m = models.make_beast(look)
	var root: Node3D = e.m["root"]
	var tag_txt: String = "" if d.get("object", false) else (" " + main.elites.rank_text(e)).rstrip(" ")
	e.label = main._tag(e.name + "\nLevel " + str(lv) + tag_txt, float(d.get("label_y", 1.55)), main.elites.name_color(e), 36)
	root.add_child(e.label)
	e.label.set_meta("full", e.label.text)
	main._add_ent(e)
	mobs.append(e)
	return e


## How much tougher ("hp") or harder hitting ("dmg") creatures of a level are out in the woods.
func _woods(key: String, lv: int) -> float:
	var by: Array = rules.get("woods", {}).get(key, [])
	return 1.0 if by.is_empty() else float(by[clampi(lv, 1, by.size()) - 1])


func _respawn(m) -> void:
	var root: Node3D = m.m["root"]
	# The old body sinks into the ground instead of vanishing on the spot.
	if _near_player(m) and is_instance_valid(root):
		for n in root.find_children("*", "Label3D", true, false):
			(n as Node3D).visible = false
		var tw: Tween = main.create_tween()
		tw.tween_property(root, "position:y", root.position.y - 1.4 * root.scale.y, 1.6).set_ease(Tween.EASE_IN)
		tw.tween_callback(root.queue_free)
	else:
		root.queue_free()
	remove(m)
	if m.ex.get("add", false) or main.crypt.fallen.stays_down(m):
		return
	var nm = spawn_mob(str(m.spawn[0]), m.spawn[1])
	nm.spawn = m.spawn
	nm.ex["again"] = true
	main.elites.roll(nm)
	# A monster that appears where the player can see it grows in out of a puff of dust.
	if nm != null and _near_player(nm):
		var nr: Node3D = nm.m["root"]
		var full := nr.scale
		nr.scale = full * 0.2
		var tw2: Tween = main.create_tween()
		tw2.tween_property(nr, "scale", full, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_dust_burst(nm, 1.5, 14)


## Takes a creature off every list. What is left of its body is the caller's.
func remove(m) -> void:
	main.ents.erase(m)
	main.ents_changed = true
	mobs.erase(m)
	if main.P != null and main.P.target == m:
		main.P.target = null


# ---------------- helpers ----------------
func alive(e) -> bool:
	return e != null and not e.dead


func friendly(e) -> bool:
	return e != null and (e.kind == "player" or e.kind == "adv")


## The player, or a companion in the player's party.
func on_side(e) -> bool:
	return e != null and (e.kind == "player" or (e.kind == "adv" and e.in_party))


func dist(a, b) -> float:
	var flat := Vector2(a.x - b.x, a.z - b.z).length()
	# On the watchtower someone can be right above someone else and still far away.
	return Vector2(flat, a.y - b.y).length() if a.up or b.up else flat


func stunned(e) -> bool:
	for b in e.buffs:
		if b.get("stun", false):
			return true
	return false


func rooted(e) -> bool:
	for b in e.buffs:
		if b.get("root", false) or b.get("stun", false):
			return true
	return false


func speed_mult(e) -> float:
	var k := 1.0
	for b in e.buffs:
		if b.has("slow"):
			k = minf(k, 1.0 - float(b["slow"]))
	return k * main.omens.pace(e)


## Puts an effect on e; the same id again starts it over. It shows under e's health bar by itself:
## status_row.gd says how to give it a name and an icon ("status", "from", "stacks").
func buff(e, b: Dictionary) -> void:
	var keep: Array = []
	for x in e.buffs:
		if x["id"] != b["id"]:
			keep.append(x)
	b["t"] = float(b["dur"])
	keep.append(b)
	e.buffs = keep


## A creature's own sound (audio.json "voices", then "<voice>_<what>", for example bone_death), if it has one.
## Green-area thread hook: hurt, aggro and death call it; false when there is none.
func voice(m, what: String) -> bool:
	if main.audio == null or not (m.m is Dictionary):
		return false
	var model := str(ed["types"].get(m.mob_type, {}).get("model", ""))
	var ev: String = main.audio.voice_of(m.mob_type, model, str(m.m.get("set", ""))) + "_" + what
	if ev == "_" + what or not main.audio.has(ev):
		return false
	main.sfx(ev)
	return true


func in_combat() -> bool:
	return now - main.P.combat_t < cf("combat_timeout", 5.0)


var _fought := -100.0     # when the player and a creature last fought; swinging at the air doesn't count
const EARLY := 0.4       # how many seconds too early a press on an ability still counts
var _early := {}         # the ability pressed too early, and the target it was meant for
var _mana_due := -1.0   # mana that still comes back by itself in the crypt since the last fight; -1: not worked out yet


## The crypt's own rules for what comes back between fights (classes.json "crypt_rest"). Empty
## outdoors and in a safe camp, where health and mana come back as usual, but not for someone who is only
## home by a candle's door in the middle of a crypt trip (portal.gd).
func crypt_rest() -> Dictionary:
	var P = main.P
	if not main.portal.holds() and (not wd.has_crypt() or not wd.in_crypt(P.x, P.z) or not wd.camp_at(P.x, P.z).is_empty()):
		return {}
	var r: Dictionary = cd.get("crypt_rest", {})
	var own: Dictionary = r.get("classes", {}).get(str(main.p_class), {})
	return r if own.is_empty() else r.merged(own, true)


## Whether the player is really fighting something. in_combat() is also true after a spell or a
## whirl with nobody near, which would get round the crypt's rules.
func in_fight() -> bool:
	return now - _fought < cf("combat_timeout", 5.0)


## What an ability costs right now. Between fights in the crypt a healing spell takes a share of all
## the mana there is ("heal_cost"), or a healer would never need a draught.
func cost_of(a: Dictionary) -> float:
	var c := float(a.get("cost", 0))
	if res_kind() == "mana" and c > 0.0 and (a.has("heal") or a.has("hot")) and not in_fight():
		c = maxf(c, rage_max() * float(crypt_rest().get("heal_cost", 0.0)))
	return c


## Whether an ability is a free heal (Second Wind, Sanctuary): in the crypt those need a fight, or
## waiting for them would bring everyone back to full health.
func needs_fight(a: Dictionary) -> bool:
	return a.has("heal_pct") and float(a.get("cost", 0)) <= 0.0 and str(a.get("range", "melee")) == "self" \
		and bool(crypt_rest().get("free_heals_need_fight", false))


## Gives the player back a share of their health and of their mana (Rage and Energy see to themselves).
func refresh(health: float, mana: float) -> void:
	var P = main.P
	if not alive(P):
		return
	if health > 0.0 and P.hp < P.max_hp:
		heal(P, P.max_hp * health)
	if mana > 0.0 and res_kind() == "mana":
		P.rage = minf(rage_max(), P.rage + rage_max() * mana)


func add_threat(m, e, v: float) -> void:
	if m.dead or m.evading:
		return
	if m.rest == 2:
		main.ents_changed = true   # it slept, and has to wake
	m.threat[e] = float(m.threat.get(e, 0.0)) + v
	m.combat_t = now
	e.combat_t = now
	if e == main.P:
		_fought = now


func range_of(a: Dictionary, t) -> float:
	var r = a.get("range", "melee")
	if str(r) == "melee":
		return 2.4 + (t.r if t != null else 0.5)
	if str(r) == "self":
		return 0.0
	return float(r)


## In the crypt, a safe camp (barrow.json camps) does the fort's work: monsters don't notice the player
## in it and give up a chase that runs into it.
func near_fort(x: float, z: float) -> bool:
	if wd.in_crypt(x, z):
		return not wd.camp_at(x, z).is_empty()
	var tx: float = x / wd.C
	var ty: float = z / wd.C
	return tx > wd.F0 - 4 and tx < wd.F1 + 4 and ty > wd.G0 - 4 and ty < wd.G1 + 4


func _near_player(e) -> bool:
	var P = main.P
	return P != null and Vector2(e.x - P.x, e.z - P.z).length() < 40.0


## big makes the text land with a pop; size overrides the usual one.
func float_text(e, txt: String, col: Color, big: bool = false, size: int = 0) -> void:
	var l := Label3D.new()
	l.text = txt
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = size if size > 0 else 52
	if big:
		l.font_size = roundi(maxf(72.0, size * 1.3))
	l.outline_size = 10
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.pixel_size = 0.006
	var h := 1.9 if e.kind == "mob" else 2.4
	if e.kind == "mob":
		var root: Node3D = e.m["root"]
		h *= root.scale.y
	l.position = Vector3(e.x + rng.randf_range(-0.4, 0.4), e.y + h, e.z)
	main.world_root.add_child(l)
	var tw: Tween = main.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 1.3, 1.2)
	if big:
		l.pixel_size = 0.0105
		tw.tween_property(l, "pixel_size", 0.006, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)


## A ring of light that runs outward round e.
func fx(e, col: Color, radius: float) -> void:
	if _near_player(e):
		attacks.pulse(Vector3(e.x, e.y, e.z), col, radius)


## A glowing bolt or arrow flying from one creature to another. Purely visual.
func bolt_fx(src, t, col: Color) -> void:
	if not _near_player(src) and not _near_player(t):
		return
	# A class with a projectile model (the Ranger's arrow) flies that model, nose first.
	if src == main.P and cls.has("projectile"):
		var am: Dictionary = main.art_assets.static_mesh("res://assets/" + str(cls["projectile"]))
		if am.has("mesh"):
			var ai := MeshInstance3D.new()
			ai.mesh = am["mesh"]
			var ab: AABB = am["aabb"]
			var longest := maxf(ab.size.x, maxf(ab.size.y, ab.size.z))
			ai.scale = Vector3.ONE * (0.8 / maxf(longest, 0.001))
			ai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var holder := Node3D.new()
			holder.add_child(ai)
			var a0 := Vector3(src.x, src.y + 1.4, src.z)
			var a1 := Vector3(t.x, t.y + 0.8, t.z)
			main.world_root.add_child(holder)
			holder.position = a0
			# Point the arrow's long axis along -Z, then aim the holder at the target.
			if ab.size.x >= ab.size.y and ab.size.x >= ab.size.z:
				ai.rotation.y = PI / 2.0
			elif ab.size.y >= ab.size.z:
				ai.rotation.x = -PI / 2.0
			ai.position = -(ai.basis * ab.get_center())
			if a0.distance_to(a1) > 0.1:
				holder.look_at_from_position(a0, a1, Vector3.UP)
			var flight := clampf(a0.distance_to(a1) / 45.0, 0.08, 0.6)
			var tw0: Tween = main.create_tween()
			tw0.tween_property(holder, "position", a1, flight)
			tw0.tween_callback(holder.queue_free)
			return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	var mi := MeshInstance3D.new()
	mi.mesh = bolt_mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(src.x, src.y + 1.4, src.z)
	main.world_root.add_child(mi)
	var tw: Tween = main.create_tween()
	tw.tween_property(mi, "position", Vector3(t.x, t.y + 0.8, t.z), 0.22)
	tw.tween_callback(mi.queue_free)


var _star_mat: StandardMaterial3D
var _slow_mat: StandardMaterial3D


## Circling stars over a stunned monster and a cold blue ring at the feet of a slowed one,
## so you can see at a glance what Pommel Strike, Charge and Groundbreaker did.
func _status_marks(m, dt: float) -> void:
	if m.m.is_empty():
		return
	var root: Node3D = m.m["root"]
	var st: bool = alive(m) and stunned(m) and _near_player(m)
	var sl := false
	if alive(m) and _near_player(m):
		for b in m.buffs:
			if b.has("slow"):
				sl = true
	var stars: Node3D = root.get_node_or_null("StunStars")
	if st and stars == null:
		if _star_mat == null:
			_star_mat = StandardMaterial3D.new()
			_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_star_mat.albedo_color = Color(1.0, 0.9, 0.35)
		stars = Node3D.new()
		stars.name = "StunStars"
		stars.position = Vector3(0, 1.6, 0)
		var sm := PrismMesh.new()
		sm.size = Vector3(0.2, 0.2, 0.05)
		sm.material = _star_mat
		for i in 3:
			var a := TAU * i / 3.0
			var mi := MeshInstance3D.new()
			mi.mesh = sm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(cos(a) * 0.32, 0, sin(a) * 0.32)
			stars.add_child(mi)
		root.add_child(stars)
	elif not st and stars != null:
		stars.queue_free()
	if st and stars != null:
		stars.rotate_y(dt * 5.0)
		for c in stars.get_children():
			(c as Node3D).rotate_z(dt * 9.0)
	var ring: MeshInstance3D = root.get_node_or_null("SlowRing")
	if sl and ring == null:
		if _slow_mat == null:
			_slow_mat = StandardMaterial3D.new()
			_slow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_slow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_slow_mat.albedo_color = Color(0.55, 0.8, 1.0, 0.55)
		ring = MeshInstance3D.new()
		ring.name = "SlowRing"
		var tm := TorusMesh.new()
		tm.inner_radius = 0.55
		tm.outer_radius = 0.66
		tm.rings = 24
		tm.ring_segments = 4
		tm.material = _slow_mat
		ring.mesh = tm
		ring.scale = Vector3(1, 0.1, 1)
		ring.position = Vector3(0, 0.08, 0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
	elif not sl and ring != null:
		ring.queue_free()
	if sl and ring != null:
		ring.rotate_y(dt * 1.5)


var _spark_mat: StandardMaterial3D
var _spark_mesh: QuadMesh


## A short burst of sparks where a melee blow lands (bigger and gold on a critical hit).
func impact_fx(t, crit: bool, col := Color(1.0, 0.82, 0.45)) -> void:
	if not _near_player(t) or not bool(cfg_fx("impact_sparks", true)):
		return
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_spark_mat.vertex_color_use_as_albedo = true
		_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_spark_mat.albedo_texture = _flash_tex()
		_spark_mesh = QuadMesh.new()
		_spark_mesh.size = Vector2(0.12, 0.12)
		_spark_mesh.material = _spark_mat
	var p := CPUParticles3D.new()
	p.mesh = _spark_mesh
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 22 if crit else 12
	p.lifetime = 0.35
	p.direction = Vector3(0, 0.6, 0)
	p.spread = 70.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 4.5 if crit else 3.2
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6 if crit else 1.1
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 0.85, 1.0))
	g.set_color(1, Color(col.r, col.g * 0.7, col.b * 0.35, 0.0))
	g.add_point(0.55, Color(1.0, 0.85, 0.4, 1.0))
	p.color_ramp = g
	var h := 1.0
	if t.kind == "mob":
		h *= (t.m["root"] as Node3D).scale.y
	# On the side of the target that faces the player, about chest high.
	var P = main.P
	var dir := Vector3(P.x - t.x, 0, P.z - t.z)
	if dir.length() > 0.01:
		dir = dir.normalized() * 0.35
	p.position = Vector3(t.x, t.y + h, t.z) + dir
	main.world_root.add_child(p)
	p.emitting = true
	var tw: Tween = main.create_tween()
	tw.tween_interval(0.8)
	tw.tween_callback(p.queue_free)
	# A quick bright flash at the point of impact.
	var fl := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(0.5, 0.5) * (1.5 if crit else 1.0)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.no_depth_test = true
	fm.albedo_texture = _flash_tex()
	fm.albedo_color = Color(1.0, 0.9, 0.6, 0.9)
	fq.material = fm
	fl.mesh = fq
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fl.position = p.position
	main.world_root.add_child(fl)
	var tf: Tween = main.create_tween()
	tf.set_parallel(true)
	tf.tween_property(fl, "scale", Vector3.ONE * 1.6, 0.12)
	tf.tween_property(fm, "albedo_color:a", 0.0, 0.14)
	tf.chain().tween_callback(fl.queue_free)


var _flash_texture: Texture2D


## A soft white dot, brightest in the middle, for impact flashes.
func _flash_tex() -> Texture2D:
	if _flash_texture == null:
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		gt.gradient = g
		_flash_texture = gt
	return _flash_texture


func cfg_fx(key: String, def):
	return main.feel.get(key, def) if "feel" in main else def


# ---------------- damage ----------------
var last_crit := false  # whether the last blow dealt was a critical hit
var _ticking := false   # true while a bleed or burn does its damage: that can't be blocked


func deal(src, t, amt: float, thr: float = 1.0) -> int:
	var why := cause
	cause = {}
	if not alive(t) or t.evading:
		return 0
	if t.kind == "mob" and main.fights != null and main.fights.warded(t):
		if src == main.P and not _ticking:
			float_text(t, "Warded", Color("#8fe8ff"))
			t.combat_t = now
		return 0
	if t == main.P and main.god_mode:
		return 0   # a test character with damage turned off (F4)
	var P = main.P
	var tal = main.talents
	var crit: bool = rng.randf() < (cf("crit_chance", 0.1) + tal.crit(t) if src == P else 0.05)
	if crit:
		amt *= cf("crit_mult", 1.6)
	amt *= 1.0 - t.armor / (t.armor + 60.0 + power(src.lv) * 18.0)
	if src == P:
		amt *= tal.out_mult(t)
	elif t == P:
		amt *= tal.in_mult(not _ticking, src)
	if src.kind == "mob":
		amt *= main.elites.rally(src)
	amt *= main.omens.harm(src, t)
	if tal.mod("venom_numb") > 0.0:
		amt *= 1.0 - tal.mod("venom_numb") * venom_on(src)
	var absorbed := 0.0
	for b in t.buffs:
		if b.has("dr"):
			amt *= 1.0 - float(b["dr"])
	for b in t.buffs:
		if b.has("absorb") and amt > 0.0:
			var take := minf(amt, float(b["absorb"]))
			b["absorb"] = float(b["absorb"]) - take
			amt -= take
			absorbed += take
			if float(b["absorb"]) <= 0.0:
				b["t"] = 0.0
	var a := roundi(amt)
	if a < 1 and absorbed <= 0.0:
		a = 1
	t.hp -= a
	if t == P:
		hurt_log.note(src, a, why, crit)
	if t.hp <= 0.0 and friendly(t):
		tal.casters.rescue(t)
	if t == P:
		tal.on_hurt()
		if not _ticking:
			_riposte(src)
			if a > 0 and tal.mod("thorns") > 0.0 and alive(src) and src.kind == "mob":
				_ticking = true   # like a bleed, so it sets nothing else off
				deal(P, src, a * tal.mod("thorns"))
				_ticking = false
	elif src == P and a > 0:
		if tal.mod("leech") > 0.0 and alive(P):
			P.hp = minf(P.max_hp, P.hp + a * tal.mod("leech"))   # a trickle, so no number floats up
		for b in P.buffs:
			if b.has("leech"):
				heal(P, maxf(1.0, a * float(b["leech"])))
	if a > 0 and t.hp > 0.0 and rng.randf() < 0.6:
		main.models.hit_react(t.m)
	# Weight on the blow: the player's own show when the blade or the bolt arrives (impact.gd).
	var own_blow: bool = src == P and a > 0 and t.kind == "mob"
	if own_blow:
		impact.blow(t, a, crit, _ticking)
	elif a > 0 and t == P:
		if a >= P.max_hp * 0.08:
			main.shake(float(cfg_fx("hurt_shake", 0.1)))
		if main.fights != null and main.fights.warning != null and not _ticking:
			main.fights.warning.struck(a / P.max_hp)
	src.combat_t = now
	if (src == P and t.kind == "mob") or (t == P and src.kind == "mob"):
		_fought = now
	if (src == P or t == P) and not _ticking:   # a bleed or burn is no blow
		if not own_blow:
			main.sfx(str(cls.get("hit_sfx", "hit")) if src == P and (spell_swing or dist(P, t) > 3.5) else "hit")
		if t == P and a > 0:
			main.sfx_own("hurt")
	t.combat_t = now
	if t.kind == "mob":
		if a > 0 and t.hp > 0.0 and _near_player(t):
			voice(t, "hurt")
		if t.tag == "":
			t.tag = "p" if on_side(src) else "o"
			if t.tag == "o" and t.label != null:
				t.label.modulate = Color(0.62, 0.62, 0.62)
		add_threat(t, src, maxf(1.0, float(a) + absorbed) * thr)
		t.neutral = false
	elif src.kind == "mob":
		add_threat(src, t, 1.0)
	if t == P and res_kind() == "rage":
		P.rage = minf(rage_max(), P.rage + a * float(cls.get("rage_from_damage_taken", 0.6)))
	if _near_player(t) and not own_blow:
		var col := Color("#ff5a4a") if friendly(t) else (Color("#fff36b") if crit else Color.WHITE)
		if a <= 0:
			float_text(t, "Absorbed", Color("#9fd8ff"))
		else:
			float_text(t, str(a) + ("!" if crit else ""), col, crit)
	if t.hp <= 0:
		kill(t)
	main.enchants.on_deal(src, t, a, crit, _ticking)
	if not _ticking:
		main.elites.on_deal(src, t, a)
	last_crit = crit   # last, because an enchantment may have dealt a blow of its own above
	return a


func heal(t, amt: float, src = null) -> void:
	if not alive(t):
		return
	if src == main.P:
		amt *= 1.0 + main.talents.mod("healing")
	if t == main.P:
		amt *= 1.0 + main.talents.mod("healed")
	for b in t.buffs:
		if b.has("heal_cut"):   # the wounds a boss's marked blows leave
			amt *= 1.0 - float(b["heal_cut"])
	var a := roundi(amt)
	if src != null and src == main.P:
		main.talents.casters.overheal(t, t.hp + a - t.max_hp)
	t.hp = minf(t.max_hp, t.hp + a)
	if _near_player(t):
		float_text(t, "+" + str(a), Color("#6bff6b"))
	# Healing a friend draws a little attention from what they are fighting.
	if src != null:
		for m in mobs:
			if alive(m) and m.threat.has(t):
				add_threat(m, src, a * 0.5)
	if src == main.P:
		main.enchants.on_heal(t)


func kill(t) -> void:
	var P = main.P
	if t.kind == "mob" and t.ex.has("mv_cur"):
		_move_end(t)
	if t == P:
		main.sfx_own("you_die")
	elif _near_player(t):
		voice(t, "death")
		main.sfx("death")   # the body falling
	t.dead = true
	t.hp = 0.0
	if t.kind == "mob":
		t.ex["kindling"] = main.talents.casters.count(t, "kindling")   # it leaps on, see on_kill
	_contagion(t)
	t.buffs = []
	t.moving = false
	t.cast = null
	if t == P:
		main.omens.on_death()
		P.target = null
		P.auto = null
		P.charging = null
		main.approach = null
		main.click_target = false
		hud.set_cast(-1.0, "")
		hud.show_death(true)
		hud.chat("sys", "You have died.")
		for m in mobs:
			m.threat.erase(P)
		return
	if t.kind == "adv":
		for m in mobs:
			m.threat.erase(t)
		if P.target == t:
			P.target = null
		main.party.on_death(t)
		return
	if P.auto == t:
		P.auto = null
	if t.label != null:
		t.label.visible = false
	main.elites.on_kill(t)
	main.omens.on_kill(t)
	main.crypt.fallen.on_kill(t)
	t.respawn_at = now + (rf("rare_respawn", 120) if t.rare else rng.randf_range(rf("respawn_min", 30), rf("respawn_max", 45)))
	var td: Dictionary = ed["types"].get(t.mob_type, {})
	if t.ex.get("add", false):
		t.respawn_at = now + 20.0
	elif td.has("respawn"):
		t.respawn_at = now + float(td["respawn"])
	if t.tag != "p":
		# Someone else's kill: no experience, loot or quest credit.
		return
	var diff: float = power(t.lv) - power(P.lv)   # in old levels, as the gap and the bonus were set
	var xp := 0
	if diff > -float(rules.get("grey_level_gap", 4)):
		xp = roundi((rf("xp_base", 14) + power(t.lv) * rf("xp_per_level", 7)) * (rf("rare_xp_mult", 3) if t.rare else (float(main.elites.data["xp_mult"]) if not t.elite.is_empty() else 1.0)) * clampf(1.0 + diff * 0.1, 0.2, 1.3))
	xp = 0 if t.ex.get("no_xp", false) else roundi(xp * section_xp(t.x, t.z))
	if xp > 0 and P.lv < max_level():
		P.xp += xp
		float_text(P, "+" + str(xp) + " XP", Color("#c9a7ff"))
		hud.chat("xp", t.name + " dies. You gain " + str(xp) + " experience.")
		level_check()
	else:
		hud.chat("xp", t.name + " dies.")
	P.kills += 1
	main.talents.on_kill(t)
	main.enchants.on_kill(t)
	if not t.ex.get("add", false):
		var rest := crypt_rest()
		refresh(float(rest.get("kill_health", 0.0)), float(rest.get("kill_mana", 0.0)))
	var d: Dictionary = ed["types"][t.mob_type]
	if d.has("slain_text"):
		hud.banner(t.name + " slain", str(d["slain_text"]))
	if main.has_method("on_creature_killed"):
		main.on_creature_killed(t)
	main.omens.beaten(t)


## Each section of the crypt (three floors) only teaches so much. The share of experience the
## player still gets there falls off sharply around the section's soft cap (barrow.json xp_sections).
## Out in the woods kills give enemies.json rules world_xp_mult of the usual.
func section_xp(x: float, z: float) -> float:
	if not wd.has_crypt() or not wd.in_crypt(x, z):
		return rf("world_xp_mult", 1.0)
	var floor_n: int = wd.crypt_level(x / wd.C - wd.CT0)
	return section_share(int(wd.cr["level_info"][floor_n - 1].get("section", 1))) if floor_n > 0 else 1.0


## The same share for a section by its number (1 to 5); a crypt quest's experience falls off with it too.
func section_share(sec: int) -> float:
	var xs: Dictionary = wd.cr.get("xp_sections", {})
	if sec < 1 or xs.is_empty():
		return 1.0
	var over: int = main.P.lv - (int(xs["soft_cap"][sec - 1]) - 1)
	var fall: Array = xs["falloff"]
	if over < 0:
		return 1.0
	return float(fall[over]) if over < fall.size() else 0.0


func level_check() -> void:
	var P = main.P
	while P.lv < max_level() and P.xp >= xp_need(P.lv):
		P.xp -= xp_need(P.lv)
		P.lv += 1
		_player_stats(P)
		P.hp = P.max_hp
		if res_kind() != "rage":
			P.rage = rage_max()
		hud.banner("Level " + str(P.lv), "You feel stronger.")
		main.sfx("level_up")
		fx(P, Color("#ffd860"), 3.0)
		_level_pillar(P)
		hud.chat("sys", "You have reached level " + str(P.lv) + "!")
		var learned := false
		for kid in kit:
			var ka: Dictionary = abil.get(str(kid), {})
			if int(ka.get("level", 1)) == P.lv:
				hud.chat("sys", "You have learned a new ability: " + str(ka.get("name", kid)) + ".")
				main.lessons.learned = str(kid)
				learned = true
		main.talents.on_level()
		if learned and hud.has_method("setup_combat"):
			hud.setup_combat(self)
	if P.lv >= max_level():
		P.xp = 0
	main._save()


## A column of golden light with rising motes when the player levels up.
func _level_pillar(e) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.7
	cm.height = 8.0
	cm.cap_top = false
	cm.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gt := GradientTexture2D.new()
	gt.fill_from = Vector2(0, 1)
	gt.fill_to = Vector2(0, 0)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 0.5))
	g.set_color(1, Color(1.0, 0.85, 0.4, 0.0))
	gt.gradient = g
	m.albedo_texture = gt
	m.albedo_color = Color(1, 1, 1, 0.0)
	cm.material = m
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(e.x, e.y + 4.0, e.z)
	main.world_root.add_child(mi)
	var tw: Tween = main.create_tween()
	tw.tween_property(m, "albedo_color:a", 1.0, 0.25)
	tw.tween_interval(0.9)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.9)
	tw.tween_callback(mi.queue_free)
	# Rising golden motes.
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = _flash_tex()
	q.material = pm
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.3
	p.amount = 40
	p.lifetime = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.8
	p.emission_ring_inner_radius = 0.2
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 10.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3.ZERO
	var g2 := Gradient.new()
	g2.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	g2.set_color(1, Color(1.0, 0.8, 0.3, 0.0))
	p.color_ramp = g2
	p.position = Vector3(e.x, e.y + 0.1, e.z)
	main.world_root.add_child(p)
	p.emitting = true
	var tw2: Tween = main.create_tween()
	tw2.tween_interval(2.2)
	tw2.tween_callback(p.queue_free)


## The floor whose boss room holds this point, or 0.
func _boss_room(x: float, z: float) -> int:
	var tx: float = x / wd.C - wd.CT0
	var tz: float = z / wd.C - wd.CZ0
	for a in wd.cr.get("arenas", []):
		if tx >= float(a["x"]) - 1.0 and tx <= float(a["x"]) + float(a["w"]) + 1.0 and tz >= float(a["y"]) - 1.0 and tz <= float(a["y"]) + float(a["h"]) + 1.0:
			return int(a["level"])
	return 0


func release() -> void:
	var P = main.P
	if not P.dead:
		return
	hud.show_death(false)
	hurt_log.clear()
	var rp: Array = cd.get("release_point", [70.5, 82.5])
	var p: Vector3 = wd.tw(float(rp[0]), float(rp[1]))
	var in_barrow: bool = wd.has_crypt() and wd.in_crypt(P.x, P.z)
	var fell_to_boss: bool = in_barrow and _boss_room(P.x, P.z) > 0
	if fell_to_boss:
		# killed in a boss's room: wake at the foot of that floor's stair, ready for another try
		var st: Array = wd.cr["level_info"][_boss_room(P.x, P.z) - 1]["start"]
		p = wd.ct(float(st[0]), float(st[1]))
	elif in_barrow:
		var o: Array = wd.cr["entrance"]["outside_tile"]
		p = wd.tw(float(o[0]), float(o[1]))
	var fs: Vector2 = wd.free_spot(p.x, p.z)
	P.x = fs.x
	P.z = fs.y
	P.dead = false
	P.hp = roundf(P.max_hp * cf("release_health", 0.5))
	P.rage = 0.0 if res_kind() == "rage" else rage_max() * 0.5
	P.target = null
	P.auto = null
	P.buffs = []
	var root: Node3D = P.m["root"]
	root.rotation.x = 0.0
	fx(P, Color("#fff0a0"), 2.0)
	hud.chat("sys", "The Forgotten Sanctuary returns you to life by the barrow door." if in_barrow else "The chapel's prayers return you to life.")


# ---------------- player actions ----------------
func _power_amount(v: Array) -> float:
	var P = main.P
	return (float(v[0]) * (1.0 + (power(P.lv) - 1.0) * 0.12) + P.power * float(v[1])) * rng.randf_range(0.92, 1.08)


## The player's key or click. Pressed up to EARLY seconds before the ability can be used, it is remembered and
## used the moment it can be. The last press counts.
func press(id: String) -> void:
	var wait := _wait_for(id)
	if wait > 0.0 and wait <= EARLY:
		_early = {"id": id, "target": main.P.target}
		return
	_early = {}
	use_ability(id)


## Whether the player can't change gear, talents or enchantments just now. Says why, in a fight.
func refuse_now() -> bool:
	if main.P == null or main.P.dead:
		return true
	if in_combat():
		hud.error("Not while you're fighting")
		return true
	return false


## Seconds until nothing but time stands in the way of an ability: the pause after the last one, a spell
## still being cast, its own cooldown. 0 when it isn't time that stops it.
func _wait_for(id: String) -> float:
	var P = main.P
	if P == null or P.dead or not abil.has(id) or stunned(P):
		return 0.0
	var wait := float(P.cds.get(id, 0.0))
	if bool(abil[id].get("gcd", true)):
		wait = maxf(wait, P.gcd)
		if P.cast != null:
			wait = maxf(wait, float(P.cast["total"]) - float(P.cast["t"]))
	return maxf(wait, 0.0)


## Uses the ability pressed early once its time has come. It is forgotten when things have changed since:
## the player fell, was stunned or picked another target, or the target died.
func _tick_early() -> void:
	if _early.is_empty():
		return
	var P = main.P
	var t = _early["target"]
	if P.dead or stunned(P) or P.target != t or (t != null and not alive(t)):
		_early = {}
	elif _wait_for(_early["id"]) <= 0.0:
		var id: String = _early["id"]
		_early = {}
		use_ability(id)


func use_ability(id: String) -> void:
	var P = main.P
	if P == null or P.dead or not abil.has(id):
		return
	var a: Dictionary = abil[id]
	if int(P.lv) < int(a.get("level", 1)):
		hud.error("You learn " + str(a.get("name", id)) + " at level " + str(int(a.get("level", 1))))
		return
	if stunned(P):
		hud.error("You are stunned")
		return
	if float(P.cds.get(id, 0.0)) > 0.0:
		hud.error("That ability isn't ready yet")
		return
	if a.has("needs") and not main.talents.has_gear(str(a["needs"])):
		hud.error("You need a " + main.talents.needs_text(str(a["needs"])))
		return
	if a.get("resolve_cost", false) and main.talents.resolve < 1:
		hud.error(str(main.talents.store()["empty"]))
		return
	if a.has("venom_burst") and venom_on(P.target) < 1:
		hud.error("Your target has no venom in it")
		return
	if needs_fight(a) and not in_fight():
		hud.error("In the crypt that only works in a fight")
		return
	var uses_gcd := bool(a.get("gcd", true))
	if uses_gcd and (P.gcd > 0.0 or P.cast != null):
		return
	if cost_of(a) > P.rage:
		hud.error("Not enough " + res_name().to_lower())
		return
	var cast_t := float(a.get("cast", 0.0))
	if cast_t > 0.0 and (P.moving or P.air) and not a.get("cast_move", false):
		hud.error("You can't do that while moving")
		return
	var t = null
	if str(a.get("target", "")) == "ally":
		t = P.target if friendly(P.target) and alive(P.target) else P
		if t != P and dist(P, t) > range_of(a, t):
			hud.error("Out of range")
			return
	elif str(a.get("range", "melee")) != "self":
		t = P.target
		if not alive(t) or t.kind != "mob":
			hud.error("You have no target")
			return
		var d := dist(P, t)
		if d > range_of(a, t):
			hud.error("Out of range")
			return
		if a.has("min_range") and d < float(a["min_range"]):
			hud.error("Too close")
			return
		if a.get("charge", false) and absf(P.y - t.y) > 2.0 and (P.up or t.up):
			hud.error("No clear path")
			return
		if a.has("execute") and t.hp > t.max_hp * float(a["execute"]):
			hud.error("Only below %d%% health" % roundi(float(a["execute"]) * 100.0))
			return
		if a.get("detonate", false) and main.talents.casters.count(t, "kindling") < 1:
			hud.error("There is no Kindling on the target")
			return
		P.face = atan2(t.x - P.x, t.z - P.z)
		P.auto = t
	if uses_gcd:
		P.gcd = 1.0
	if cast_t > 0.0:
		P.cast = {"id": id, "t": 0.0, "total": cast_t, "target": t}
		hud.set_cast(0.0, str(a.get("name", id)))
		return
	_resolve(id, t)


## Applies an ability once it has been used (or its cast has finished).
func _resolve(id: String, t) -> void:
	var P = main.P
	var a: Dictionary = abil[id]
	var cost := cost_of(a)
	if cost > P.rage:
		hud.error("Not enough " + res_name().to_lower())
		return
	var hostile := str(a.get("range", "melee")) != "self" and str(a.get("target", "")) != "ally"
	if hostile and (not alive(t) or t.evading):
		return
	if a.has("venom_burst"):
		var doses := venom_on(t)
		a = a.duplicate()
		a["damage"] = [float(a["venom_burst"][0]) * doses, float(a["venom_burst"][1]) * doses]
		_clear_venom(t)
	# A wind-up that lets you move can end with the target out of reach: it misses and costs nothing.
	if a.get("cast_move", false) and dist(P, t) > range_of(a, t) + 1.0:
		hud.error("Out of range")
		return
	P.rage -= cost
	if a.has("hp_cost"):
		P.hp = maxf(1.0, P.hp - roundf(P.hp * float(a["hp_cost"])))
	var spent := 0
	if a.get("resolve_cost", false):
		spent = main.talents.resolve
		main.talents.resolve = 0
		a = a.duplicate()
		for key in ["damage", "heal"]:
			if a.has(key):
				a[key] = [float(a[key][0]) * spent, float(a[key][1]) * spent]
		if main.talents.mod("full_stun") > 0.0 and spent >= 5:
			a["stun"] = main.talents.mod("full_stun")
	if a.has("spell"):
		main.sfx(main.audio.spell(str(a["spell"])) if main.audio != null else "")
	elif a.has("sfx"):
		main.sfx_own(str(a["sfx"]))
	else:
		main.sfx("swing" if str(a.get("range", "melee")) == "melee" else str(cls.get("auto_sfx", "swing")))
	if a.has("cooldown"):
		P.cds[id] = float(a["cooldown"])
	P.atk_t = SWING_ANIM
	spell_swing = a.has("spell")
	# The ability's own attack clip (classes.json "anim"), when the weapon's move set has it.
	P.m["next_attack"] = str(a.get("anim", ""))
	var thr := float(a.get("threat", 1))
	var fxc := Color(str(a.get("fx", "#ffd7a0")))
	if hostile or a.has("radius"):
		P.combat_t = now
	var ft = t if t != null and not hostile else P
	var drawn: bool = spells.play(a, P, t if hostile else ft) or strikes.play(a, P, t if hostile else ft)
	if a.get("charge", false):
		P.charging = t
		P.rage = minf(rage_max(), P.rage + float(a.get("rage_gain", 0)))
		add_threat(t, P, thr)
		main.approach = null
		main.click_target = false
	elif a.has("radius"):
		var r := float(a["radius"])
		for m in mobs.duplicate():
			if alive(m) and dist(P, m) < r:
				if a.has("damage"):
					_hit(a, m, thr)
				_debuff(id, a, m, thr)
		if not drawn or a.has("blink"):   # Shackle's chains keep their ring
			fx(P, fxc, r)
	elif a.has("target_radius"):
		var r2 := float(a["target_radius"])
		for m in mobs.duplicate():
			if alive(m) and dist(t, m) < r2:
				_hit(a, m, thr)
				_debuff(id, a, m, thr)
		if not drawn:
			fx(t, fxc, r2)
	elif hostile:
		if a.has("fx") and not drawn:
			bolt_fx(P, t, fxc)
		if a.has("damage"):
			for i in int(a.get("hits", 1)):
				_hit(a, t, thr)
		_debuff(id, a, t, thr)
		if a.has("spread"):   # a debuff that also catches everyone round the target
			for m in mobs.duplicate():
				if m != t and alive(m) and dist(t, m) < float(a["spread"]):
					_debuff(id, a, m, thr)
					add_threat(m, P, thr)
		if a.has("momentum"):
			main.talents.gain_momentum(int(a["momentum"]))
		if a.get("chains", false):
			_shackle(t)
		if a.has("kill_energy") and t.dead:
			P.rage = minf(rage_max(), P.rage + float(a["kill_energy"]))
		if a.has("cleave"):
			_cleave(a, t, thr)
		if spent > 0 and main.talents.mod("resolve_heal") > 0.0:
			heal(P, P.max_hp * main.talents.mod("resolve_heal") * spent)
	if a.has("resolve_gain"):
		main.talents.gain_resolve(int(a["resolve_gain"]))
	if a.has("heal_pct"):
		heal(P, P.max_hp * float(a["heal_pct"]))
		if not drawn:
			fx(P, Color("#8fff8f"), 1.6)
	if a.has("heal"):
		heal(ft, _power_amount(a["heal"]), P)
		if not drawn:
			fx(ft, Color("#8fff8f"), 1.6)
	if a.has("hot"):
		var h: Array = a["hot"]
		var dur := float(h[2])
		buff(ft, {"id": id, "dur": dur, "hot": _power_amount([h[0], h[1]]) / (dur / float(h[3])), "tick": float(h[3]), "acc": 0.0, "src": P})
		if not drawn:
			fx(ft, Color("#8fff8f"), 1.2)
	if a.has("absorb"):
		buff(ft, {"id": "absorb", "from": id, "dur": float(a.get("dur", 30)), "absorb": _power_amount(a["absorb"])})
		if not drawn:
			fx(ft, Color("#9fd8ff"), 1.4)
	if a.has("dr"):
		var guard := {"id": id, "dur": float(a.get("dur", 10)), "dr": float(a["dr"])}
		if a.has("riposte"):
			guard["riposte"] = a["riposte"]
			guard["text"] = "Strikes back at whoever hits up close."
		buff(P, guard)
		if not drawn:
			fx(P, Color("#d0d0ff"), 1.4)
	if a.has("guard"):
		buff(P, {"id": id, "dur": float(a["dur"]), "guard": true})
		if not drawn:
			fx(P, Color("#7fb2e6"), 1.8)
	if a.has("leech"):
		buff(P, {"id": id, "dur": float(a["dur"]), "leech": float(a["leech"]), "haste": float(a.get("haste", 0.0)),
			"text": "Swings %d%% faster." % roundi(float(a["haste"]) * 100.0) if a.has("haste") else ""})
		if not drawn:
			fx(P, Color("#e0654f"), 1.8)
	if a.has("blink"):
		_blink(float(a["blink"]))
	main.talents.casters.after_cast(id, a, ft)
	if a.has("zone"):
		_lay_zone(id, a)
	_ability_vfx(str(a.get("vfx", "")), a, t)
	hud.flash_slot(id)


## Extra look for an ability ("vfx" in the data): quake, net.
func _ability_vfx(kind: String, a: Dictionary, t) -> void:
	var P = main.P
	match kind:
		"quake":
			# Dust thrown out along the ground where the spell lands, and a thump in the camera.
			_dust_burst(t if t != null else P, float(a.get("target_radius", a.get("radius", 5.0))), 30)
			main.shake(float(cfg_fx("ability_shake", 0.1)) * 1.5)
		"net":
			if t != null and alive(t):
				for m in mobs:
					if m == t or (a.has("spread") and alive(m) and dist(t, m) < float(a["spread"])):
						_net_fx(m, float(a["root"]))


## Dust puffs on the ground round e (speed sets how far they fly).
func _dust_burst(e, speed: float, amount: int) -> void:
	if not _near_player(e):
		return
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _flash_tex()
	q.material = m
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 0.7
	p.direction = Vector3(1, 0.15, 0)
	p.spread = 180.0
	p.flatness = 0.85
	p.initial_velocity_min = speed * 0.8
	p.initial_velocity_max = speed * 1.4
	p.damping_min = speed * 1.2
	p.damping_max = speed * 1.6
	p.gravity = Vector3(0, -1.0, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.8
	var g := Gradient.new()
	g.set_color(0, Color(0.72, 0.64, 0.5, 0.55))
	g.set_color(1, Color(0.72, 0.64, 0.5, 0.0))
	p.color_ramp = g
	p.position = Vector3(e.x, e.y + 0.2, e.z)
	main.world_root.add_child(p)
	p.emitting = true
	var tw: Tween = main.create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(p.queue_free)


func _debuff(id: String, a: Dictionary, m, thr: float) -> void:
	var P = main.P
	if not alive(m):
		return
	if a.has("stun") and not a.get("charge", false):
		buff(m, {"id": "stun", "from": id, "dur": float(a["stun"]), "stun": true})
		float_text(m, "Stunned", Color("#ffd36b"))
	if a.has("root"):
		buff(m, {"id": "root", "dur": float(a["root"]), "root": true, "from": id, "frozen": a.get("ice", false)})
		float_text(m, str(a.get("root_text", "Frozen")), Color(str(a.get("fx", "#bfefff"))) if a.has("root_text") else Color("#bfefff"))
	if a.has("slow"):
		buff(m, {"id": "slow", "from": id, "dur": float(a.get("dur", 6)), "slow": float(a["slow"])})
	if a.has("dot"):
		var dv: Array = a["dot"]
		var dur := float(dv[2])
		buff(m, {"id": id, "status": str(a.get("status", "bleed")), "dur": dur, "dot": _power_amount([dv[0], dv[1]]) * (1.0 + float(a.get("dot_bonus", 0.0))) / (dur / float(dv[3])), "tick": float(dv[3]), "acc": 0.0, "src": P, "thr": thr})
		add_threat(m, P, 2.0 * thr)
	if a.has("doses") and main.talents.gear_ok():
		add_venom(m, int(a["doses"]))


## The rest of a cleaving blow: [yards round the target, share of the damage] on everyone else there.
func _cleave(a: Dictionary, t, thr: float) -> void:
	var r := float(a["cleave"][0])
	for m in mobs.duplicate():
		if m != t and alive(m) and dist(t, m) < r:
			deal(main.P, m, _power_amount(a["damage"]) * float(a["cleave"][1]), thr)
	strikes.cleave(t, r)


func _hit(a: Dictionary, t, thr: float) -> void:
	var cs = main.talents.casters
	impact.ability = true
	deal(main.P, t, _power_amount(a["damage"]) * cs.before_hit(a, t), thr)
	impact.ability = false
	cs.after_hit(a, t, last_crit)


## Moves the player instantly along the way they face (backwards when yards are negative).
func _blink(yards: float) -> void:
	var P = main.P
	var dirv := Vector2(sin(P.face), cos(P.face)) * signf(yards)
	spells.blink(Vector3(P.x, P.y, P.z))
	var left := absf(yards)
	while left > 0.0:
		var step := minf(0.5, left)
		if not wd.can_step(P.x, P.z, P.x + dirv.x * step, P.z + dirv.y * step, main.PLAYER_R, P.up, P.y):
			break
		P.x += dirv.x * step
		P.z += dirv.y * step
		var gy: float = main.floor_of(P)   # also notes a step onto or off the watchtower
		if not P.air or P.y < gy:
			P.y = gy
		left -= step
	main.approach = null
	main.click_target = false
	var keep: Array = []
	for b in P.buffs:
		if not b.has("slow") and not b.get("root", false):
			keep.append(b)
	P.buffs = keep
	spells.blink(Vector3(P.x, P.y, P.z))


func tab_target() -> void:
	var P = main.P
	var c: Array = []
	for m in mobs:
		if alive(m) and dist(m, P) < 30.0 and not main.cam.is_position_behind(Vector3(m.x, m.y + 0.8, m.z)):
			c.append(m)
	if c.is_empty():
		hud.error("No enemies nearby")
		return
	c.sort_custom(func(a, b): return dist(a, P) < dist(b, P))
	var i := c.find(P.target)
	P.target = c[(i + 1) % c.size()]


## How close the player walks before attacking: to melee, or into bow or spell range.
func approach_stop(t) -> float:
	if cls.has("auto_range"):
		return float(cls["auto_range"]) - 2.0
	return 2.0 + t.r


## Clicking a creature selects it; clicking it again (or right-clicking) attacks it.
## Left-click only selects. Right-click selects and attacks, walking over if needed.
func click_mob(m, right: bool) -> void:
	var P = main.P
	if right:
		P.auto = m
		if dist(P, m) > approach_stop(m) + 0.2:
			main.approach = m
	P.target = m


func clear_target() -> void:
	var P = main.P
	P.target = null
	P.auto = null
	main.approach = null


# ---------------- per frame ----------------
func tick(dt: float) -> void:
	now += dt
	var P = main.P
	main._rest_far(dt)
	if P.gcd > 0.0:
		P.gcd -= dt
	for k in P.cds:
		if P.cds[k] > 0.0:
			P.cds[k] = float(P.cds[k]) - dt
	_tick_buffs(P, dt)
	main.talents.tick(dt)
	_tick_zones(dt)
	main.elites.tick_circles(dt)
	main.omens.tick_fight(dt)
	main.enchants.tick(dt)
	spells.tick(dt)
	strikes.tick(dt)
	attacks.tick(dt)
	for m in mobs:
		if m.rest == 2:
			continue
		_tick_buffs(m, dt)
		_status_marks(m, dt)
	status_looks.tick(dt)

	if not P.dead:
		var fighting := in_combat()
		var rest := crypt_rest()
		if in_fight():
			_mana_due = -1.0
		elif P.hp < P.max_hp:
			P.hp = minf(P.max_hp, P.hp + P.max_hp * cf("regen_out_of_combat", 0.04) * float(rest.get("health", 1.0)) * dt)
		match res_kind():
			"rage":
				if not fighting:
					P.rage = maxf(0.0, P.rage - float(cls.get("rage_decay", 2)) * dt)
			"energy":
				P.rage = minf(rage_max(), P.rage + float(cls.get("energy_regen", 10)) * (1.0 + main.talents.mod("energy_regen")) * dt)
			_:
				var rate := float(cls.get("regen_combat", 0.012)) if fighting else float(cls.get("regen_rest", 0.06))
				if fighting:
					rate *= 1.0 + main.talents.mod("mana_regen")
				var back := rage_max() * rate * dt
				if not in_fight() and rest.has("mana_floor"):
					# only up to the floor, and only once after a fight: spent on healing, it is gone
					if _mana_due < 0.0:
						_mana_due = maxf(0.0, rage_max() * float(rest["mana_floor"]) - P.rage)
					back = minf(back, _mana_due)
					_mana_due -= back
				P.rage = minf(rage_max(), P.rage + back)
		_tick_cast(dt)
		_tick_early()
		var t = P.auto
		if alive(t):
			P.swing -= dt
			var ranged := cls.has("auto_range")
			if P.swing <= 0.0 and P.cast == null and P.charging == null and dist(P, t) <= auto_range(t) and not (ranged and P.moving):
				P.swing = P.swing_time / main.talents.haste()
				P.atk_t = SWING_ANIM
				spell_swing = cls.has("auto_fx") and dist(P, t) > 3.5
				main.sfx(str(cls.get("auto_sfx", "magic")) if spell_swing else "swing", 0.8)
				P.face = atan2(t.x - P.x, t.z - P.z)
				if cls.has("auto_fx") and dist(P, t) > 3.5:
					if cls.get("auto_spell", "") == "fire":
						spells.fireball(P, t, 0.2)
					else:
						bolt_fx(P, t, Color(str(cls["auto_fx"])))
				var spread: Vector2 = P.get_meta("wspread", Vector2(0.9, 1.1))
				deal(P, t, P.wdmg * rng.randf_range(spread.x, spread.y))
				if res_kind() == "rage":
					P.rage = minf(rage_max(), P.rage + float(cls.get("rage_per_swing", 8)) + main.talents.mod("rage_swing"))
				main.talents.gain_resolve(int(main.talents.mod("swing_store")))
				if main.talents.mod("ember_blood") > 0.0 and alive(t):
					_ember_blood(t)
				if alive(t):
					main.talents.on_auto(t)
			_swing_off(t, dt)
		else:
			P.auto = null
			P.swing = minf(P.swing, 0.4)
			P.swing_off = minf(P.swing_off, 0.9)
		if P.charging != null:
			var c = P.charging
			if not alive(c):
				P.charging = null
			else:
				var d := dist(P, c)
				if d < 2.2:
					P.charging = null
					var stun := float(abil.get("charge", {}).get("stun", 1.0))
					buff(c, {"id": "stun", "dur": stun, "stun": true})
					impact_fx(c, true)
					main.shake(float(cfg_fx("ability_shake", 0.1)))
					float_text(c, "Stunned", Color("#ffd36b"))
					strikes.charge_lands(c)
					_shackle(c)
				else:
					var step := minf(32.0 * dt, d - 2.0)
					var ux: float = (c.x - P.x) / d
					var uz: float = (c.z - P.z) / d
					P.face = atan2(ux, uz)
					if main._move_by(P, ux * step, uz * step, main.PLAYER_R):
						P.moving = true
						P.cur_speed = 20.0
					else:
						P.charging = null

	if main.fights != null:
		main.fights.tick(dt)
	for m in mobs.duplicate():
		if m.dead:
			if now > m.respawn_at:
				_respawn(m)
			continue
		if m.rest == 0:
			_mob_ai(m, dt)
		elif m.step > 0.0:
			_mob_ai(m, m.step)

	var tg = P.target
	if alive(tg):
		ring.visible = true
		var root: Node3D = tg.m["root"]
		var s: float = root.scale.x * (1.0 if tg.r < 0.6 else 1.1)
		ring.position = Vector3(tg.x, maxf(tg.y, wd.wet_y(tg.x, tg.z)) + 0.06, tg.z)
		ring.scale = Vector3(s, 0.15, s)
		ring_mat.albedo_color = Color(Comfort.color("friend" if friendly(tg) else "foe"), 0.85)
	else:
		ring.visible = false
		if tg != null and tg.dead and now - tg.combat_t > 3.0:
			P.target = null
	hud.update_combat(P, P.target, self)


## The off hand's automatic attack, for a player with a weapon in each hand. It keeps its own time,
## starting half a swing behind the main hand.
func _swing_off(t, dt: float) -> void:
	var P = main.P
	if not P.has_meta("off"):
		return
	P.swing_off -= dt
	if P.swing_off > 0.0 or not alive(t) or P.cast != null or P.charging != null or dist(P, t) > auto_range(t):
		return
	var o: Dictionary = P.get_meta("off")
	P.swing_off = float(o["time"]) / main.talents.haste()
	if P.atk_t <= 0.0:
		P.atk_t = SWING_ANIM
		P.m["next_attack"] = "attack_off"
	main.sfx("swing", 0.6)
	deal(P, t, float(o["dmg"]) * rng.randf_range(o["spread"].x, o["spread"].y))
	if alive(t):
		main.talents.on_auto(t)


# ---------------- the Stalker's venom, traps and guard ----------------
const VENOM_DOSE := [2.4, 0.2]   # damage of one dose each tick: [base, power coef]
const VENOM_TICK := 2.0
const VENOM_TIME := 12.0


## How many doses of the player's venom are in e.
func venom_on(e) -> int:
	if e == null:
		return 0
	for b in e.buffs:
		if b["id"] == "venom":
			return int(b["stacks"])
	return 0


## Adds doses of the player's venom to a creature and starts its time over. Does nothing for a
## character whose talents give no venom.
func add_venom(m, doses: int) -> void:
	var most := int(main.talents.mod("max_venom"))
	if most <= 0 or doses <= 0 or not alive(m) or m.evading or m.kind != "mob":
		return
	var acc := 0.0
	for b in m.buffs:
		if b["id"] == "venom":
			acc = float(b["acc"])   # a new dose must not hold back the next tick
	var n := mini(most, venom_on(m) + doses)
	buff(m, {"id": "venom", "dur": VENOM_TIME, "dot": _power_amount(VENOM_DOSE) * n * (1.0 + main.talents.mod("venom_dmg")),
		"tick": VENOM_TICK, "acc": acc, "src": main.P, "thr": 1.0, "stacks": n, "status": "poison"})
	add_threat(m, main.P, 1.0)


func _clear_venom(m) -> void:
	m.buffs = m.buffs.filter(func(b): return b["id"] != "venom")


## Contagion: the venom of a dying creature jumps to the others near it.
func _contagion(t) -> void:
	var r: float = main.talents.mod("contagion")
	var n := venom_on(t)
	if r <= 0.0 or n < 1:
		return
	for m in mobs.duplicate():
		if m != t and alive(m) and not m.threat.is_empty() and dist(t, m) < r:
			add_venom(m, n)
	fx(t, Color("#8fd14f"), r)


## Crossguard: a creature that hits the player up close is struck back.
func _riposte(src) -> void:
	var P = main.P
	if not alive(P) or not alive(src) or src.kind != "mob" or dist(P, src) > auto_range(src) + 1.0:
		return
	for b in P.buffs:
		if b.has("riposte"):
			P.atk_t = SWING_ANIM
			deal(P, src, _power_amount(b["riposte"]))
			return


## What the player has laid on the ground: {kind, id, a (the ability), x, z, r, t (seconds left), acc, node}.
var zones: Array = []


## Lays an ability's "zone" where the player stands. Laying the same thing again replaces the old one.
func _lay_zone(id: String, a: Dictionary) -> void:
	var P = main.P
	for z in zones.duplicate():
		if z["id"] == id:
			_drop_zone(z)
	var r := float(a["zone_radius"])
	var node: Node3D = _caltrops_node(r) if str(a["zone"]) == "caltrops" else _snare_node()
	main.world_root.add_child(node)
	node.position = Vector3(P.x, maxf(P.y, wd.wet_y(P.x, P.z)) + 0.03, P.z)
	zones.append({"kind": str(a["zone"]), "id": id, "a": a, "x": P.x, "z": P.z, "r": r, "t": float(a["dur"]), "acc": 0.0, "n": 0, "node": node})
	_dust_burst(P, 1.0, 6)


func _drop_zone(z: Dictionary) -> void:
	zones.erase(z)
	if is_instance_valid(z["node"]):
		(z["node"] as Node3D).queue_free()


func _in_zone(z: Dictionary, m) -> bool:
	return alive(m) and not m.evading and Vector2(m.x - z["x"], m.z - z["z"]).length() < float(z["r"]) + m.r * 0.5


func _tick_zones(dt: float) -> void:
	for z in zones.duplicate():
		z["t"] = float(z["t"]) - dt
		if float(z["t"]) <= 0.0 or main.P.dead:
			_drop_zone(z)
			continue
		if z["kind"] == "snare":
			for m in mobs:
				if _in_zone(z, m) and not m.neutral:
					_spring(z, m)
					break
			continue
		# caltrops: slow at once, hurt every second
		var a: Dictionary = z["a"]
		z["acc"] = float(z["acc"]) + dt
		var hurt := float(z["acc"]) >= 1.0
		if hurt:
			z["acc"] = float(z["acc"]) - 1.0
			z["n"] = int(z["n"]) + 1
		for m in mobs.duplicate():
			if not _in_zone(z, m) or (m.neutral and m.threat.is_empty()):
				continue
			buff(m, {"id": "slow", "dur": 1.0, "slow": float(a["zone_slow"]), "from": z["id"]})
			if hurt:
				_ticking = true
				deal(main.P, m, _power_amount(a["zone_damage"]))
				_ticking = false
				if a.has("zone_doses") and int(z["n"]) % 2 == 0:
					add_venom(m, int(a["zone_doses"]))


## The snare trap snaps shut on m and lets out its cloud.
func _spring(z: Dictionary, m) -> void:
	var a: Dictionary = z["a"]
	buff(m, {"id": "root", "dur": float(a["root"]), "root": true, "from": z["id"]})
	float_text(m, "Snared", Color("#d8b27a"))
	add_threat(m, main.P, 5.0)
	for o in mobs.duplicate():
		if alive(o) and dist(m, o) < float(a["cloud"]) and not o.neutral:
			add_venom(o, int(a["zone_doses"]))
	_cloud_fx(m, float(a["cloud"]))
	main.sfx("hit")
	_drop_zone(z)


func _plain(col: Color, rough: float = 0.5, metal: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


## Iron spikes scattered over a circle, with a faint ring showing how far they reach.
func _caltrops_node(r: float) -> Node3D:
	var root := Node3D.new()
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = 0.022
	spike.height = 0.15
	spike.radial_segments = 5
	spike.rings = 0
	spike.material = _plain(Color("#9a9c9f"), 0.35, 0.8)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = spike
	var n := int(r * r * 6.0)
	mm.instance_count = n * 4
	for i in n:
		var at := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * r * sqrt(rng.randf())
		at.y = 0.05
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		# four points of a tetrahedron: one up, three on the ground
		for k in 4:
			var d := Vector3.UP if k == 0 else Vector3(cos(TAU * k / 3.0) * 0.94, -0.33, sin(TAU * k / 3.0) * 0.94)
			var b := turn * Basis(Quaternion(Vector3.UP, d))
			mm.set_instance_transform(i * 4 + k, Transform3D(b, at + b.y * 0.06))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	root.add_child(_ground_ring(r, Color(0.85, 0.8, 0.65, 0.35)))
	return root


## An open iron jaw trap.
func _snare_node() -> Node3D:
	var root := Node3D.new()
	var iron := _plain(Color("#6f6a63"), 0.45, 0.75)
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.4
	hoop.outer_radius = 0.46
	hoop.rings = 24
	hoop.ring_segments = 6
	hoop.material = iron
	var plate := CylinderMesh.new()
	plate.top_radius = 0.14
	plate.bottom_radius = 0.16
	plate.height = 0.04
	plate.radial_segments = 14
	plate.material = _plain(Color("#8a6a3e"), 0.5, 0.6)
	var tooth := PrismMesh.new()
	tooth.size = Vector3(0.09, 0.15, 0.025)
	tooth.material = iron
	for mesh in [hoop, plate]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.y = 0.03
		root.add_child(mi)
	for i in 14:
		var a := TAU * i / 14.0
		var t := MeshInstance3D.new()
		t.mesh = tooth
		t.position = Vector3(cos(a) * 0.44, 0.09, sin(a) * 0.44)
		t.rotation = Vector3(-0.35, PI / 2.0 - a, 0.0)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(t)
	root.add_child(_ground_ring(0.62, Color(0.56, 0.82, 0.31, 0.45)))
	return root


func _ground_ring(r: float, col: Color) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r - 0.05
	tm.outer_radius = r
	tm.rings = 64
	tm.ring_segments = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	tm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.scale.y = 0.2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A low green cloud spreading over r yards and thinning out.
func _cloud_fx(e, r: float) -> void:
	if not _near_player(e):
		return
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _flash_tex()
	q.material = m
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = 36
	p.lifetime = 1.8
	p.direction = Vector3(1, 0.1, 0)
	p.spread = 180.0
	p.flatness = 0.8
	p.initial_velocity_min = r * 0.4
	p.initial_velocity_max = r * 1.3
	p.damping_min = r * 0.7
	p.damping_max = r * 0.9
	p.gravity = Vector3(0, 0.3, 0)
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.85, 0.25, 0.5))
	g.set_color(1, Color(0.35, 0.55, 0.2, 0.0))
	p.color_ramp = g
	p.position = Vector3(e.x, e.y + 0.5, e.z)
	main.world_root.add_child(p)
	p.emitting = true
	var tw: Tween = main.create_tween()
	tw.tween_interval(2.4)
	tw.tween_callback(p.queue_free)


## A rope net draped over a creature for as long as it is held.
func _net_fx(m, secs: float) -> void:
	if not _near_player(m) or m.m.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rad: float = 0.55 + m.r * 0.5
	var rows := 9
	var cols := 20
	var knot := func(i: int, j: int) -> Vector3:
		var k := float(i) / rows
		var a := TAU * (j + (0.5 if i % 2 == 1 else 0.0)) / cols
		var w := rad * (sin(k * PI * 0.5) * 0.95 + k * k * 0.15)
		return Vector3(cos(a) * w, 1.75 * (1.0 - k * k) + 0.05, sin(a) * w)
	for i in rows:
		for j in cols:
			var from: Vector3 = knot.call(i, j)
			for side in ([0, 1] if i % 2 == 1 else [0, -1]):
				var to: Vector3 = knot.call(i + 1, j + side)
				var across := (to - from).cross(from + to).normalized() * 0.008
				var up := (to - from).cross(across).normalized() * 0.008
				for w in [across, up]:
					for v in [from - w, from + w, to + w, from - w, to + w, to - w]:
						st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#b39a68")
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(m.m["root"] as Node3D).add_child(mi)
	mi.scale = Vector3(1.6, 1.0, 1.6)
	mi.position.y = 1.2
	var tw: Tween = mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.18)
	tw.parallel().tween_property(mi, "position:y", 0.0, 0.18)
	tw.tween_interval(maxf(0.1, secs - 0.18))
	tw.tween_callback(mi.queue_free)


## Ember Blood (Skrag's power): the player's automatic attacks set the target alight.
func _ember_blood(t) -> void:
	var acc := 0.0
	for b in t.buffs:
		if b["id"] == "ember_blood":
			acc = float(b["acc"])   # hitting again keeps the burn going without skipping a tick
	buff(t, {"id": "ember_blood", "status": "burn", "dur": 6.0, "dot": _power_amount([2.5, 0.22]), "tick": 2.0, "acc": acc, "src": main.P, "thr": 1.0})


## Shackle (the Gaoler's power): a landing Charge holds everyone round the target in place.
func _shackle(c) -> void:
	var secs: float = main.talents.mod("shackle")
	if secs <= 0.0:
		return
	for m in mobs:
		if alive(m) and dist(c, m) < 5.0:
			buff(m, {"id": "root", "dur": secs, "root": true})
			float_text(m, "Shackled", Color("#c9c9d6"))
			add_threat(m, main.P, 1.0)
	fx(c, Color("#c9c9d6"), 5.0)


func _tick_cast(dt: float) -> void:
	var P = main.P
	if P.cast == null:
		return
	var a: Dictionary = abil[P.cast["id"]]
	var tgt = P.cast["target"]
	var walk_ok: bool = a.get("cast_move", false)
	if ((P.moving or P.air) and not walk_ok) or stunned(P) or (tgt != null and not alive(tgt)):
		P.cast = null
		_early = {}
		hud.set_cast(-1.0, "")
		hud.error("Interrupted")
		return
	P.cast["t"] = float(P.cast["t"]) + dt
	if tgt != null and tgt != P:
		P.face = lerp_angle(P.face, atan2(tgt.x - P.x, tgt.z - P.z), minf(1.0, dt * 10.0))
	var k := float(P.cast["t"]) / float(P.cast["total"])
	if k >= 1.0:
		var c: Dictionary = P.cast
		P.cast = null
		hud.set_cast(-1.0, "")
		_resolve(str(c["id"]), c["target"])
	else:
		hud.set_cast(k, str(a.get("name", "")))


func _tick_buffs(e, dt: float) -> void:
	if e.atk_t > 0.0:
		e.atk_t -= dt
	if e.buffs.is_empty():
		return
	var keep: Array = []
	for b in e.buffs:
		b["t"] = float(b["t"]) - dt
		if b.has("dot") or b.has("hot"):
			b["acc"] = float(b["acc"]) + dt
			if float(b["acc"]) >= float(b["tick"]):
				b["acc"] = float(b["acc"]) - float(b["tick"])
				var src = b["src"]
				if b.has("dot"):
					if src != null and not src.dead:
						_ticking = true
						if e == main.P:
							var st: Dictionary = hud.StatusRow.defs().get(str(b.get("status", "bleed")), {})
							cause = {"move": str(st.get("name", "Bleeding")), "over": true}
						deal(src, e, float(b["dot"]), float(b.get("thr", 1.0)))
						_ticking = false
				else:
					heal(e, float(b["hot"]), src)
		if b["t"] > 0.0:
			keep.append(b)
	if e.dead:
		e.buffs = []
	else:
		e.buffs = keep


## The mob this one follows while wandering: the first mob of the same type whose home is within
## 9 m (wolf packs, boar sounders). null for a leader or a loner. Cached in m.ex (green-area thread).
func _pack_leader(m):
	if not m.ex.has("pack"):
		m.ex["pack"] = null
		for o in mobs:
			if o == m:
				break
			if o.mob_type == m.mob_type and Vector2(o.hx - m.hx, o.hz - m.hz).length() < 9.0 and o.ex.get("pack") == null:
				m.ex["pack"] = o
				m.ex["pack_a"] = rng.randf() * TAU
				break
	var l = m.ex["pack"]
	if l == null or l.dead or l.evading:
		return null
	return l


## Mobs fighting side by side shuffle apart instead of standing inside each other (green-area thread).
func _spread(m, dt: float) -> void:
	var px := 0.0
	var pz := 0.0
	for o in mobs:
		if o == m or o.dead or o.threat.is_empty():
			continue
		var dx: float = m.x - o.x
		var dz: float = m.z - o.z
		var dd := dx * dx + dz * dz
		var want: float = (m.r + o.r) * 0.9
		if dd < want * want:
			var l := sqrt(dd)
			if l < 0.01:
				dx = sin(m.face + 1.57)
				dz = cos(m.face + 1.57)
				l = 1.0
			px += dx / l * (want - l)
			pz += dz / l * (want - l)
	if px == 0.0 and pz == 0.0:
		return
	var k := minf(1.0, dt * 4.0)
	var nx: float = m.x + px * k
	var nz: float = m.z + pz * k
	if wd.can_step(m.x, m.z, nx, nz, 0.3, m.up):
		m.x = nx
		m.z = nz


func _mob_ai(m, dt: float) -> void:
	if main.fights != null and main.fights.owns(m):
		return
	var P = main.P
	m.moving = false
	if m.evading:
		if m.ex.has("mv_cur"):
			_move_end(m)
		main._move_toward(m, m.hx, m.hz, 10.0, dt)
		m.hp = minf(m.max_hp, m.hp + m.max_hp * dt * 0.6)
		if Vector2(m.x - m.hx, m.z - m.hz).length() < 0.9:
			m.evading = false
			m.hp = m.max_hp
			m.tag = ""
			m.neutral = bool(ed["types"][m.mob_type].get("neutral", false))
			if m.label != null:
				m.label.modulate = main.elites.name_color(m)
			m.dmg = float(m.ex.get("base_dmg", m.dmg))
			if m.ex.get("add", false):
				# a summoned guard crumbles once its fight is over
				m.dead = true
				m.respawn_at = now
				if m.label != null:
					m.label.visible = false
			m.ex = {"base_dmg": m.dmg, "add": m.ex.get("add", false), "tough": m.ex.get("tough", false),
				"risen": m.ex.get("risen", false), "no_xp": m.ex.get("no_xp", false), "no_omen": m.ex.get("no_omen", false)}
		return
	for e in m.threat.keys():
		if e.dead:
			m.threat.erase(e)
	if m.threat.is_empty():
		if m.tag != "" and now - m.combat_t > 3.0:
			m.tag = ""
			if m.label != null:
				m.label.modulate = main.elites.name_color(m)
		if not m.neutral and not P.dead:
			m.scan -= dt
			if m.scan <= 0.0:
				m.scan = 0.3
				var r: float = clampf(rf("aggro_base", 8) + (power(m.lv) - power(P.lv)) * rf("aggro_per_level", 1.3), rf("aggro_min", 3.5), rf("aggro_max", 13)) * main.omens.senses()
				if dist(m, P) < r and not near_fort(P.x, P.z):
					add_threat(m, P, 1.0)
					voice(m, "aggro")
					for o in mobs:
						if o != m and alive(o) and not o.neutral and o.threat.is_empty() and dist(o, m) < rf("link_range", 6) * main.omens.senses():
							add_threat(o, P, 1.0)
					return
		m.wander_t -= dt
		var lead = _pack_leader(m)
		if lead != null and lead.has_target and not lead.dead and lead.threat.is_empty():
			# Pack animals trail their leader and spread round where it is heading (green-area thread).
			var a: float = float(m.ex.get("pack_a", 0.0))
			var px: float = lead.tx + sin(a) * 2.2
			var pz: float = lead.tz + cos(a) * 2.2
			if Vector2(px - m.tx, pz - m.tz).length() > 0.8 or not m.has_target:
				m.tx = px
				m.tz = pz
				m.has_target = wd.walkable(px, pz, 0.4)
			m.wander_t = maxf(m.wander_t, 1.0)
		elif m.wander_t <= 0.0:
			m.wander_t = rng.randf_range(4.0, 10.0)
			var rr := 8.0 if lead == null else 10.0
			m.tx = m.hx + rng.randf_range(-rr, rr)
			m.tz = m.hz + rng.randf_range(-rr, rr)
			m.has_target = wd.walkable(m.tx, m.tz, 0.4)
		if m.has_target:
			if main._move_toward(m, m.tx, m.tz, rf("walk_speed", 1.6), dt):
				m.has_target = false
		if m.hp < m.max_hp:
			m.hp = minf(m.max_hp, m.hp + m.max_hp * rf("regen_out_of_combat", 0.1) * dt)
		return
	var tgt = null
	var best := -1.0
	for e in m.threat:
		if float(m.threat[e]) > best:
			best = float(m.threat[e])
			tgt = e
	if Vector2(m.x - m.hx, m.z - m.hz).length() > rf("leash_distance", 45) or near_fort(m.x, m.z) or m.chase_stuck > 3.0 \
			or (tgt == P and wd.in_crypt(P.x, P.z) and near_fort(P.x, P.z)):   # nothing waits at a camp's gate, or shoots in
		m.evading = true
		m.threat.clear()
		m.chase_stuck = 0.0
		m.has_target = false
		float_text(m, "Evade", Color.WHITE)
		if P.auto == m:
			P.auto = null
		return
	if stunned(m):
		if m.ex.has("mv_cur"):
			_move_end(m)
		return
	if not m.elite.is_empty():
		main.elites.tick(m, tgt, dt)
	var reach: float = 1.4 + m.r + 0.5
	var d := dist(m, tgt)
	if _mob_moves(m, tgt, d, reach, dt):
		return
	if d > reach:
		if not rooted(m):
			var ox: float = m.x
			var oz: float = m.z
			var to := Vector2(tgt.x, tgt.z)
			if not tgt.up and not m.up:   # the watchtower's stairs have waypoints of their own
				to = Detour.toward(wd, m, to, dt)
			main._move_toward(m, to.x, to.y, m.speed * speed_mult(m), dt, tgt.up)
			if Vector2(m.x - ox, m.z - oz).length() < m.speed * speed_mult(m) * dt * 0.3:
				m.chase_stuck += dt
			else:
				m.chase_stuck = 0.0
	else:
		m.chase_stuck = 0.0
		m.face = lerp_angle(m.face, atan2(tgt.x - m.x, tgt.z - m.z), minf(1.0, dt * 10.0))
	_spread(m, dt)
	m.swing -= dt * main.omens.pace(m)
	if d <= reach + 0.3 and m.swing <= 0.0:
		m.swing = m.swing_time
		m.atk_t = SWING_ANIM
		deal(m, tgt, m.dmg * rng.randf_range(0.85, 1.1))


# ---------------- creature special moves ----------------
## enemies.json types[...]["moves"]: gore (rush from range and hit hard), rend (a bite that bleeds),
## slam (a marked circle on the ground that hurts whoever is still in it when it lands) and
## howl (once, at low health: nearby pack members join in and hit harder). Returns true while a
## move is under way, so the creature does nothing else.
func _mob_moves(m, tgt, d: float, reach: float, dt: float) -> bool:
	var td: Dictionary = ed["types"].get(m.mob_type, {})
	var moves: Array = td.get("moves", [])
	if moves.is_empty():
		return false
	var cds: Dictionary = m.ex.get("mv_cd", {})
	m.ex["mv_cd"] = cds
	for k in cds.keys():
		cds[k] = float(cds[k]) - dt
	if m.ex.has("mv_cur"):
		return _move_step(m, tgt, dt)
	for mv in moves:
		var kind := str(mv.get("kind", ""))
		if float(cds.get(kind, float(mv.get("first", 2.0)))) > 0.0:
			if not cds.has(kind):
				cds[kind] = float(mv.get("first", 2.0))
			continue
		var start := false
		match kind:
			"gore":
				start = d > float(mv.get("min_range", 5.0)) and d < float(mv.get("max_range", 16.0))
			"rend", "slam":
				start = d <= reach + 0.3
			"howl":
				start = not m.ex.get("howled", false) and m.hp / maxf(m.max_hp, 1.0) <= float(mv.get("at", 0.5))
		if not start:
			continue
		cds[kind] = float(mv.get("cooldown", 10.0))
		m.ex["mv_cur"] = {"kind": kind, "t": 0.0, "mv": mv, "x": tgt.x, "z": tgt.z}
		_move_begin(m, tgt, mv)
		return true
	return false


func _move_begin(m, tgt, mv: Dictionary) -> void:
	var kind := str(mv["kind"])
	if mv.has("say") and _near_player(m):
		float_text(m, str(mv["say"]), Color("#ffb35a"))
	match kind:
		"slam":
			# The warning circle on the ground; it fills in until the blow lands.
			var r := float(mv.get("radius", 4.0))
			var ring := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = 0.05
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(Comfort.ground(Color(1.0, 0.25, 0.15)), 0.18)
			mat.no_depth_test = false
			cm.material = mat
			ring.mesh = cm
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.position = Vector3(m.x, wd.wet_y(m.x, m.z) + 0.06, m.z)
			main.world_root.add_child(ring)
			var tw: Tween = main.create_tween()
			tw.tween_property(mat, "albedo_color:a", 0.5, float(mv.get("windup", 1.2)))
			m.ex["mv_cur"]["ring"] = ring
		"howl":
			m.ex["howled"] = true
			voice(m, "aggro")
			fx(m, Color("#ffb35a"), 6.0)
			for o in mobs:
				if o != m and alive(o) and o.mob_type in (mv.get("calls", [m.mob_type]) as Array) and dist(o, m) < float(mv.get("radius", 18.0)):
					add_threat(o, tgt, 1.0)
					o.dmg = float(o.ex.get("base_dmg", o.dmg)) * float(mv.get("mult", 1.25))
			m.dmg = float(m.ex.get("base_dmg", m.dmg)) * float(mv.get("mult", 1.25))


func _move_step(m, tgt, dt: float) -> bool:
	var cur: Dictionary = m.ex["mv_cur"]
	var mv: Dictionary = cur["mv"]
	cur["t"] = float(cur["t"]) + dt
	var t: float = cur["t"]
	match str(cur["kind"]):
		"gore":
			var wind := float(mv.get("windup", 0.6))
			m.face = lerp_angle(m.face, atan2(tgt.x - m.x, tgt.z - m.z), minf(1.0, dt * 10.0))
			if t < wind:
				return true
			var reach: float = 1.4 + m.r + 0.5
			if dist(m, tgt) <= reach + 0.2:
				cause = {"move": "Charge", "tip": "It lowers its head before it charges. Step to the side."}
				deal(m, tgt, m.dmg * float(mv.get("mult", 1.6)))
				if tgt == main.P:
					main.shake(0.12)
				_move_end(m)
				return true
			if t > wind + 1.6:
				_move_end(m)
				return false
			m.moving = true
			main._move_toward(m, tgt.x, tgt.z, m.speed * float(mv.get("speed", 3.2)), dt, tgt.up)
			attacks.wake(m)
			return true
		"rend":
			if t < float(mv.get("windup", 0.3)):
				return true
			m.atk_t = SWING_ANIM
			cause = {"move": "Bite"}
			var hit := deal(m, tgt, m.dmg * float(mv.get("mult", 1.2)))
			if hit > 0 and alive(tgt):
				var dur := float(mv.get("dur", 6.0))
				buff(tgt, {"id": "bleed_" + str(m.mob_type), "status": "bleed", "dur": dur, "dot": m.dmg * float(mv.get("bleed", 0.25)), "tick": 2.0, "acc": 0.0, "src": m, "thr": 0.0})
				if tgt == main.P:
					hud.chat("sys", m.name + "'s bite leaves you bleeding.")
			m.swing = m.swing_time
			_move_end(m)
			return true
		"slam":
			var wind2 := float(mv.get("windup", 1.2))
			if t < wind2:
				return true
			m.atk_t = SWING_ANIM
			var r := float(mv.get("radius", 4.0))
			attacks.land(str(mv.get("look", "stone")), {"shape": "circle", "radius": r}, Vector3(m.x, m.y, m.z))
			for e in [main.P] + main.party.members() if main.party != null and main.party.has_method("members") else [main.P]:
				if alive(e) and dist(e, m) <= r:
					cause = {"move": slam_name(m), "marked": wind2, "tip": "Step out of the circle."}
					deal(m, e, m.dmg * float(mv.get("mult", 2.2)))
					if e == main.P:
						main.shake(0.15)
			m.swing = m.swing_time
			_move_end(m)
			return true
	_move_end(m)
	return false


## What the warning and the death window call this creature's ground slam ("name" in enemies.json).
func slam_name(m) -> String:
	for mv in ed["types"].get(m.mob_type, {}).get("moves", []):
		if str(mv.get("kind", "")) == "slam":
			return str(mv.get("name", "Ground Slam"))
	return "Ground Slam"


func _move_end(m) -> void:
	var cur: Dictionary = m.ex.get("mv_cur", {})
	if cur.has("ring") and is_instance_valid(cur["ring"]):
		(cur["ring"] as Node3D).queue_free()
	m.ex.erase("mv_cur")


# ---------------- bosses: see boss_fights.gd ----------------
func yell(m, text: String) -> void:
	hud.chat("yell", m.name + " yells: " + text)
	if m.bubble != null:
		m.bubble.text = text
		m.bubble.visible = true
