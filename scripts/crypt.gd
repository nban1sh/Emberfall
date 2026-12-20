## The Barrow of the Stones while the game runs: the dark and the player's own light, stairs
## between the levels, ambushes, spike traps, chests, breakable urns and bony undead.
## Owned by the crypt thread. main.gd adds one of these as a child after the world is built.
extends Node

const SkeletonModel = preload("res://scripts/skeleton_model.gd")

var main
var wd
var cb                    # crypt_builder.gd, with the chests, traps, urns and stairs it built
var light: OmniLight3D
var level := 0            # crypt level the player is on, 0 outside
var base_fog := -1.0
var clock := 0.0
var t_slow := 0.0
var trap_cd := 0.0
var ambient_t := 12.0      # seconds to the next distant whisper, chain or groan
var pending_urn = null
var events := {}          # id -> {"armed": bool, "mobs": Array, "t": float}
var chest_state: Array = []   # per chest: {"c": corpse dict or null, "looted": bool}
var cfg := {}

# Undead that wear the bone model, and how their eyes glow.
const BONY := {"skeleton": Color(1.0, 0.5, 0.15), "warden": Color(1.0, 0.35, 0.1), "bonecaller": Color(0.45, 0.85, 1.0)}


func setup(main_ref) -> void:
	main = main_ref
	wd = main.wd
	cb = main.wb.crypt_build
	cfg = wd.cr.get("runtime", {})
	light = OmniLight3D.new()
	light.light_color = Color(str(cfg.get("light_color", "#ffd2a0")))
	light.omni_range = float(cfg.get("light_range", 11.0))
	light.light_energy = float(cfg.get("light_energy", 1.6))
	light.omni_attenuation = 1.1
	light.visible = false
	main.world_root.add_child(light)
	for ev in wd.cr.get("events", []):
		events[str(ev["id"])] = {"armed": true, "mobs": [], "t": 0.0}
	if cb != null:
		for i in cb.chests.size():
			chest_state.append({"c": null, "looted": false})


func _process(delta: float) -> void:
	if main == null or not main.started or main.P == null or cb == null:
		return
	var dt := minf(delta, 0.1)
	clock += dt
	var P = main.P
	var inside: bool = wd.in_crypt(P.x, P.z)
	_dark(inside)
	light.visible = inside
	if inside:
		light.position = Vector3(P.x, P.y + 2.3, P.z)
		# A slow, faint flicker, like a lamp carried in the hand.
		light.light_energy = float(cfg.get("light_energy", 1.6)) * (0.94 + 0.06 * sin(clock * 7.3) * sin(clock * 3.1))
	var lv: int = wd.crypt_level((P.x / wd.C) - wd.CT0) if inside else 0
	if lv != level:
		level = lv
		if lv > 0:
			var li: Dictionary = wd.cr.get("level_info", [])[lv - 1]
			main.hud.banner(str(li.get("name", "")), str(wd.cr.get("name", "")) + ", level " + str(lv) + " of " + str(wd.cr.get("level_info", []).size()))
	t_slow -= dt
	if t_slow <= 0.0:
		t_slow = 0.5
		_dress_undead()
		_chests()
		_cull()
	if not inside or P.dead:
		return
	_stairs()
	_events(dt)
	_traps(dt)
	# Now and then something stirs out in the dark.
	ambient_t -= dt
	if ambient_t <= 0.0:
		ambient_t = randf_range(18.0, 40.0)
		main.sfx("crypt_ambient", randf_range(0.6, 1.0))
	if pending_urn != null and Vector2(pending_urn["pos"].x - P.x, pending_urn["pos"].z - P.z).length() < 2.4:
		_break_urn(pending_urn)
		pending_urn = null


# ---------------- light and dark ----------------
## Inside, the world is almost black: thick black fog, a dim cold ambient, and only the player's
## light and the lit rooms to see by. Runs after day_night.gd has set the sky each frame.
func _dark(inside: bool) -> void:
	var env: Environment = main.sky.env
	var u: float = main.sky.under
	if u <= 0.0:
		base_fog = env.fog_density
		return
	if base_fog < 0.0:
		base_fog = env.fog_density
	env.fog_density = lerpf(base_fog, float(cfg.get("fog_density", 0.05)), u)
	env.fog_light_color = env.fog_light_color.lerp(Color(0, 0, 0), u)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(str(cfg.get("ambient", "#50566e"))), u)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, float(cfg.get("ambient_energy", 0.4)), u)
	env.tonemap_exposure = lerpf(env.tonemap_exposure, 1.15, u)


# ---------------- stairs ----------------
func _stairs() -> void:
	var P = main.P
	for s in cb.stairs:
		var p: Vector3 = s["pos"]
		var d := Vector2(p.x - P.x, p.z - P.z).length()
		var tag: Label3D = s["tag"]
		tag.visible = d < 9.0
		if d < 1.25 and main.door_cd <= 0.0:
			main.teleport(s["to"], float(s["face"]))
			main.hud.chat("sys", "You take the stair " + ("down" if s["dir"] == "down" else "up") + ".")
			return


# ---------------- ambushes ----------------
func _events(dt: float) -> void:
	var P = main.P
	for ev in wd.cr.get("events", []):
		var st: Dictionary = events[str(ev["id"])]
		if not st["armed"]:
			# Re-arm once every mob from the last ambush is gone and the time has passed.
			st["t"] -= dt
			var alive := 0
			for m in st["mobs"]:
				if main.combat.mobs.has(m) and not m.dead:
					alive += 1
			if alive == 0 and st["t"] <= 0.0:
				st["armed"] = true
				st["mobs"] = []
			continue
		var at: Array = ev["at"]
		var c: Vector3 = wd.ct(float(at[0]), float(at[1]))
		if Vector2(c.x - P.x, c.z - P.z).length() > float(ev.get("radius", 3.0)) * wd.C:
			continue
		st["armed"] = false
		st["t"] = float(ev.get("reset", 300))
		var lv: int = wd.crypt_level(float(at[0]))
		var lvr: Array = [4, 5]
		if lv > 0:
			lvr = wd.cr["level_info"][lv - 1].get("mob_levels", lvr)
		for sp in ev.get("spawn", []):
			if not main.combat.ed["types"].has(str(sp[0])):
				continue
			var m = main.combat.spawn_mob(str(sp[0]), [float(wd.CT0) + float(sp[1]), float(wd.CZ0) + float(sp[2]), int(lvr[0]), int(lvr[1])])
			if m == null:
				continue
			m.ex["add"] = true
			m.neutral = false
			main.combat.add_threat(m, P, 5.0)
			st["mobs"].append(m)
		main.hud.banner(str(ev.get("text", "")), "")
		main.hud.chat("sys", str(ev.get("text", "")))
		main.sfx("aggro")


# ---------------- spike traps ----------------
func _traps(dt: float) -> void:
	var P = main.P
	trap_cd -= dt
	for t in cb.traps:
		var per := float(t["period"])
		var f := fposmod(clock / per + float(t["phase"]), 1.0)
		# Up fast, hold, then sink back slowly.
		var rise := 0.0
		if f < 0.06:
			rise = f / 0.06
		elif f < 0.3:
			rise = 1.0
		elif f < 0.45:
			rise = 1.0 - (f - 0.3) / 0.15
		var node: Node3D = t["node"]
		var p: Vector3 = t["pos"]
		var near := Vector2(p.x - P.x, p.z - P.z).length()
		if f < 0.06 and not t.get("sprung", false):
			t["sprung"] = true
			if near < 8.0:
				main.sfx("spikes", clampf(1.2 - near / 8.0, 0.2, 1.0))
		elif f >= 0.06:
			t["sprung"] = false
		node.position.y = p.y - 0.9 + rise * 0.9
		if rise > 0.7 and trap_cd <= 0.0 and Vector2(p.x - P.x, p.z - P.z).length() < 0.95:
			trap_cd = 1.0
			var a := roundi(P.max_hp * float(t["damage"]))
			P.hp -= a
			main.combat.float_text(P, str(a), Color("#ff5a4a"))
			main.sfx("hurt")
			main.hud.chat("sys", "Spikes tear at you for " + str(a) + ".")
			if P.hp <= 0.0:
				main.combat.kill(P)


# ---------------- chests and urns ----------------
## Each chest is a lootable container in items.gd, filled from its loot table in items.json the
## first time it is needed. A looted chest stays empty until the game is restarted.
func _chests() -> void:
	var it = main.items
	for i in cb.chests.size():
		var s: Dictionary = chest_state[i]
		if s["looted"]:
			continue
		var c = s["c"]
		if c != null and it.corpses.has(c):
			if it.open_corpse == c and not s.get("heard", false):
				s["heard"] = true
				main.sfx("chest_open")
			continue
		if c != null and int(c["money"]) <= 0 and c["items"].is_empty():
			s["looted"] = true
			_open_lid(cb.chests[i])
			continue
		s["c"] = _fill(cb.chests[i]["table"], cb.chests[i]["pos"], float(cb.chests[i]["rot"]), "Chest")
		if s["c"] == null:
			s["looted"] = true


## A lootable spot: a dead stand-in entity that items.gd lists among the bodies to loot.
func _fill(table: String, pos: Vector3, face: float, label: String):
	var it = main.items
	var e = main.new_ent()
	e.kind = "chest"
	e.name = label
	e.mob_type = table
	e.x = pos.x
	e.z = pos.z
	e.y = pos.y
	e.face = face
	e.dead = true
	var lv: int = wd.crypt_level((pos.x / wd.C) - wd.CT0)
	e.lv = 4 + lv * 1
	var n: int = it.corpses.size()
	it.on_kill(e)
	if it.corpses.size() <= n:
		return null
	var c = it.corpses[it.corpses.size() - 1]
	c["container"] = true
	return c


func _open_lid(ch: Dictionary) -> void:
	var n: Node3D = ch["node"]
	if is_instance_valid(n):
		n.set_meta("open", true)


func _break_urn(u: Dictionary) -> void:
	var n: Node3D = u["node"]
	if not is_instance_valid(n) or not n.visible:
		return
	n.visible = false
	cb.urns.erase(u)
	main.sfx("urn_break")
	if randf() < 0.45:
		_fill("urn", u["pos"], 0.0, "Shards")


func _unhandled_input(event: InputEvent) -> void:
	if main == null or not main.started or main.P == null or cb == null:
		return
	if not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var P = main.P
	if P.dead or not wd.in_crypt(P.x, P.z):
		return
	var cam: Camera3D = main.cam
	var mp: Vector2 = event.position
	var best = null
	var bd := 60.0
	for u in cb.urns:
		var p: Vector3 = u["pos"] + Vector3(0, 0.4, 0)
		if cam.is_position_behind(p) or p.distance_to(cam.position) > 40.0:
			continue
		var d := cam.unproject_position(p).distance_to(mp)
		if d < bd:
			bd = d
			best = u
	if best == null:
		return
	get_viewport().set_input_as_handled()
	if Vector2(best["pos"].x - P.x, best["pos"].z - P.z).length() < 2.4:
		_break_urn(best)
	else:
		pending_urn = best
		main.approach = null
		main.ctx = best["pos"].x
		main.ctz = best["pos"].z
		main.click_target = true


# ---------------- undead ----------------
func _dress_undead() -> void:
	for m in main.combat.mobs:
		if not BONY.has(str(m.mob_type)) or m.m == null:
			continue
		var root: Node3D = m.m["root"]
		if root.has_meta("bones_dressed") or root.has_meta("bones_failed"):
			continue
		var tint := Color(0.85, 0.82, 0.75) if str(m.mob_type) == "warden" else Color(1, 1, 1)
		if not SkeletonModel.dress(root, BONY[str(m.mob_type)], tint):
			root.set_meta("bones_failed", true)


## Mobs on other crypt levels, or in the crypt while the player is outside, are hidden so the
## renderer skips them. Their AI still runs; nothing out there can reach the player anyway.
func _cull() -> void:
	var P = main.P
	var my: int = level
	for m in main.combat.mobs:
		if m.m == null:
			continue
		var root: Node3D = m.m["root"]
		if not is_instance_valid(root):
			continue
		var in_c: bool = wd.in_crypt(m.x, m.z)
		if not in_c:
			continue
		var ml: int = wd.crypt_level((m.x / wd.C) - wd.CT0)
		root.visible = my > 0 and ml == my
