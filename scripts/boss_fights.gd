extends RefCounted
## The scripted boss fights (data/bosses.json), one per crypt floor, each in the closed room
## barrow.json lists under "arenas". A boss waits in its room until the player walks in; the gate
## shuts behind them and opens again when one side has fallen. A dead player sets the fight back.
##
## combat.gd leaves everything a boss does to this file (_mob_ai asks owns()). While a boss acts,
## m.ex["act"] = {"anim", "t", "hit", "len"} and m.ex["pose"] tell models.act_pose what to show.
## Attacks are drawn on the ground as marks before they land; dodge() walks companions out of them.

const ChainFall = preload("res://scripts/chain_fall.gd")
const ChainLash = preload("res://scripts/chain_lash.gd")
const REEL := 24.0     # metres a second someone on the hook is dragged
const LAND := 2.6      # metres in front of the boss they are dropped
const SOON := 1.35   # how long before a marked blow lands someone standing in it moves
const PLAN := 2.2    # how far ahead they look for where to go

var main
var cb
var wd
var rules := {}
var data := {}
var arenas := {}          # boss type -> its entry of barrow.json "arenas"
var active: Array = []    # the bosses fighting right now
var rng := RandomNumberGenerator.new()
var pushes: Array = []    # {"e", "dx", "dz", "t"}: whoever is being thrown or hauled across the floor
var bar: Control          # boss_bar.gd
var warning: Control      # attack_warning.gd
var chains := {}          # boss type -> the weights hung over its room (chain_fall.gd)
var lashes := {}          # boss type -> the hook and chains it throws and swings (chain_lash.gd)
var gates := {}           # boss type -> the gate's Node3D while it is shut
const Comfort = preload("res://scripts/comfort.gd")
var _mark_sh: Shader
var _wipe_t := 0.0
var locks                 # boss_locks.gd: the sealed doors that wait for each boss's quest


func setup(main_ref) -> void:
	main = main_ref
	cb = main.combat
	wd = main.wd
	rng.randomize()
	var d: Dictionary = cb._load("res://data/bosses.json")
	rules = d.get("rules", {})
	data = d.get("bosses", {})
	for a in wd.cr.get("arenas", []):
		arenas[str(a["boss"])] = a
	locks = preload("res://scripts/boss_locks.gd").new()
	locks.setup(main, self, d)
	_mark_sh = load("res://assets/shaders/danger_mark.gdshader")
	if main.hud != null and main.hud.game_box != null:
		bar = preload("res://scripts/boss_bar.gd").new()
		bar.fights = self
		main.hud.game_box.add_child(bar)
		warning = preload("res://scripts/attack_warning.gd").new()
		warning.fights = self
		warning.main = main
		main.hud.game_box.add_child(warning)


## Whether this creature is run from here instead of by combat.gd's ordinary creature brain.
func owns(m) -> bool:
	return data.has(m.mob_type) or bool(cb.ed["types"].get(m.mob_type, {}).get("object", false)) or m.ex.get("echo", false)


func busy() -> bool:
	return not active.is_empty()


func in_arena(m, x: float, z: float, inset := 0.0) -> bool:
	var a: Dictionary = m.ex.get("arena", {})
	if a.is_empty():
		return true
	var tx: float = x / wd.C - wd.CT0
	var tz: float = z / wd.C - wd.CZ0
	return tx >= float(a["x"]) + inset and tx <= float(a["x"]) + float(a["w"]) - inset and tz >= float(a["y"]) and tz <= float(a["y"]) + float(a["h"]) - inset


## A point of the arena, [across, down] from 0 to 1. Without an arena: round the boss.
func _spot(m, uv: Array) -> Vector2:
	var a: Dictionary = m.ex.get("arena", {})
	var p: Vector2
	if a.is_empty():
		p = Vector2(m.hx + (float(uv[0]) - 0.5) * 16.0, m.hz + (float(uv[1]) - 0.5) * 12.0)
	else:
		p = Vector2((wd.CT0 + float(a["x"]) + float(uv[0]) * float(a["w"])) * wd.C, (wd.CZ0 + float(a["y"]) + float(uv[1]) * float(a["h"])) * wd.C)
	return _open_near(p)


func _open_near(p: Vector2, r := 0.6) -> Vector2:
	if wd.walkable(p.x, p.y, r):
		return p
	for ring in range(1, 9):
		for k in 12:
			var a := TAU * k / 12.0
			var q := p + Vector2(cos(a), sin(a)) * ring * 0.9
			if wd.walkable(q.x, q.y, r):
				return q
	return p


# ---------------- the boss's own time ----------------
func tick(dt: float) -> void:
	_wipe_t = maxf(0.0, _wipe_t - dt)
	for m in cb.mobs.duplicate():
		if data.has(m.mob_type) and not m.ex.get("echo", false):
			if m.dead:
				if active.has(m):
					_won(m)
			elif active.has(m):
				_hang(m)
				_fight(m, dt)
				_float(m, dt)
			else:
				_hang(m)
				_wait(m, dt)
	for m in active.duplicate():
		if not cb.mobs.has(m):   # the player is on another floor
			if m.dead:
				_close(m)
			else:
				reset(m)
	_shove(dt)
	_hung(dt)
	locks.tick(dt)
	if bar != null:
		bar.show_for(active[0] if busy() else null)
	if warning != null:
		warning.update(dt)


## Waiting in its room, out of reach of anyone who isn't in there with it.
func _wait(m, dt: float) -> void:
	var P = main.P
	if not m.ex.has("scaled"):
		m.ex["scaled"] = true
		main.crypt._floor_toughness(m)
		var b: Dictionary = data[m.mob_type]
		# Nick, Dec 24: every boss much stronger than its own numbers say (bosses.json rules "harder")
		var hard: Dictionary = rules.get("harder", {})
		m.max_hp = roundf(m.max_hp * float(b.get("hp", 1.0)) * float(hard.get("hp", 1.0)))
		m.hp = m.max_hp
		m.dmg *= float(b.get("dmg", 1.0)) * float(hard.get("dmg", 1.0))
		m.ex["base_dmg"] = m.dmg
		m.ex["plain_dmg"] = m.dmg
		m.ex["full_hp"] = m.max_hp
		m.ex["plain_armor"] = m.armor
		m.ex["pose"] = str(b.get("pose", ""))
		var a: Dictionary = arenas.get(m.mob_type, {})
		if not a.is_empty():
			var c: Vector3 = wd.ct(float(a["x"]) + float(a["w"]) * 0.5, float(a["y"]) + float(a["h"]) * 0.5)
			if Vector2(m.hx - c.x, m.hz - c.z).length() < float(a["w"]) * wd.C:
				m.ex["arena"] = a
				m.x = m.hx
				m.z = m.hz
				m.face = 0.0
				m.evading = true   # nothing reaches it through the open gate
	m.moving = false
	if m.ex.has("arena") and data[m.mob_type].has("seat"):
		_seat(m, 1.0, 1.0)
	m.hp = minf(m.max_hp, m.hp + m.max_hp * 0.3 * dt)
	if P == null or P.dead or _wipe_t > 0.0:
		return
	if m.ex.has("arena"):
		# one that comes back while the player stands in its room lets them leave first
		var here := in_arena(m, P.x, P.z, 1.6)
		if not m.ex.has("shy"):
			m.ex["shy"] = here and cb.now > 5.0 and m.ex.get("again", false)
		if not here:
			m.ex["shy"] = false
		elif not m.ex["shy"]:
			_start(m)
	elif not m.threat.is_empty():
		_start(m)


func _start(m) -> void:
	var b: Dictionary = data[m.mob_type]
	var P = main.P
	var n := 0
	for e in main.party.members():
		if e.dead:
			continue
		n += 1
		if m.ex.has("arena") and not in_arena(m, e.x, e.z, 0.6):
			main.party._bring(e)
	m.evading = false
	# Nick, Dec 24: each of the floor's braziers still cold makes the boss stronger (crypt.gd boss_mult).
	# The gate shuts now and no brazier stands in a boss room, so this can't change during the fight.
	var k := _cold_mult(m)
	m.ex["cold_mult"] = k
	m.ex["base_dmg"] = float(m.ex.get("plain_dmg", m.ex["base_dmg"])) * k
	m.dmg = m.ex["base_dmg"]
	m.armor = float(m.ex.get("plain_armor", m.armor)) * k
	m.max_hp = roundf(float(m.ex["full_hp"]) * k * (1.0 + float(rules.get("party_hp", 0.45)) * n))
	m.hp = m.max_hp
	m.ex["st"] = {"phase": -1, "todo": [], "cds": {}, "gap": 1.5, "marks": [], "pools": [], "adds": [], "objects": [], "haste": 1.0, "power": 1.0, "t": 0.0,
		"intro": float(b.get("intro_secs", rules.get("intro", 2.6))) if m.ex.has("arena") else 0.0, "stun_ok": 0.0, "hurt": 0.0, "hp0": m.hp}
	active.append(m)
	cb.add_threat(m, P, 1.0)
	_gate(m, true)
	var d: Dictionary = cb.ed["types"][m.mob_type]
	if m.ex.has("arena"):
		main.hud.banner(m.name, str(b.get("intro", "")))
		if b.has("seat"):
			m.ex["st"]["rise"] = 0.0
		else:
			# one that floats weeps on for a moment before it rises
			m.ex["act"] = {"anim": "raise", "t": -float(b.get("float", {}).get("wake", 0.0)), "hit": 1.2, "len": 2.4}
		main.sfx("aggro")
		main.shake(0.12)
	if d.has("aggro_yell"):
		cb.yell(m, str(d["aggro_yell"]))
	cb.voice(m, "aggro")


## How much stronger the boss fights for its floor's cold braziers (1.0 outside the crypt's arenas).
func _cold_mult(m) -> float:
	if not m.ex.has("arena") or main.crypt == null:
		return 1.0
	return main.crypt.boss_mult(int(m.ex["arena"]["level"]))


## Everything the fight put into the room goes away again, and the gate opens.
func _close(m) -> void:
	active.erase(m)
	var st: Dictionary = m.ex.get("st", {})
	for mk in st.get("marks", []) + st.get("pools", []):
		_drop(mk)
	for a in st.get("adds", []) + st.get("objects", []):
		if not a.dead:
			_crumble(a)
	if st.get("dark", false):
		_lights(m, true)
	if chains.has(m.mob_type):
		chains[m.mob_type].rest()
	m.ex.erase("st")
	m.ex.erase("act")
	if float(m.ex.get("walk", 0.0)) > 0.0:
		_seat(m, 0.0, 0.0)      # what is left of it lies where it can be reached
	if m.dead and data[m.mob_type].has("float"):
		_come_down(m)
	else:
		m.ex["lift"] = 0.0
	m.ex.erase("under")
	m.ex["pose"] = str(data[m.mob_type].get("pose", "")) if not m.dead else ""
	_glow(m, false)
	pushes.clear()
	main.P.buffs = main.P.buffs.filter(func(b): return not b["id"] in ["wound", "boss_hook"])
	_gate(m, false)
	if m.bubble != null:
		m.bubble.visible = false


func _won(m) -> void:
	_close(m)
	main.shake(0.2)
	main.sfx("victory")


## The player fell or got away: the boss goes back to its place, whole again.
func reset(m) -> void:
	_close(m)
	_wipe_t = 3.0
	m.threat.clear()
	m.buffs = []
	m.tag = ""
	m.max_hp = float(m.ex.get("full_hp", m.max_hp))
	m.hp = m.max_hp
	m.ex["base_dmg"] = float(m.ex.get("plain_dmg", m.ex.get("base_dmg", m.dmg)))
	m.dmg = float(m.ex.get("base_dmg", m.dmg))
	m.armor = float(m.ex.get("plain_armor", m.armor))
	m.ex.erase("cold_mult")
	m.ex.erase("enraged")
	m.x = m.hx
	m.z = m.hz
	m.face = 0.0
	m.evading = m.ex.has("arena")
	if m.label != null:
		m.label.modulate = Color.WHITE
	for e in [main.P] + main.party.members():
		if e.target == m:
			e.target = null
		if e.auto == m:
			e.auto = null
		e.foe = null


func _fight(m, dt: float) -> void:
	var P = main.P
	var st: Dictionary = m.ex["st"]
	if P.dead or not in_arena(m, P.x, P.z, -1.5):
		reset(m)
		return
	m.moving = false
	st["t"] = float(st["t"]) + dt
	st["dt"] = dt
	P.combat_t = cb.now
	m.combat_t = cb.now
	_pools(m, st, dt)
	_things(m, st, dt)
	_ward(m, st, dt)
	if not active.has(m) or P.dead:
		return
	if float(st["intro"]) > 0.0:
		st["intro"] = float(st["intro"]) - dt
		if st.has("rise"):
			if _rise(m, st, dt):
				st.erase("rise")
			return
		m.face = lerp_angle(m.face, atan2(P.x - m.x, P.z - m.z), minf(1.0, dt * 4.0))
		_act_time(m, dt)
		return
	if _held(m, st, dt):
		return
	_marks(m, st, dt)
	if not active.has(m) or m.dead or P.dead:
		return
	for k in st["cds"]:
		st["cds"][k] = float(st["cds"][k]) - dt
	_fixate_time(st, dt)
	var tgt = _target(m)
	if st.has("cur"):
		_step(m, st, tgt, dt)
		return
	m.ex.erase("act")
	# a new phase waits for the attack under way to finish
	var phases: Array = data[m.mob_type]["phases"]
	var frac: float = m.hp / maxf(m.max_hp, 1.0)
	if st["todo"].is_empty() and int(st["phase"]) + 1 < phases.size() and frac <= float(phases[int(st["phase"]) + 1]["at"]):
		_enter(m, st, int(st["phase"]) + 1)
	if not st["todo"].is_empty():
		if not _do(m, st, tgt, dt):
			return
		st["todo"].pop_front()
		st.erase("step")
		st["gap"] = 1.2
		return
	if _fixate(m, st):
		tgt = _target(m)
	st["gap"] = float(st["gap"]) - dt * float(st["haste"])
	if float(st["gap"]) <= 0.0 and _choose(m, st, tgt, phases[maxi(0, int(st["phase"]))].get("moves", [])):
		return
	_melee(m, st, tgt, dt)


# ---------------- a boss that floats (bosses.json "float") ----------------
## Nick, Dec 25: Mother Wrack weeps on the ground until someone comes, then hangs in the air. Keeps her
## (and her echoes, so nothing tells them apart) "up" metres off the floor, higher for a move with "rise",
## and lets her drop when she is staggered. "pose" is how she hangs between attacks.
func _float(m, dt: float) -> void:
	var f: Dictionary = data[m.mob_type].get("float", {})
	if f.is_empty() or not active.has(m) or not m.ex.has("st"):
		return
	var st: Dictionary = m.ex["st"]
	var cur: Dictionary = st.get("cur", {})
	if str(cur.get("kind", "")) == "dive":
		return            # _dive has her
	var act: Dictionary = m.ex.get("act", {})
	var asleep: bool = float(st["intro"]) > 0.0 and float(act.get("t", 1.0)) < 0.0
	var down: bool = str(m.ex.get("pose", "")) == "stagger"
	var want := 0.0 if asleep or down else float(cur.get("mv", {}).get("rise", f["up"]))
	if str(cur.get("kind", "")) == "charge" and float(cur["t"]) >= float(cur["wind"]):
		want = minf(want, 0.4)      # down at them, along the floor
	st["up"] = move_toward(float(st.get("up", 0.0)), want, dt * (5.0 if down else 1.1 + absf(want - float(st.get("up", 0.0))) * 2.0))
	if str(m.ex.get("pose", "")) == "" and not asleep or str(m.ex.get("pose", "")) == str(data[m.mob_type].get("pose", "")) and not asleep:
		m.ex["pose"] = str(f["pose"])
	m.ex["lift"] = _bob(float(st["up"]), float(st["t"]))
	for o in st["objects"]:
		if o.ex.get("echo", false) and not o.dead:
			o.ex["lift"] = _bob(float(st["up"]), float(st["t"]) + o.x * 1.7)


func _bob(up: float, t: float) -> float:
	return up + 0.09 * sin(t * 1.7) * minf(up, 1.0)


## A floating boss that dies sinks to the floor as it falls.
func _come_down(m) -> void:
	var from := maxf(0.0, float(m.ex.get("lift", 0.0)))
	m.ex["lift"] = from
	if m.m.get("boss") != null:
		m.m["boss"].pull = {}
	var tw: Tween = main.create_tween()
	tw.tween_method(func(v: float): m.ex["lift"] = v, from, 0.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Down through the water, then up out of it under someone's feet, once for every mark the move laid.
func _dive(m, st: Dictionary, cur: Dictionary) -> void:
	const DEEP := -3.8
	var t: float = cur["t"]
	var own: Array = cur["own"]
	var sink := float(cur["mv"].get("sink", 0.8))
	if t < sink:
		m.ex["lift"] = lerpf(float(cur["up"]), DEEP, smoothstep(0.15, 1.0, t / sink))
		if not cur.get("in", false) and float(m.ex["lift"]) < 0.0:
			cur["in"] = true
			_splash(m.x, m.z, 1.0)
	else:
		m.ex["lift"] = DEEP
		for i in own.size():
			var w: Dictionary = own[i]
			var a: float = t - float(w["secs"])
			if a < -0.2 or not w["shown"] or (i < own.size() - 1 and a > 0.65):
				continue
			if not w.get("up", false):
				w["up"] = true
				m.x = float(w["x"])
				m.z = float(w["z"])
				m.face = atan2(main.P.x - m.x, main.P.z - m.z)
				m.ex["act"] = {"anim": "erupt", "t": 0.0, "hit": 0.25, "len": 0.85}
				_splash(m.x, m.z, 2.2)
			var top := 1.5
			m.ex["lift"] = lerpf(DEEP, top, smoothstep(-0.2, 0.1, a))
			if i < own.size() - 1:
				m.ex["lift"] = lerpf(float(m.ex["lift"]), DEEP, smoothstep(0.3, 0.65, a))
			st["up"] = float(m.ex["lift"])
	m.evading = float(m.ex["lift"]) < -1.5
	m.ex["under"] = m.evading


## Black water thrown up from the floor.
func _splash(x: float, z: float, size: float) -> void:
	main.sfx("gust", 0.6)
	if Vector2(x - main.P.x, z - main.P.z).length() > 45.0:
		return
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.34)
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.vertex_color_use_as_albedo = true
	mt.albedo_texture = cb._flash_tex()
	q.material = mt
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = roundi(26 * size)
	p.lifetime = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.5 * size
	p.emission_ring_inner_radius = 0.1
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 24.0
	p.gravity = Vector3(0, -11.0, 0)
	p.initial_velocity_min = 1.6 * size
	p.initial_velocity_max = 3.4 * size
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.7
	var g := Gradient.new()
	g.set_color(0, Color(0.36, 0.62, 0.55, 0.8))
	g.set_color(1, Color(0.05, 0.12, 0.11, 0.0))
	p.color_ramp = g
	p.position = Vector3(x, wd.wet_y(x, z) + 0.05, z)
	main.world_root.add_child(p)
	p.emitting = true
	var tw: Tween = main.create_tween()
	tw.tween_interval(1.4)
	tw.tween_callback(p.queue_free)


func _target(m):
	var tgt = main.P
	var best := -1.0
	for e in m.threat.keys():
		if e.dead:
			m.threat.erase(e)
		elif float(m.threat[e]) > best:
			best = float(m.threat[e])
			tgt = e
	var fix: Dictionary = m.ex.get("st", {}).get("fix", {})
	if not fix.is_empty() and not fix["on"].dead:
		return fix["on"]
	return tgt


# ---------------- turning on someone else (bosses.json "fixate") ----------------
## Now and then such a boss leaves whoever holds it and goes for another of the party for a few seconds,
## whatever their threat. "first": seconds into the fight, "every": seconds from one turn to the next,
## "secs": how long it lasts. Fighting alone, it never happens.
func _fixate_time(st: Dictionary, dt: float) -> void:
	if st.has("fix_in"):
		st["fix_in"] = float(st["fix_in"]) - dt
	if not st.get("fix", {}).is_empty():
		st["fix"]["left"] = float(st["fix"]["left"]) - dt
		if float(st["fix"]["left"]) <= 0.0 or st["fix"]["on"].dead:
			st["fix"] = {}


## Starts a turn when one is due. Only called between a boss's moves and scripted steps, so it never cuts
## one short. True when it has just turned.
func _fixate(m, st: Dictionary) -> bool:
	var f: Dictionary = data[m.mob_type].get("fixate", {})
	if f.is_empty():
		return false
	if not st.has("fix_in"):
		st["fix_in"] = float(f["first"])
	if float(st["fix_in"]) > 0.0:
		return false
	var held = _target(m)
	var others: Array = ([main.P] + main.party.members()).filter(func(e): return e != held and not e.dead and in_arena(m, e.x, e.z, 0.6))
	if others.is_empty():
		return false
	var on = others[rng.randi() % others.size()]
	st["fix"] = {"on": on, "left": float(f["secs"])}
	st["fix_in"] = float(f["every"])
	cb.float_text(m, "Turns on %s!" % ("you" if on == main.P else str(on.name)), Color("#ff8a5a"), true)
	cb.voice(m, "aggro")
	return true


## Whether this character has beaten the boss before: its stair down is open for good.
func beaten(m) -> bool:
	return main.crypt != null and main.crypt.deep["seals"].has(str(m.mob_type))


## Whether the things in the room keep the boss from any harm (combat.gd deal).
func warded(m) -> bool:
	return m.ex.get("st", {}).get("warded", false)


## Nick, Dec 24: the first time Vurn is fought nothing hurts him while a bone heap stands ("ward":
## "first" on the step that raises them), so they have to be broken. Once he has been beaten the ward
## is gone and he can be rushed. A thread of light from each heap to him shows where it comes from.
func _ward(m, st: Dictionary, dt: float) -> void:
	var by: Array = st["objects"].filter(func(o): return not o.dead and o.ex.get("does", {}).get("ward", "") == "first") if not beaten(m) else []
	var on := not by.is_empty()
	if on != warded(m):
		st["warded"] = on
		st["thread"] = 0.0
		_glow(m, on)
		if on:
			cb.float_text(m, "Warded", Color("#8fe8ff"), true)
		else:
			m.buffs = m.buffs.filter(func(b): return b["id"] != "ward")
			cb.float_text(m, "The ward breaks", Color("#ffd36b"), true)
			main.sfx("gust")
	if not on:
		return
	if not m.buffs.any(func(b): return b["id"] == "ward"):
		cb.buff(m, {"id": "ward", "dur": 600.0, "name": "Song of the Heaps", "icon": ["shield", 200, "hold_line"],
			"text": "Nothing can hurt him while a bone heap stands."})
	st["thread"] = float(st["thread"]) - dt
	if float(st["thread"]) <= 0.0:
		st["thread"] = 1.4
		for o in by:
			cb.bolt_fx(o, m, Color(str(data[m.mob_type]["color"])))


## A stun stops a boss short, but not for long and not again right away. Freezing already leaves
## bosses on their feet (caster_talents.gd). Roots hold it as they hold anything.
func _held(m, st: Dictionary, _dt: float) -> bool:
	if not cb.stunned(m):
		st["stunned"] = false
		return false
	if not st.get("stunned", false):
		if cb.now < float(st["stun_ok"]):
			for b in m.buffs:
				b.erase("stun")
			cb.float_text(m, "Shrugs it off", Color.WHITE)
			return false
		st["stunned"] = true
		st["stun_from"] = cb.now
		st["stun_ok"] = cb.now + float(rules.get("stun_every", 14))
	if cb.now - float(st["stun_from"]) > float(rules.get("stun_max", 1.5)):
		for b in m.buffs:
			b.erase("stun")
		st["stunned"] = false
		return false
	st["broke"] = true   # stops an eating boss, see "eat"
	return true


func _melee(m, st: Dictionary, tgt, dt: float) -> void:
	if st.has("swipe"):       # one that hangs in a pose needs its plain blow shown as a move
		st["swipe"] = float(st["swipe"]) + dt
		if float(st["swipe"]) < 0.6:
			m.ex["act"] = {"anim": "swipe", "t": st["swipe"], "hit": 0.14, "len": 0.6}
		else:
			st.erase("swipe")
	var reach: float = 1.9 + m.r
	var d: float = cb.dist(m, tgt)
	if d > reach:
		if not cb.rooted(m):
			main._move_toward(m, tgt.x, tgt.z, m.speed * cb.speed_mult(m), dt)
	else:
		m.face = lerp_angle(m.face, atan2(tgt.x - m.x, tgt.z - m.z), minf(1.0, dt * 8.0))
	m.swing -= dt * float(st["haste"])
	if d <= reach + 0.4 and m.swing <= 0.0:
		m.swing = m.swing_time
		m.atk_t = cb.SWING_ANIM
		if data[m.mob_type].has("float"):
			st["swipe"] = 0.0
		cb.deal(m, tgt, m.dmg * float(rules["swing"]) * rng.randf_range(0.85, 1.1))


# ---------------- phases ----------------
func _enter(m, st: Dictionary, n: int) -> void:
	var ph: Dictionary = data[m.mob_type]["phases"][n]
	st["phase"] = n
	st["todo"] = ph.get("do", []).duplicate()
	st["haste"] = float(ph.get("haste", 1.0))
	if ph.has("power"):
		st["power"] = float(st["power"]) * float(ph["power"])
		m.dmg = float(m.ex["base_dmg"]) * float(st["power"])
		m.ex["enraged"] = true
	if ph.has("say"):
		if ph.get("tell", false):
			main.hud.chat("sys", str(ph["say"]))
			main.hud.banner(str(ph["say"]), "")
		else:
			cb.yell(m, str(ph["say"]))
		cb.voice(m, "aggro")
		cb.fx(m, Color(str(data[m.mob_type].get("color", "#ff6a3a"))), 5.0)
	if ph.has("hint"):
		_hint(st, str(ph["hint"]))
	for id in ph.get("moves", []):
		if not st["cds"].has(id):
			st["cds"][id] = float(data[m.mob_type]["moves"][id].get("first", 3.0))


## A word of advice under the boss bar, only the first few times it could help.
func _hint(st: Dictionary, text: String) -> void:
	st["hint"] = text
	st["hint_t"] = cb.now + 4.5


## One step of a phase's "do" list. Returns true when it is finished.
func _do(m, st: Dictionary, tgt, dt: float) -> bool:
	var s: Dictionary = st["todo"][0]
	var fresh := not st.has("step")
	if fresh:
		st["step"] = {"t": 0.0, "hp": m.hp}
		if s.has("hint"):
			_hint(st, str(s["hint"]))
	var now: Dictionary = st["step"]
	now["t"] = float(now["t"]) + dt
	var t: float = now["t"]
	if s.has("go"):
		var p := _spot(m, s["go"])
		return main._move_toward(m, p.x, p.y, m.speed * 1.5, dt) or t > 5.0
	if s.has("sit"):
		return _go_up(m, st, dt) if s["sit"] else _rise(m, st, dt)
	if s.has("summon"):
		for uv in s["at"]:
			_summon(m, st, str(s["summon"]), _spot(m, uv))
		return true
	if s.has("object"):
		for uv in s["at"]:
			var o = _summon(m, st, str(s["object"]), _spot(m, uv), true)
			o.ex["does"] = s
			o.ex["born"] = cb.now
			o.ex["next"] = cb.now + float(s.get("every", {}).get("first", 0.0))
		return true
	if s.has("lights"):
		_lights(m, str(s["lights"]) != "out")
		return true
	if s.has("move"):
		return not _begin(m, st, tgt, str(s["move"])) or true
	if s.has("fly"):
		return _fly(m, st, s, tgt, t, dt, fresh)
	if s.has("decoys"):
		return _decoys(m, st, s, tgt, t, fresh)
	if s.has("perch"):
		return _perch(m, st, s, tgt, t, fresh)
	return _hold(m, st, s, tgt, t, fresh)


# ---------------- a boss with a throne (bosses.json "seat") ----------------
## Where it is between where it fights and its throne. walk: 0 where it stands to fight, 1 in front of the
## seat. sit: 0 on its feet, 1 sat down. front and seat are metres from its own spot (toward the throne),
## edges how far along the walk each step is, up how high the dais is and on how much higher it sits.
func _seat(m, walk: float, sit: float) -> void:
	var s: Dictionary = data[m.mob_type]["seat"]
	m.ex["walk"] = walk
	m.ex["sit"] = sit
	var gone := walk * float(s["front"])
	m.x = m.hx
	m.z = m.hz - lerpf(gone, float(s["seat"]), sit)
	var lift := 0.0
	for e in s["edges"]:        # a step at a time, taken as it reaches each one
		lift += float(s["up"]) / s["edges"].size() * smoothstep(float(e) - 0.35, float(e) + 0.15, gone)
	m.ex["lift"] = lift + sit * float(s["on"])
	if sit >= 1.0:
		m.face = 0.0


## Gets up and comes down the steps. True once it stands on the floor.
func _rise(m, st: Dictionary, dt: float) -> bool:
	var s: Dictionary = data[m.mob_type]["seat"]
	var up: float = float(st.get("up_t", 0.0)) + dt
	st["up_t"] = up
	m.face = 0.0
	m.ex["pose"] = ""
	if up < float(s["rise"]):
		_seat(m, 1.0, 1.0 - smoothstep(0.0, float(s["rise"]), up))
		return false
	if _walk_seat(m, -1.0, dt):
		return false
	st.erase("up_t")
	return true


## Goes back to its throne, climbs, turns and sits. True once it is down.
func _go_up(m, st: Dictionary, dt: float) -> bool:
	var s: Dictionary = data[m.mob_type]["seat"]
	if not st.has("up_t"):
		# first to the foot of the steps
		if float(m.ex.get("walk", 0.0)) <= 0.0 and not main._move_toward(m, m.hx, m.hz, m.speed * 1.5, dt) and float(st["step"]["t"]) < 5.0:
			return false
		if _walk_seat(m, 1.0, dt):
			m.face = lerp_angle(m.face, PI, minf(1.0, dt * 9.0))
			return false
		st["up_t"] = 0.0
	st["up_t"] = float(st["up_t"]) + dt
	m.moving = false
	m.face = lerp_angle(m.face, 0.0, minf(1.0, dt * 10.0))
	m.ex["pose"] = str(data[m.mob_type].get("pose", ""))
	var k := clampf(float(st["up_t"]) / float(s["turn"]), 0.0, 1.0)
	_seat(m, 1.0, smoothstep(0.0, 1.0, k))
	if k < 1.0:
		return false
	st.erase("up_t")
	return true


## Along the steps, way 1 toward the throne or -1 away. True while there is still some way to go.
func _walk_seat(m, way: float, dt: float) -> bool:
	var s: Dictionary = data[m.mob_type]["seat"]
	var k: float = clampf(float(m.ex.get("walk", 0.0)) + way * float(s["pace"]) * dt / float(s["front"]), 0.0, 1.0)
	_seat(m, k, 0.0)
	m.moving = k > 0.0 and k < 1.0
	m.cur_speed = float(s["pace"])
	return m.moving


## Stands in a pose behind a guard until its helpers (or the things round the room) are broken.
func _hold(m, st: Dictionary, s: Dictionary, tgt, t: float, fresh: bool) -> bool:
	if fresh:
		m.ex["pose"] = str(s["hold"])
		st["name"] = str(s.get("name", ""))
		cb.buff(m, {"id": "guard", "dur": float(s["time"]), "dr": float(s.get("guard", 0.0)), "name": str(s.get("name", "")), "icon": ["shield", 200, "hold_line"],
			"text": "Takes less damage." if float(s.get("guard", 0.0)) > 0.0 else "Its shell is open. It takes more damage."})
	if float(m.ex.get("sit", 0.0)) > 0.0:
		m.face = 0.0           # a throne looks one way
	else:
		m.face = lerp_angle(m.face, atan2(tgt.x - m.x, tgt.z - m.z), 0.05)
	var left := 0
	match str(s.get("until", "time")):
		"adds":
			left = st["adds"].filter(func(a): return not a.dead).size()
		"objects":
			left = st["objects"].filter(func(a): return not a.dead).size()
		_:
			left = 1
	if left > 0 and t < float(s["time"]):
		# it may still throw something from where it stands
		st["gap"] = float(st["gap"]) - float(st["dt"]) * 0.6
		if float(st["gap"]) <= 0.0:
			_choose(m, st, tgt, s.get("moves", []))
		return false
	# what is still standing when the time is up feeds it
	if s.has("feed") and left > 0:
		for o in st["objects"]:
			if not o.dead:
				cb.bolt_fx(o, m, Color(str(data[m.mob_type]["color"])))
				st["power"] = float(st["power"]) + float(s["feed"]["power"])
				m.hp = minf(m.max_hp, m.hp + m.max_hp * float(s["feed"]["heal"]))
				_crumble(o)
		m.dmg = float(m.ex["base_dmg"]) * float(st["power"])
		m.ex["enraged"] = true
		cb.float_text(m, "Stronger", Color("#ff7030"), true)
	m.ex["pose"] = ""
	st.erase("name")
	for b in m.buffs:
		if b["id"] == "guard":
			b["t"] = 0.0
	return true


## The boss and its echoes weep in different corners. Hurting the real one ends it.
func _decoys(m, st: Dictionary, s: Dictionary, tgt, t: float, fresh: bool) -> bool:
	if fresh:
		var at: Array = s["at"].duplicate()
		at.shuffle()
		var own := _spot(m, at.pop_front())
		cb._dust_burst(m, 2.0, 20)
		m.x = own.x
		m.z = own.y
		m.ex["pose"] = str(s["pose"])
		st["name"] = str(s["name"])
		for uv in at:
			var e = _summon(m, st, str(s["decoys"]), _spot(m, uv), true)
			e.ex["echo"] = true
			# nothing on the echo may give it away: same words over its head, same level, same share of health
			e.lv = m.lv
			e.max_hp = roundf(e.hp / maxf(0.05, m.hp / m.max_hp))
			e.label.text = m.label.text
			e.label.set_meta("full", m.label.get_meta("full", m.label.text))
			e.label.modulate = m.label.modulate
			e.ex["pose"] = str(s["pose"])
			e.face = rng.randf() * TAU
		_glow(m, true)
		for e in [main.P] + main.party.members():
			e.target = null
			e.auto = null
	var found: bool = float(st["step"]["hp"]) - m.hp >= m.max_hp * float(s["break"])
	if not found and t < float(s["time"]):
		return false
	_glow(m, false)
	m.ex["pose"] = ""
	st.erase("name")
	for e in st["objects"]:
		if not e.dead and e.ex.get("echo", false):
			_crumble(e)
	if found:
		_stagger(m, 4.0)
	else:
		_begin(m, st, tgt, str(s["fail"]))
	return true


## Up out of reach, raining fire, until its time is up.
func _fly(m, st: Dictionary, s: Dictionary, tgt, t: float, dt: float, fresh: bool) -> bool:
	if fresh:
		m.ex["pose"] = "fly"
		m.evading = true
		st["name"] = str(s["name"])
		st["cds"]["rain"] = 1.0
		cb._dust_burst(m, 7.0, 40)
		main.sfx("gust")
	var dur := float(s["fly"])
	var up := clampf(t / 1.5, 0.0, 1.0) * clampf((dur - t) / 1.2, 0.0, 1.0)
	m.ex["lift"] = 6.0 * smoothstep(0.0, 1.0, up)
	var home := _spot(m, [0.5, 0.35])
	var a := t * 0.5
	main._move_toward(m, home.x + cos(a) * 9.0, home.y + sin(a) * 6.0, 6.0, dt)
	st["gap"] = 0.0
	if t < dur - 2.0:
		for id in s["moves"]:
			if float(st["cds"].get(id, 0.0)) <= 0.0:
				_lay(m, st, tgt, data[m.mob_type]["moves"][id])
				st["cds"][id] = float(data[m.mob_type]["moves"][id]["cooldown"])
	if t < dur:
		return false
	m.ex["lift"] = 0.0
	m.ex["pose"] = ""
	m.evading = false
	st.erase("name")
	cb._dust_burst(m, 7.0, 40)
	main.shake(0.25)
	return true


## Nick, Dec 24: he jumps up on the ledge of his room, out of reach, and calls the dead in. Each one
## still standing when the time is up is eaten and gives back "heal" of his health, and he comes down on
## the player ("fed"). With all of them killed in time he falls off it hungry ("starved").
func _perch(m, st: Dictionary, s: Dictionary, tgt, t: float, fresh: bool) -> bool:
	var a: Dictionary = data[m.mob_type]["ledge"]
	var now: Dictionary = st["step"]
	var room: Dictionary = arenas[m.mob_type]
	var top: Vector3 = wd.ct(float(room["x"]) + float(a["at"][0]), float(room["y"]) + float(a["at"][1]))
	var up := float(s.get("jump", 1.1))
	if fresh:
		now["from"] = Vector2(m.x, m.z)
		m.evading = true   # nobody can reach him up there
		m.ex["act"] = {"anim": "leap", "t": 0.0, "hit": up, "len": up + 0.2}
		m.face = atan2(top.x - m.x, top.z - m.z)
		st["marks"].map(_drop)
		st["marks"].clear()
		for e in [main.P] + main.party.members():
			if e.target == m:
				e.target = null
			if e.auto == m:
				e.auto = null
	_act_time(m, float(st["dt"]))
	if t < up:
		var k := clampf((t - 0.3) / (up - 0.3), 0.0, 1.0)
		m.x = lerpf(now["from"].x, top.x, k)
		m.z = lerpf(now["from"].y, top.z, k)
		m.ex["lift"] = float(a["up"]) * k + 1.8 * sin(k * PI)
		return false
	if not now.has("called"):
		now["called"] = []
		m.x = top.x
		m.z = top.z
		m.ex["lift"] = float(a["up"])
		m.ex["pose"] = "eat"
		main.shake(0.2)
		cb._dust_burst(m, 2.5, 20)
		for uv in s["at"]:
			now["called"].append(_summon(m, st, str(s["perch"]), _spot(m, uv)))
	m.face = lerp_angle(m.face, atan2(tgt.x - m.x, tgt.z - m.z), 0.08)
	var left: Array = now["called"].filter(func(x): return not x.dead)
	var due: float = float(s["time"]) - (t - up)
	st["name"] = "%s: %d" % [str(s["name"]), ceili(maxf(due, 0.0))]
	if not left.is_empty() and due > 0.0:
		return false
	for x in left:
		cb.bolt_fx(x, m, Color(str(data[m.mob_type]["color"])))
		cb._dust_burst(x, 1.2, 10)
		_crumble(x)
	if not left.is_empty():
		var got := minf(m.max_hp - m.hp, m.max_hp * float(s["heal"]) * left.size())
		m.hp += got
		cb.float_text(m, "+%d" % roundi(got), Color("#7dff7d"), true)
	st.erase("name")
	m.ex["pose"] = ""
	m.evading = false
	_begin(m, st, tgt, str(s["starved"] if left.is_empty() else s["fed"]))
	return true


func _stagger(m, secs: float) -> void:
	m.ex["pose"] = "stagger"
	m.ex["st"]["cur"] = {"kind": "stagger", "t": 0.0, "len": secs, "mv": {}}
	m.ex.erase("act")
	cb.buff(m, {"id": "staggered", "dur": secs, "dr": -0.5, "status": "staggered"})
	cb.float_text(m, "Staggered", Color("#ffd36b"), true)


# ---------------- helpers and things in the room ----------------
func _summon(m, st: Dictionary, type: String, p: Vector2, thing := false):
	var at: Array = [p.x / wd.C - 0.5, p.y / wd.C - 0.5]
	var lv: int = maxi(1, m.lv - 1)
	at.append_array([lv, lv])
	var a = cb.spawn_mob(type, at)
	a.ex["add"] = true
	a.ex["no_xp"] = true
	a.x = p.x
	a.z = p.y
	a.neutral = false
	a.rare = false
	main.crypt._floor_toughness(a)
	# things to break take a few hits, and called monsters are weaker than the ones out in the halls
	var tough: Array = rules["thing"] if thing else data[m.mob_type].get("adds", rules["adds"])
	a.max_hp = roundf(a.max_hp * float(tough[0]))
	a.hp = a.max_hp
	a.dmg *= float(tough[1])
	a.ex["base_dmg"] = a.dmg
	if thing:
		st["objects"].append(a)
		a.ex["kind"] = "object"
	else:
		st["adds"].append(a)
		cb.add_threat(a, _target(m), 1.0)
		cb._dust_burst(a, 1.5, 14)
	cb.fx(a, Color(str(data[m.mob_type].get("color", "#8fe8ff"))), 1.8)
	return a


func _crumble(a) -> void:
	a.dead = true
	a.ex["spent"] = true
	a.hp = 0.0
	a.buffs = []
	a.threat.clear()
	a.respawn_at = cb.now + 1.5
	if a.label != null:
		a.label.visible = false
	if main.P.target == a:
		main.P.target = null
	if main.P.auto == a:
		main.P.auto = null


## Bone heaps raise the dead, eggs hatch. Echoes and shards only stand there. With "bound" the dead a
## heap raised fall apart when it is broken, so breaking the heaps is how a fight against them is won.
func _things(m, st: Dictionary, _dt: float) -> void:
	for o in st["objects"].duplicate():
		if o.dead:
			st["objects"].erase(o)
			if o.ex.get("echo", false) and not o.ex.get("spent", false):
				# the wrong one: it bursts into a shriek
				_mark(m, st, {"shape": "circle", "radius": 3.5, "mult": 1.1, "color": data[m.mob_type]["color"]}, Vector2(o.x, o.z), 0.0, 0.9)
			if bool(o.ex.get("does", {}).get("every", {}).get("bound", false)):
				for a in st["adds"]:
					if not a.dead and a.ex.get("from") == o:
						cb._dust_burst(a, 1.2, 10)
						_crumble(a)
			continue
		var s: Dictionary = o.ex.get("does", {})
		if s.has("hatch") and cb.now - float(o.ex["born"]) > float(s["hatch"]["after"]):
			for i in int(s["hatch"]["n"]):
				_summon(m, st, str(s["hatch"]["type"]), Vector2(o.x, o.z))
			_crumble(o)
		elif s.has("every") and cb.now >= float(o.ex["next"]):
			var ev: Dictionary = s["every"]
			o.ex["next"] = cb.now + float(ev["secs"])
			if st["adds"].filter(func(a): return not a.dead).size() < int(ev["max"]):
				var a = _summon(m, st, str(ev["type"]), _open_near(Vector2(o.x, o.z + 1.6)))
				a.ex["from"] = o


## Puts out (or relights) the fire bowls hung in the boss's room.
func _lights(m, on: bool) -> void:
	if not m.ex.has("arena") or main.crypt.cb == null:
		return
	m.ex["st"]["dark"] = not on
	for b in main.crypt.cb.lamps:
		if int(b["level"]) == int(m.ex["arena"]["level"]) and in_arena(m, b["pos"].x, b["pos"].z):
			(b["flame"] as Node3D).visible = on
			(b["light"] as OmniLight3D).visible = on
	main.sfx("gust")


## The light the real Mother Wrack casts among her echoes.
func _glow(m, on: bool) -> void:
	var root: Node3D = m.m["root"]
	var l := root.get_node_or_null("true_light")
	if on and l == null:
		var n := OmniLight3D.new()
		n.name = "true_light"
		n.light_color = Color(str(data[m.mob_type]["color"]))
		n.light_energy = 2.2
		n.omni_range = 6.0
		n.position = Vector3(0, 1.6, 0)
		root.add_child(n)
	elif not on and l != null:
		l.queue_free()


## The bones, eggs and shards themselves, stood on a bare root like any creature's model.
func make_object(d: Dictionary) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var c = main.crypt.cb if main != null and main.crypt != null else null
	if c != null:
		var keep: Node3D = c.wb.root
		var th: String = c.theme
		var flames: int = c.wb.flames.size()
		var lamps: int = c.wb.crypt_lights.size()
		c.wb.root = body
		match str(d.get("shape", "")):
			"bones":
				for i in 5:
					var a := TAU * i / 5.0
					c.decor.place("bone_heap" if i % 2 == 0 else "bones_a", Vector3(cos(a), 0, sin(a)) * 0.5, a, 1.3)
				c.decor.place("skull", Vector3(0, 0.55, 0), 0.4, 1.8)
			"eggs":
				c.props._eggs(Vector3.ZERO, 0.0)
				c.props._eggs(Vector3(0.3, 0, 0.3), 2.0)
			"shard":
				c.props._ember_bowl(Vector3.ZERO)
			"heart_urn":        # a king's heart in its urn, on a mound of wax
				c.decor.place("wax_mound", Vector3.ZERO, 0.0, 1.1)
				c.decor.place("urn_a", Vector3(0, 0.95, 0), 0.6, 1.3)
				c.decor.place("candle_cluster_a", Vector3(0.1, 0.05, 0.2), 1.0, 1.0)
		c.wb.root = keep
		c.theme = th
		_let_go(root, c.wb.flames, c.wb.flames.slice(flames))
		_let_go(root, c.wb.crypt_lights, c.wb.crypt_lights.slice(lamps))
		body.scale = Vector3.ONE * float(d.get("scale", 1.0))
		for g in body.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"root": root, "body": body, "head": body, "legs": [], "kind": "prop"}


## A shard's fire and lamp flicker with the crypt's (main.gd _animate_props), so they come off those lists
## when the shard goes. Left on them, a smashed shard stopped the game.
func _let_go(root: Node3D, list: Array, its: Array) -> void:
	if its.is_empty():
		return
	root.tree_exiting.connect(func():
		for n in its:
			list.erase(n))


# ---------------- attacks ----------------
func _choose(m, st: Dictionary, tgt, ids: Array) -> bool:
	var d: float = cb.dist(m, tgt)
	var ready: Array = []
	for id: String in ids:
		var mv: Dictionary = data[m.mob_type]["moves"][id]
		var r: Array = mv.get("range", [0, 30])
		if float(st["cds"].get(id, 0.0)) <= 0.0 and d >= float(r[0]) and d <= float(r[1]) + m.r and not (cb.rooted(m) and str(mv.get("kind", "")) in ["charge", "leap", "eat", "dive"]):
			ready.append(id)
	if ready.is_empty():
		return false
	var id: String = str(ready[rng.randi() % ready.size()])
	var first: Dictionary = data[m.mob_type]["moves"][id].get("near", {})
	if not first.is_empty() and cb.dist(m, main.P) < float(first["within"]):
		id = str(first["move"])      # the hook is for someone out of reach, so put them there
	return _begin(m, st, tgt, id)


func _begin(m, st: Dictionary, tgt, id: String) -> bool:
	var mv: Dictionary = data[m.mob_type]["moves"][id]
	var g: Array = rules.get("gap", [2.2, 3.4])
	st["gap"] = rng.randf_range(float(g[0]), float(g[1]))
	st["cds"][id] = float(mv["cooldown"])
	st.erase("swipe")
	var wind := float(mv["windup"])
	m.face = atan2(tgt.x - m.x, tgt.z - m.z)
	var cur := {"kind": str(mv.get("kind", "")), "mv": mv, "t": 0.0, "wind": wind, "len": wind + float(mv.get("recover", 0.6)), "face": m.face, "hp": m.hp}
	st["cur"] = cur
	st["broke"] = false
	m.ex["act"] = {"anim": str(mv["anim"]), "t": 0.0, "hit": wind, "len": float(cur["len"])}
	if mv.has("hint"):
		_hint(st, str(mv["hint"]))
	_lay(m, st, tgt, mv)
	match str(cur["kind"]):
		"hook":
			cur["len"] = INF      # it is over when whoever it catches has landed
			m.ex["act"]["len"] = wind + 3.0
			main.sfx("chain_rattle")
		"charge":
			var far := 0.0
			while far < float(mv["length"]) and wd.walkable(m.x + sin(m.face) * (far + 0.5), m.z + cos(m.face) * (far + 0.5), 0.5):
				far += 0.5
			cur["far"] = far
			cur["hit_wall"] = far < float(mv["length"]) - 0.6
			_mark(m, st, {"shape": "line", "length": maxf(far, 2.0), "width": mv["width"], "mult": 0.0}, Vector2(m.x, m.z), m.face, wind + 0.2)
			st["marks"][-1]["mv"] = mv
			cur["hits"] = []
		"dive":
			cur["own"] = st["marks"].filter(func(w): return is_same(w.get("mv"), mv))
			cur["up"] = float(m.ex.get("lift", 0.0))
			cur["len"] = float(cur["own"][-1]["secs"]) + 0.9
		"leap":
			cur["from"] = Vector2(m.x, m.z)
			cur["to"] = _open_near(Vector2(tgt.x, tgt.z), 0.8) if not mv.has("spot") else _spot(m, mv["spot"])
			cur["lift"] = float(m.ex.get("lift", 0.0))   # from a ledge
		"eat":
			var best := Vector2(m.x, m.z)
			var bd := INF
			for uv in mv["spots"]:
				var p := _spot(m, uv)
				var d: float = p.distance_to(Vector2(m.x, m.z))
				if d < bd:
					bd = d
					best = p
			cur["to"] = best
	return true


## Puts an attack's marks on the ground.
func _lay(m, st: Dictionary, tgt, mv: Dictionary) -> void:
	var wind := float(mv["windup"])
	var from := Vector2(m.x, m.z)
	var side: Array = ([main.P] + main.party.members()).filter(func(e): return not e.dead)
	var before: int = st["marks"].size()
	for mk in mv.get("marks", []):
		var n := int(mk.get("n", 1))
		var spots: Array = mk.get("spots", []).duplicate()
		spots.shuffle()
		if str(mk["shape"]) == "safe":
			var pts: Array = []
			for i in mini(n, spots.size()):
				pts.append(_spot(m, spots[i]))
			_mark(m, st, mk, pts[0], 0.0, wind, pts)
			continue
		for i in n:
			var late := wind + float(mk.get("delay", 0.0)) + float(mk.get("every", 0.0)) * i
			match str(mk.get("at", "self")):
				"target":
					_mark(m, st, mk, Vector2(tgt.x, tgt.z), 0.0, late, [], tgt if i > 0 else null)
				"each":
					for e in side:
						_mark(m, st, mk, Vector2(e.x, e.z), 0.0, late, [], e if i > 0 else null)
				"random":
					_mark(m, st, mk, _spot(m, [rng.randf_range(0.06, 0.94), rng.randf_range(0.08, 0.94)]), 0.0, late)
				_:
					for deg in mk.get("turn", [0]):
						_mark(m, st, mk, from, m.face + deg_to_rad(float(deg)), late)
	for w in st["marks"].slice(before):
		w["mv"] = mv


## One mark: where a blow will land and when. follow: the mark's spot is only fixed, under that
## one's feet, once the blow before it has fallen, so a volley chases whoever keeps still.
func _mark(m, st: Dictionary, mk: Dictionary, at: Vector2, face: float, secs: float, pts: Array = [], follow = null) -> void:
	var w := {"mk": mk, "x": at.x, "z": at.y, "face": face, "t": 0.0, "secs": secs, "pts": pts, "follow": follow, "shown": follow == null,
		"lead": minf(secs, maxf(0.9, float(mk.get("every", 0.0)) + 0.5)), "node": null, "arena": m.ex.get("arena", {})}
	st["marks"].append(w)
	if w["shown"]:
		_draw(m, w)


## What to do about a marked blow: the move's own hint, else what the shape of the mark asks for.
func tip(mv: Dictionary, mk: Dictionary) -> String:
	if mv.has("hint"):
		return str(mv["hint"])
	match str(mk["shape"]):
		"cone":
			return "Get out of the way of the swing!" if mv.get("marks", []).size() > 1 else "Get out of the front!"
		"line":
			return "Step to the side!"
		"ring":
			return "Move in close!" if float(mk.get("inner", 0.0)) > 0.0 else "Back away!"
		"circle":
			return "Back away!" if str(mk.get("at", "self")) == "self" else "Step out of the circle!"
	return "Get off the red!"


func _drop(w: Dictionary) -> void:
	if w.get("node") != null and is_instance_valid(w["node"]):
		(w["node"] as Node3D).queue_free()


func _marks(m, st: Dictionary, dt: float) -> void:
	for w in st["marks"].duplicate():
		w["t"] = float(w["t"]) + dt
		var left: float = float(w["secs"]) - float(w["t"])
		if not w["shown"] and left <= float(w["lead"]):
			w["shown"] = true
			w["x"] = w["follow"].x
			w["z"] = w["follow"].z
			_draw(m, w)
		if w["mk"].get("aim", false):
			w["x"] = m.x
			w["z"] = m.z
			w["face"] = atan2(main.P.x - m.x, main.P.z - m.z)
			if w["node"] != null:
				w["node"].position = Vector3(m.x, w["node"].position.y, m.z)
				w["node"].rotation.y = float(w["face"])
				w["node"].scale.z = maxf(0.05, cb.dist(m, main.P) / float(w["mk"]["length"]))
		if w["node"] != null:
			var span: float = float(w["lead"]) if w["follow"] != null else float(w["secs"])
			(w["mat"] as ShaderMaterial).set_shader_parameter("k", clampf(1.0 - left / maxf(span, 0.01), 0.0, 1.0))
		if w["mk"].has("fall") and chains.has(m.mob_type):
			var c = chains[m.mob_type]
			if left <= c.NOTICE and left + dt > c.NOTICE:
				main.sfx("chain_rattle")
			c.warn(int(w["mk"]["phase"]), left)
		if left > 0.0:
			if w["shown"]:
				cb.attacks.coming(_look(m, w), _at(m, w), float(w["mk"].get("radius", 3.0)), left, dt)
			continue
		st["marks"].erase(w)
		_drop(w)
		_land(m, st, w)
		if m.dead or main.P.dead or not active.has(m):
			return


func _land(m, st: Dictionary, w: Dictionary) -> void:
	var mk: Dictionary = w["mk"]
	var col := Color(str(mk.get("color", data[m.mob_type].get("color", "#ff6a3a"))))
	var at := {"x": w["x"], "z": w["z"], "y": wd.wet_y(w["x"], w["z"]) if wd.in_crypt(w["x"], w["z"]) else m.y}
	_show_blow(m, w, col)
	if mk.has("fall") and chains.has(m.mob_type):
		var c = chains[m.mob_type]
		c.strike(int(mk["phase"]))
		for p in c.nearest(int(mk["phase"]), Vector2(main.P.x, main.P.z), 5):
			cb._dust_burst({"x": p.x, "z": p.y, "y": at["y"]}, 1.6, 7)
		main.sfx("chain_drop")
		main.shake(0.1)
	if float(mk.get("mult", 0.0)) > 0.0:
		for e in [main.P] + main.party.members():
			if e.dead or not inside(w, e.x, e.z):
				continue
			if e == main.P:
				var mv: Dictionary = w.get("mv", {})
				cb.cause = {"move": str(mv.get("name", "Shriek")), "marked": float(w["secs"]) if w["follow"] == null else float(w["lead"]), "tip": tip(mv, mk)}
			_strike(m, st, e, float(mk["mult"]) * rng.randf_range(0.95, 1.05), not mk.get("light", false))
			if e == main.P:
				main.shake(0.15)
			if e.dead:
				continue
			_afflict(m, e, mk.get("status", {}))
			if mk.has("knock"):
				_throw(e, Vector2(e.x - m.x, e.z - m.z), float(mk["knock"]))
	if mk.has("leave"):
		var lv: Dictionary = mk["leave"]
		if st["pools"].size() >= 12:
			_drop(st["pools"].pop_front())
		var pl := {"mv": w.get("mv", {}), "mk": {"shape": "circle", "radius": lv["radius"]}, "x": w["x"], "z": w["z"], "face": 0.0, "pts": [], "t": 0.0, "dur": float(lv["dur"]), "acc": 0.5, "lv": lv, "node": null}
		st["pools"].append(pl)
		_draw(m, pl, Comfort.ground(Color(str(lv["color"]))), true)


## One marked blow. On the player each one leaves a wound (bosses.json rules "wound", or the boss's own):
## while it lasts the next marked blow hits harder and healing does less, so armor and healing carry
## someone through a mistake or two, but not through standing in everything. With "full" of them the
## boss's own answer follows: a move it makes at once ("then") or what bursts out ("burst").
func _strike(m, st: Dictionary, e, mult: float, wounds_it := true) -> void:
	var k := 1.0
	var w := wound(m)
	var n := 0
	if e == main.P and not w.is_empty():
		n = wounds(e)
		k += float(w["marks"]) * n
		cb.cause["worse"] = k - 1.0
	cb.deal(m, e, m.dmg * _mark_power(m) * mult * k)
	if e != main.P or not wounds_it or w.is_empty() or e.dead or not active.has(m) or m.dead:
		return
	n += 1
	st["struck"] = int(st.get("struck", 0)) + 1   # how often the player was caught, for tests/boss_sim.gd
	if n >= int(w["full"]) and (w.has("then") or w.has("burst")):
		e.buffs = e.buffs.filter(func(b): return b["id"] != "wound")
		cb.float_text(e, str(w["full_text"]), Color("#ff7030"), true)
		st["filled"] = int(st.get("filled", 0)) + 1
		if w.has("then"):
			st["todo"].push_front({"move": str(w["then"])})
			if st["todo"].size() > 1:
				st.erase("step")
		else:
			for i in int(w["burst"]["n"]):
				_summon(m, st, str(w["burst"]["type"]), _open_near(Vector2(e.x + 1.5 - 3.0 * i, e.z + 1.0)))
			cb.cause = {"move": str(w["full_text"]), "tip": "That is what comes of being caught by %d marked attacks in a row." % int(w["full"])}
			cb.deal(m, e, m.dmg * _mark_power(m) * float(w["burst"]["mult"]))
		return
	n = mini(n, int(w["full"]))
	var b := {"id": "wound", "status": str(w["status"]), "dur": float(w["dur"]), "stacks": n, "heal_cut": float(w["heal_cut"]) * n,
		"text": "Marked blows hit %d%% harder." % roundi(float(w["marks"]) * n * 100.0)}
	if w.has("text"):
		b["text"] += "\n" + str(w["text"])
	cb.buff(e, b)


## The wound this boss's marked blows leave: the rule for all of them, with its own changes.
func wound(m) -> Dictionary:
	var w: Dictionary = rules.get("wound", {}).duplicate()
	w.merge(data.get(m.mob_type, {}).get("wound", {}), true)
	return w


func wounds(e) -> int:
	for b in e.buffs:
		if b["id"] == "wound":
			return int(b["stacks"])
	return 0


func _afflict(m, e, s: Dictionary) -> void:
	if s.is_empty():
		return
	var b := {"id": "boss_" + str(s["status"]), "status": s["status"], "dur": float(s["dur"])}
	if s.has("dot"):
		b.merge({"dot": m.dmg * float(s["dot"]), "tick": 1.0, "acc": 0.0, "src": m, "thr": 0.0})
	for k in ["root", "slow"]:
		if s.has(k):
			b[k] = s[k]
	cb.buff(e, b)


## Pools left on the floor hurt once a second.
func _pools(m, st: Dictionary, dt: float) -> void:
	for p in st["pools"].duplicate():
		p["t"] = float(p["t"]) + dt
		var left: float = float(p["dur"]) - float(p["t"])
		if p.has("mat"):
			(p["mat"] as ShaderMaterial).set_shader_parameter("life", clampf(minf(left, float(p["t"]) * 3.0), 0.0, 1.0))
		if left <= 0.0:
			st["pools"].erase(p)
			_drop(p)
			continue
		p["acc"] = float(p["acc"]) + dt
		if float(p["acc"]) < 1.0:
			continue
		p["acc"] = float(p["acc"]) - 1.0
		for e in [main.P] + main.party.members():
			if e.dead or not inside(p, e.x, e.z):
				continue
			cb._ticking = true
			cb.cause = {"move": str(p["mv"].get("name", "")), "pool": true}
			cb.deal(m, e, m.dmg * _mark_power(m) * float(p["lv"]["dps"]))
			cb._ticking = false
			if str(p["lv"].get("status", "")) == "slow" and not e.dead:
				cb.buff(e, {"id": "boss_slow", "status": "slow", "dur": 1.5, "slow": 0.35})


func _act_time(m, dt: float) -> void:
	if m.ex.has("act"):
		m.ex["act"]["t"] = float(m.ex["act"]["t"]) + dt
		if float(m.ex["act"]["t"]) >= float(m.ex["act"]["len"]):
			m.ex.erase("act")


## Carries on with the attack under way.
func _step(m, st: Dictionary, tgt, dt: float) -> void:
	var cur: Dictionary = st["cur"]
	var mv: Dictionary = cur["mv"]
	cur["t"] = float(cur["t"]) + dt
	var t: float = cur["t"]
	_act_time(m, dt)
	if mv.has("whirl"):
		_whirl(m, mv, t)
	match str(cur["kind"]):
		"stagger":
			if t >= float(cur["len"]):
				m.ex["pose"] = ""
				st.erase("cur")
			return
		"charge":
			if t < float(cur["wind"]):
				return
			if float(cur["far"]) <= 0.0:
				m.ex["pose"] = ""
				if cur["hit_wall"] and mv.has("stagger"):
					main.shake(0.25)
					cb.attacks.land("stone", {"radius": 2.6}, Vector3(m.x, m.y, m.z))
					_stagger(m, float(mv["stagger"]))
				else:
					st.erase("cur")
					if mv.has("then"):
						_begin(m, st, tgt, str(mv["then"]))
				return
			var fast := float(mv.get("speed", 17.0))
			var wide := float(mv["width"]) * 0.5 + 0.7
			if mv.has("pose"):
				wide = float(mv["width"]) * 0.5 - 0.1      # no wider than the lane on the floor
				if not cur.get("off", false):      # the lane stays marked until it has been flown through
					cur["off"] = true
					_mark(m, st, {"shape": "line", "length": maxf(float(cur["far"]), 2.0), "width": mv["width"], "mult": 0.0}, Vector2(m.x, m.z), m.face, float(cur["far"]) / fast)
					st["marks"][-1]["mv"] = mv
			m.ex["pose"] = str(mv.get("pose", "run"))
			m.moving = true
			m.cur_speed = fast
			var step := minf(fast * dt, float(cur["far"]))
			cur["far"] = float(cur["far"]) - step
			m.x += sin(m.face) * step
			m.z += cos(m.face) * step
			if mv.has("pose"):
				cur["wet"] = float(cur.get("wet", 0.0)) + step
				if float(cur["wet"]) > 2.5:
					cur["wet"] = 0.0
					_splash(m.x, m.z, 0.6)
			else:
				cb.attacks.wake(m)
			for e in [main.P] + main.party.members():
				if not e.dead and not cur["hits"].has(e) and cb.dist(m, e) < wide:
					cur["hits"].append(e)
					if e == main.P:
						cb.cause = {"move": str(mv["name"]), "marked": float(cur["wind"]), "tip": tip(mv, {"shape": "line"})}
					_strike(m, st, e, float(mv["mult"]))
					if not e.dead:
						_throw(e, Vector2(e.x - m.x, e.z - m.z), float(mv["knock"]))
					if main.P.dead or not active.has(m):
						return
			return
		"dive":
			_dive(m, st, cur)
		"leap":
			var from: Vector2 = cur["from"]
			var to: Vector2 = cur["to"]
			var k := clampf((t - 0.45) / maxf(0.1, float(cur["wind"]) - 0.45), 0.0, 1.0)
			m.x = lerpf(from.x, to.x, k)
			m.z = lerpf(from.y, to.y, k)
			m.ex["lift"] = float(cur["lift"]) * (1.0 - k) + 3.2 * sin(k * PI)
		"hook":
			_hook(m, st, cur, mv, dt)
			if m.dead or main.P.dead or not active.has(m):
				return
		"eat":
			_eat(m, st, cur, mv, dt)
			return
	if t >= float(cur["len"]):
		m.ex["lift"] = 0.0
		if str(cur["kind"]) == "dive":
			m.evading = false
			m.ex.erase("under")
		st.erase("cur")
		if str(cur["kind"]) == "leap" and mv.has("stagger"):
			main.shake(0.2)
			_stagger(m, float(mv["stagger"]))
		elif mv.has("then"):
			_begin(m, st, tgt, _next(m, st, mv["then"]))


## The move that follows: the one named, or of several any that belongs to the phase it is in.
func _next(m, st: Dictionary, then) -> String:
	if not then is Array:
		return str(then)
	var known: Array = data[m.mob_type]["phases"][maxi(0, int(st["phase"]))].get("moves", [])
	var can: Array = then.filter(func(id): return known.has(id))
	return str(then[0] if can.is_empty() else can[rng.randi() % can.size()])


## The hook: swung round overhead, thrown at the player, whom it always finds, and hauled back in with them
## on it. They fly straight over whatever stands in the way, so nothing in the room can stop the pull, and
## come down in front of the boss, held for "snare" seconds more. Whatever it does next ("then") has to
## leave them time to run after that.
func _hook(m, st: Dictionary, cur: Dictionary, mv: Dictionary, dt: float) -> void:
	var P = main.P
	var t: float = float(cur["t"]) - float(cur["wind"])
	var lash = lashes.get(m.mob_type)
	var weapon = _weapon(m)
	var hand: Vector3 = weapon.global_position if weapon != null else Vector3(m.x, m.y + 2.4, m.z)
	var chest := Vector3(P.x, P.y + 1.1, P.z)
	if not cur.has("down"):
		m.face = lerp_angle(m.face, atan2(P.x - m.x, P.z - m.z), minf(1.0, dt * 10.0))
	var body = m.m.get("boss")
	if t < 0.0:
		if body != null:
			body.reach_for(Vector3(m.x, m.y + 9.0, m.z), 0.0)
		if lash != null:
			lash.circle(hand, Vector3(m.x, m.y + 3.7, m.z), 1.0 + t / float(cur["wind"]), weapon)
		return
	if body != null:      # the arm follows the hook out, then hauls it back
		body.reach_for(chest, 0.0 if not cur.has("caught") else smoothstep(0.0, 0.25, t - float(cur["caught"])))
	if not cur.has("fly"):
		cur["fly"] = clampf(cb.dist(m, P) / 45.0, 0.12, 0.6)
		main.sfx("chain_drop")
	if t < float(cur["fly"]):
		if lash != null:
			lash.shot(hand, hand.lerp(chest, t / float(cur["fly"])), 1.0, weapon)
		return
	if not cur.has("caught"):
		cur["caught"] = t
		P.charging = null
		P.cast = null
		main.hud.set_cast(-1.0, "")
		main.approach = null
		for p in pushes.duplicate():
			if p["e"] == P:
				pushes.erase(p)
		_snared(P, 9.0)
		var far: float = maxf(0.0, cb.dist(m, P) - LAND)
		if far > 1.0:      # off their feet for as long as it takes, but never much above head height
			P.air = true
			P.vy = clampf(float(main.game.get("gravity", 18.0)) * far / REEL * 0.5, 2.5, 6.0)
		m.ex["act"] = {"anim": "haul", "t": 0.0, "hit": maxf(0.3, far / REEL), "len": far / REEL + 0.7}
		main.shake(0.2)
		main.sfx("chain_rattle")
		cb._dust_burst(P, 1.0, 8)
		if float(mv.get("mult", 0.0)) > 0.0:
			cb.cause = {"move": str(mv["name"]), "tip": tip(mv, {"shape": "circle"})}
			_strike(m, st, P, float(mv["mult"]), false)
			if P.dead or not active.has(m):
				return
	if not cur.has("down"):
		var d: float = cb.dist(m, P)
		var go := minf(REEL * dt, d - LAND)
		if go > 0.0:
			P.x += (m.x - P.x) / d * go
			P.z += (m.z - P.z) / d * go
		if d - go <= LAND + 0.05:
			var at := _open_near(Vector2(P.x, P.z), main.PLAYER_R)
			P.x = at.x
			P.z = at.y
			cur["down"] = t
			_snared(P, float(mv["snare"]))
			cb._dust_burst(P, 1.4, 10)
			cur["len"] = float(cur["t"]) + float(mv.get("recover", 0.25))
	if lash != null:
		lash.shot(hand, Vector3(P.x, P.y + 1.1, P.z), 0.0 if not cur.has("down") else 0.6, weapon)


## Held on the chain: free to fight, but not to walk.
func _snared(e, secs: float) -> void:
	cb.buff(e, {"id": "boss_hook", "status": "hooked", "dur": secs, "root": true})


## The hook in the boss's hand, or null.
func _weapon(m):
	var root = m.m.get("root")
	if root == null or not root.has_meta("weapon_node"):
		return null
	var w = root.get_meta("weapon_node")
	return w if is_instance_valid(w) and w.is_inside_tree() else null


## A move with "whirl": the chains go round faster and faster and reach the outer edge of each of its
## rings just as that ring lands.
func _whirl(m, mv: Dictionary, t: float) -> void:
	var lash = lashes.get(m.mob_type)
	if lash == null:
		return
	var wind := float(mv["windup"])
	var reach := lerpf(0.8, ChainLash.CLOSE - 0.5, smoothstep(0.0, wind * 0.7, t))
	var last := wind
	for mk in mv["marks"]:
		last = wind + float(mk.get("delay", 0.0))
		reach = lerpf(reach, float(mk["radius"]), smoothstep(last - 0.3, last, t))
	reach = lerpf(reach, 0.8, smoothstep(last + 0.12, last + 0.45, t))
	if t > last + 0.45:
		return
	var body = m.m.get("boss")
	if body != null:
		body.reach_for(Vector3(m.x, m.y + 9.0, m.z), 0.0)
	var turn := t * 3.0 + 2.2 * minf(t, wind) * minf(t, wind) + 7.0 * maxf(0.0, t - wind)
	lash.storm(Vector3(m.x, m.y, m.z), turn, reach, smoothstep(wind * 0.5, wind, t), _weapon(m))


func _eat(m, st: Dictionary, cur: Dictionary, mv: Dictionary, dt: float) -> void:
	var to: Vector2 = cur["to"]
	if not cur.get("there", false):
		m.ex.erase("act")
		if main._move_toward(m, to.x, to.y, m.speed * 1.3, dt) or Vector2(m.x, m.z).distance_to(to) < 0.8 or float(cur["t"]) > 7.0:
			cur["there"] = true
			cur["t"] = 0.0
			cur["hp"] = m.hp
			cur["got"] = 0.0
			st["broke"] = false
			m.ex["pose"] = "eat"
			st["name"] = str(mv["name"])
		return
	var up: float = m.max_hp * float(mv["heal"]) * dt
	m.hp = minf(m.max_hp, m.hp + up)
	cur["got"] = float(cur["got"]) + up
	var lost: float = float(cur["hp"]) + float(cur["got"]) - m.hp
	if st.get("broke", false) or lost > m.max_hp * float(mv["break"]):
		st.erase("name")
		_stagger(m, 4.0)
	elif float(cur["t"]) > float(mv["time"]):
		st.erase("name")
		st.erase("cur")
		m.ex["pose"] = ""


## Moves someone dist metres along dir over a quarter of a second, stopping at walls.
func _throw(e, dir: Vector2, d: float) -> void:
	if d <= 0.0:
		return
	if dir.length() < 0.05:
		dir = Vector2(0, 1)
	dir = dir.normalized() * d / 0.25
	pushes.append({"e": e, "dx": dir.x, "dz": dir.y, "t": 0.25})
	if e == main.P:
		e.cast = null
		main.hud.set_cast(-1.0, "")


func _shove(dt: float) -> void:
	for p in pushes.duplicate():
		var e = p["e"]
		var k := minf(dt, float(p["t"]))
		var steps := 3
		for i in steps:
			var nx: float = e.x + float(p["dx"]) * k / steps
			var nz: float = e.z + float(p["dz"]) * k / steps
			if e.dead or not wd.walkable(nx, nz, 0.35):
				p["t"] = 0.0
				break
			e.x = nx
			e.z = nz
		p["t"] = float(p["t"]) - dt
		if float(p["t"]) <= 0.0:
			pushes.erase(p)


# ---------------- who stands where ----------------
## A faint mark that hurts nobody only announces what is coming; there is no stepping out of it.
func _only_news(w: Dictionary) -> bool:
	return w["mk"].get("faint", false) and float(w["mk"].get("mult", 0.0)) <= 0.0


## Whether a point is inside a mark or a pool. For "safe" marks: outside every circle of light.
func inside(w: Dictionary, x: float, z: float) -> bool:
	var mk: Dictionary = w["mk"]
	var dx: float = x - float(w["x"])
	var dz: float = z - float(w["z"])
	var d := sqrt(dx * dx + dz * dz)
	match str(mk["shape"]):
		"circle":
			return d <= float(mk["radius"])
		"ring":
			return d > float(mk["inner"]) and d <= float(mk["radius"])
		"cone":
			return d <= float(mk["length"]) and (d < 0.8 or absf(angle_difference(float(w["face"]), atan2(dx, dz))) <= deg_to_rad(float(mk["angle"]) * 0.5))
		"line":
			var f := float(w["face"])
			var along := dx * sin(f) + dz * cos(f)
			return along >= -0.5 and along <= float(mk["length"]) and absf(dx * cos(f) - dz * sin(f)) <= float(mk["width"]) * 0.5
		"rows":
			var z0: float = _row0(w)
			return posmod(int(floor((z - z0) / float(mk["width"]))), 2) == int(mk["phase"])
		"safe":
			for p in w["pts"]:
				if Vector2(x, z).distance_to(p) <= float(mk["radius"]):
					return false
			return true
	return false


func _row0(w: Dictionary) -> float:
	var a: Dictionary = w["arena"]
	return (wd.CZ0 + float(a["y"])) * wd.C if not a.is_empty() else float(w["z"]) - 16.0


## Whether standing at a point means being hit within secs. seen: only what has been in sight that long.
## The way to a circle of light can be long, so a "safe" mark counts earlier than the others.
func danger(x: float, z: float, secs := 9.0, seen := 0.0) -> bool:
	for m in active:
		var st: Dictionary = m.ex["st"]
		for p in st["pools"]:
			if float(p["t"]) >= seen and inside(p, x, z):
				return true
		for w in st["marks"]:
			var ahead := maxf(secs, 3.6) if secs >= SOON and str(w["mk"]["shape"]) == "safe" else secs
			if w["shown"] and not _only_news(w) and float(w["secs"]) - float(w["t"]) <= ahead and float(w["t"]) >= seen and inside(w, x, z):
				return true
	return false


## Walks someone out of the attacks marked on the ground, seen seconds after they show. Returns
## true while it moves them. A way once chosen holds until a mark appears or falls.
func dodge(e, dt: float, seen := 0.4, spd := 7.5) -> bool:
	if not busy() or cb.rooted(e):
		return false
	if not danger(e.x, e.z, SOON, seen):
		e.ex.erase("flee")
		return false
	var due := _due(seen)
	var now: int = due.size() + 100 * _all("pools").size()
	var to = e.ex.get("flee")
	if to == null or to["at"] == null or int(to["marks"]) != now:
		to = {"at": _way_out(e, due, spd * cb.speed_mult(e)), "marks": now}
		e.ex["flee"] = to
	if to["at"] == null:
		return false
	return not main._move_toward(e, to["at"].x, to["at"].y, spd * cb.speed_mult(e), dt)


## The marks someone who needs seen seconds to notice them reckons with, up to PLAN seconds ahead.
func _due(seen: float) -> Array:
	return _all("marks").filter(func(w):
		var left: float = float(w["secs"]) - float(w["t"])
		return w["shown"] and not _only_news(w) and float(w["t"]) >= seen and left <= (3.6 if str(w["mk"]["shape"]) == "safe" else PLAN))


func _all(what: String) -> Array:
	var out: Array = []
	for m in active:
		out.append_array(m.ex["st"][what])
	return out


## Where to go, or null. A spot is good if nothing lands on someone on the way there or once there.
## If no spot is, one that is good for the first blow (which can be to wait right here for it, as
## between the rings of a fire that spreads outward); if none is either, any that is safe to stand on.
func _way_out(e, due: Array, spd: float):
	var m = active[0]
	var here := Vector2(e.x, e.z)
	var pools := _all("pools")
	var cands: Array = [here]
	var first := INF
	for w in due:
		cands.append_array(w["pts"])
		first = minf(first, float(w["secs"]) - float(w["t"]))
	for r in [1.5, 2.5, 3.5, 5.0, 7.0, 9.0, 12.0]:
		for k in 16:
			var a: float = TAU * k / 16.0
			cands.append(here + Vector2(cos(a), sin(a)) * r)
	var best := [null, null, null]
	var score := [INF, INF, INF]
	for p in cands:
		var d: float = p.distance_to(here)
		# near, and rather toward the boss than away from it
		var s: float = d + 0.25 * p.distance_to(Vector2(m.x, m.z))
		if s >= score[0] or not wd.walkable(p.x, p.y, 0.4) or not in_arena(m, p.x, p.y) or pools.any(func(w): return inside(w, p.x, p.y)):
			continue
		# whoever walks there stops a little short of it, and that has to be outside too
		var short: float = maxf(0.0, d - 0.6)
		var dir: Vector2 = (p - here).normalized()
		var ok := [true, true, true]
		for w in due:
			var left: float = float(w["secs"]) - float(w["t"])
			var there: bool = spd * left >= short
			var at: Vector2 = here + dir * minf(short, spd * left)
			if inside(w, at.x, at.y) or (there and inside(w, p.x, p.y)):
				ok[0] = false
				if left <= first + 0.25:
					ok[1] = false
				if there:
					ok[2] = false
		for i in 3:
			if ok[i] and s < score[i]:
				score[i] = s
				best[i] = p
	return best[0] if best[0] != null else (best[1] if best[1] != null else best[2])


# ---------------- the gate ----------------
func _gate(m, shut: bool) -> void:
	var a: Dictionary = m.ex.get("arena", {})
	if a.is_empty():
		return
	for g in a["gate"]:
		wd._cset(int(g[0]), int(g[1]), wd.RO if shut else wd.ST)
	var old = gates.get(m.mob_type)
	if shut and old == null:
		var n := _gate_node(str(wd.cr["level_info"][int(a["level"]) - 1]["theme"]), a["gate"].size() * wd.C + 1.2)
		var c: Array = a["gate"][a["gate"].size() / 2]
		n.position = wd.ct(float(c[0]), float(c[1]))
		main.world_root.add_child(n)
		gates[m.mob_type] = n
		var y: float = n.position.y
		n.position.y = y - 3.6
		main.create_tween().tween_property(n, "position:y", y, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		main.sfx("spikes")
	elif not shut and old != null:
		gates.erase(m.mob_type)
		if is_instance_valid(old):
			var tw: Tween = main.create_tween()
			tw.tween_property(old, "position:y", old.position.y - 3.8, 0.9).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(old.queue_free)


## Hangs the chains of a "fall" mark over the boss's room. Done as
## its floor is entered, not when the attack comes. "hangs": true in bosses.json asks for it.
func _hang(m) -> void:
	if data[m.mob_type].get("lash", false) and not lashes.has(m.mob_type) and m.ex.has("arena") and main.crypt.level == int(m.ex["arena"]["level"]):
		var l := ChainLash.new()
		l.level = int(m.ex["arena"]["level"])
		main.world_root.add_child(l)
		l.setup(Color(str(data[m.mob_type]["color"])))
		lashes[m.mob_type] = l
	if chains.has(m.mob_type) or not data[m.mob_type].get("hangs", false) or not m.ex.has("arena") or main.crypt.level != int(m.ex["arena"]["level"]):
		return
	var b: Dictionary = data[m.mob_type]
	var spots: Array = [[], []]
	for mv in b.get("moves", {}).values():
		for mk in mv.get("marks", []):
			if not mk.has("fall") or not spots[int(mk["phase"])].is_empty():
				continue
			var a: Dictionary = m.ex["arena"]
			var wide := float(mk["width"])
			var x0: float = (wd.CT0 + float(a["x"])) * wd.C
			var z0 := _row0({"arena": a})
			var i := int(mk["phase"])
			while (i + 0.5) * wide < float(a["h"]) * wd.C:
				var n := 0
				var x := x0 + 0.9 + 0.55 * (i % 3)
				while x < x0 + float(a["w"]) * wd.C - 0.6:
					var p := Vector2(x, z0 + (i + 0.5) * wide + (1.0 if n % 2 == 0 else -1.0))
					if wd.walkable(p.x, p.y, 0.55) and not main.crypt.cb.lamps.any(func(l): return Vector2(l["pos"].x, l["pos"].z).distance_to(p) < 1.1):
						spots[int(mk["phase"])].append(p)
					n += 1
					x += ChainFall.STEP
				i += 2
	var c := ChainFall.new()
	c.level = int(m.ex["arena"]["level"])
	c.setup(spots, wd.CRY_Y, Color(str(b["color"])))
	main.world_root.add_child(c)
	chains[m.mob_type] = c


func _hung(dt: float) -> void:
	for all: Dictionary in [chains, lashes]:
		for t in all.keys():
			var c = all[t]
			if not is_instance_valid(c) or main.crypt.level != c.level:
				all.erase(t)
				if is_instance_valid(c):
					c.queue_free()
				continue
			c.step(dt)


## What closes the door: a grid of iron, or in the caves a row of sharpened stakes.
func _gate_node(theme: String, width: float) -> Node3D:
	var n := Node3D.new()
	var c = main.crypt.cb
	var keep: Node3D = c.wb.root
	c.wb.root = n
	var count := int(width / 0.42)
	for i in count:
		var x := -width * 0.5 + (i + 0.5) * width / count
		if theme == "deep":
			var h := 2.6 + 0.7 * absf(sin(i * 2.3))
			c.props._part(n, c.wb.cyl(0.02, 0.17, h, 7), "darkwood", Vector3(x, h * 0.5 - 0.1, 0.12 * sin(i * 1.7)), Vector3(0.1 * sin(i * 3.1), 0, 0.07 * cos(i * 2.1)))
		else:
			c.props._part(n, c.wb.cyl(0.055, 0.055, 3.4, 6), "iron", Vector3(x, 1.7, 0))
			c.props._part(n, c.wb.cyl(0.0, 0.1, 0.3, 6), "iron", Vector3(x, 3.5, 0), Vector3.ZERO, false)
	for y in ([0.9, 2.0] if theme == "deep" else [0.5, 1.7, 2.9]):
		c.props._part(n, c.wb.cyl(0.07, 0.07, width, 6), "rope" if theme == "deep" else "rust", Vector3(0, y, 0.1), Vector3(0, 0, PI * 0.5), false)
	c.wb.root = keep
	return n


# ---------------- drawing on the floor ----------------
func _draw(m, w: Dictionary, col = null, pool := false) -> void:
	if not cb._near_player(m) and wd.in_crypt(m.x, m.z) and not m.ex.has("arena"):
		return
	var mk: Dictionary = w["mk"]
	var shape := str(mk["shape"])
	var root := Node3D.new()
	var mat := ShaderMaterial.new()
	if pool:
		mat = cb.attacks.pool(w["lv"])
		if str(w["lv"].get("status", "")) == "burn":
			cb.attacks.pool_flames(root, float(mk["radius"]))
	else:
		mat.shader = _mark_sh
		mat.set_shader_parameter("deep", cb.marks.red_floor())
	var c: Color = col if col != null else (Comfort.color("safe") if shape == "safe" else Comfort.ground(Color(1.0, 0.27, 0.12).lerp(Color(str(mk.get("color", "#ff4020"))), 0.45)))
	if mk.get("faint", false):
		c.a = 0.45
	mat.set_shader_parameter("col", c)
	match shape:
		"circle":
			_flat(root, _fan(TAU, 0.0, float(mk["radius"])), mat)
		"ring":
			_flat(root, _fan(TAU, float(mk["inner"]), minf(float(mk["radius"]), 34.0)), mat)
		"cone":
			_flat(root, _fan(deg_to_rad(float(mk["angle"])), 0.0, float(mk["length"])), mat)
		"line":
			_flat(root, _strip(float(mk["width"]), float(mk["length"])), mat)
		"rows":
			var a: Dictionary = w["arena"]
			if not a.is_empty():
				var wide := float(mk["width"])
				var z0 := _row0(w)
				var mx: float = (wd.CT0 + float(a["x"]) + float(a["w"]) * 0.5) * wd.C
				var i := int(mk["phase"])
				while (i + 0.5) * wide < float(a["h"]) * wd.C:
					var mi := _flat(root, _strip(wide, float(a["w"]) * wd.C), mat)
					mi.rotation.y = PI * 0.5
					mi.position = Vector3(mx - float(a["w"]) * wd.C * 0.5 - float(w["x"]), 0, z0 + (i + 0.5) * wide - float(w["z"]))
					i += 2
		"safe":
			mat.set_shader_parameter("good", 1.0)
			for p in w["pts"]:
				var mi := _flat(root, _fan(TAU, 0.0, float(mk["radius"])), mat)
				mi.position = Vector3(p.x - float(w["x"]), 0, p.y - float(w["z"]))
				var l := OmniLight3D.new()
				l.light_color = c
				l.light_energy = 2.0
				l.omni_range = 6.0
				l.position = mi.position + Vector3(0, 2.0, 0)
				root.add_child(l)
	root.rotation.y = float(w["face"])
	var y: float = wd.CRY_Y if wd.in_crypt(w["x"], w["z"]) else wd.floor_y(w["x"], w["z"])
	if mk.has("fall"):
		mat.set_shader_parameter("at_once", 1.0)
	# above the water that stands a little below the floor in some rooms, and drawn after it
	root.position = Vector3(float(w["x"]), y + (0.155 if pool else 0.17), float(w["z"]))
	mat.render_priority = 1 if pool else 2
	main.world_root.add_child(root)
	w["node"] = root
	w["mat"] = mat


func _flat(root: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## A flat slice of a disc, ang wide, looking down +z. UV.x runs from the middle out.
func _fan(ang: float, r0: float, r1: float) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(6, int(ang * 9.0))
	var full := ang > 6.2
	for i in n:
		var c: Array = []
		for j in [i, i + 1]:
			var a: float = -ang * 0.5 + ang * j / n
			var side: float = 0.0 if full else absf(j * 2.0 / n - 1.0)
			for r in [r0, r1]:
				c.append([Vector3(sin(a) * r, 0, cos(a) * r), Vector2(0.0 if r == r0 else 1.0, side), Vector2(sin(a), cos(a)) * (r / r1)])
		for k in [0, 1, 3, 0, 3, 2]:
			s.set_uv(c[k][1])
			s.set_uv2(c[k][2])
			s.set_normal(Vector3.UP)
			s.add_vertex(c[k][0])
	return s.commit()


## A strip wide across and ln long, starting at the origin and running down +z.
func _strip(wide: float, ln: float) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var c := [[Vector3(0, 0, 0), Vector2(0, 0)], [Vector3(side * wide * 0.5, 0, 0), Vector2(0, 1)], [Vector3(side * wide * 0.5, 0, ln), Vector2(1, 1)], [Vector3(0, 0, ln), Vector2(1, 0)]]
		for k in [0, 1, 2, 0, 2, 3]:
			s.set_uv(c[k][1])
			s.set_normal(Vector3.UP)
			s.add_vertex(c[k][0])
	return s.commit()


## How a blow looks as it lands (attack_fx.gd), over the very ground its mark covered.
func _show_blow(m, w: Dictionary, col: Color) -> void:
	var mk: Dictionary = w["mk"]
	# a charge's lane, a haul on the chains, and chains that fall by themselves have their own looks
	if float(mk.get("mult", 0.0)) <= 0.0 or mk.get("faint", false) or mk.has("fall"):
		return
	var look := _look(m, w)
	var at := _at(m, w)
	match str(mk["shape"]):
		"safe":
			var spots: Array = []
			for i in 110:
				var p := _spot(m, [fposmod(i * 0.618034, 1.0), (i + 0.5) / 110.0])
				if inside(w, p.x, p.y) and wd.walkable(p.x, p.y, 0.3):
					spots.append(p)
			cb.attacks.flood(spots, w["pts"], Color(str(data[m.mob_type]["color"])), Vector3(m.x, at.y, m.z))
		"rows":
			var a: Dictionary = w["arena"]
			if a.is_empty():
				return
			var i := int(mk["phase"])
			while (i + 0.5) * float(mk["width"]) < float(a["h"]) * wd.C:
				cb.attacks.land(look, {"shape": "line", "length": float(a["w"]) * wd.C, "width": mk["width"]},
					Vector3((wd.CT0 + float(a["x"])) * wd.C, at.y, _row0(w) + (i + 0.5) * float(mk["width"])), PI * 0.5, col)
				i += 2
		_:
			cb.attacks.land(look, mk, at, float(w["face"]), col)


func _look(m, w: Dictionary) -> String:
	if not w.has("look"):
		var mv: Dictionary = w.get("mv", {})
		var id = data[m.mob_type]["moves"].find_key(mv)
		w["look"] = cb.attacks.look_of(m.mob_type, "" if id == null else str(id), mv, w["mk"])
	return w["look"]


func _at(m, w: Dictionary) -> Vector3:
	return Vector3(w["x"], wd.wet_y(w["x"], w["z"]) if wd.in_crypt(w["x"], w["z"]) else m.y, w["z"])


## How hard this boss's marked attacks land: the rule for all of them, times its own share.
func _mark_power(m) -> float:
	return float(rules["marks"]) * float(data.get(m.mob_type, {}).get("marks", 1.0))
