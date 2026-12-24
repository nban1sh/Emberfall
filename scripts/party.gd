extends RefCounted
## Simulated adventurers: other "players" who hunt creatures around Thornwatch Woods,
## the Group Finder (G) that invites up to two of them into your party, and the party frames.
## Companions follow you, fight what you fight, and clerics heal. Data in data/adventurers.json.

var main
var cb
var hud
var data: Dictionary = {}
var advs: Array = []
var rng := RandomNumberGenerator.new()
# interface
var gf_box: VBoxContainer
var gf_list: VBoxContainer
var frames: Array = []
var t_ui := 0.0


func load_data() -> void:
	var f := FileAccess.open("res://data/adventurers.json", FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			data = parsed
	rng.randomize()


func setup(main_ref) -> void:
	main = main_ref
	cb = main.combat
	hud = main.hud
	for r in data.get("roster", []):
		_spawn(r)
	_build_ui()


func members() -> Array:
	var out: Array = []
	for e in advs:
		if e.in_party:
			out.append(e)
	return out


func _cs(e) -> Dictionary:
	return data.get("class_stats", {}).get(e.cls_id, {})


func _lv_stat(e, key: String) -> float:
	var v = _cs(e).get(key, [1, 0])
	# Party members gear up alongside you: your crypt set pieces count as extra levels for them.
	var g: int = main.items.gear_levels() if e.in_party and main.items != null else 0
	return float(v[0]) + (main.combat.power(e.lv) - 1.0 + float(g)) * float(v[1])


func _roster(e) -> Dictionary:
	for r in data.get("roster", []):
		if str(r["id"]) == e.adv_id:
			return r
	return {}


func _spawn(r: Dictionary) -> void:
	var e = main.new_ent()
	e.kind = "adv"
	e.adv_id = str(r["id"])
	e.name = str(r["name"])
	e.cls_id = str(r["class"])
	e.lv = int(r.get("level", 1))
	var hm: Array = r.get("home", [75, 78])
	var p: Vector3 = main.wd.tw(float(hm[0]), float(hm[1]))
	p = _walkable_near(p.x, p.z)
	e.x = p.x
	e.z = p.z
	e.hx = p.x
	e.hz = p.z
	e.face = rng.randf() * TAU
	e.say_cd = rng.randf_range(30.0, 120.0)
	var lk: Dictionary = main._vary_npc_look(r.get("look", {}), absi(hash(str(r.get("id", "")))))
	lk["role"] = str(r.get("class", "warrior"))
	if not lk.has("female"):
		lk["female"] = bool(lk.get("long", false))
	e.m = main.models.make_human(lk)
	var root: Node3D = e.m["root"]
	e.label = main._tag("", 2.35, Color("#7fc8ff"), 36)
	root.add_child(e.label)
	_restat(e)
	e.hp = e.max_hp
	main._add_ent(e)
	advs.append(e)


func _walkable_near(x: float, z: float) -> Vector3:
	for ring in range(0, 12):
		for k in range(0, 8):
			var a := TAU * k / 8.0
			var px := x + cos(a) * ring * 1.5
			var pz := z + sin(a) * ring * 1.5
			if main.wd.walkable(px, pz, 0.4):
				return Vector3(px, 0, pz)
	return Vector3(x, 0, z)


func _restat(e) -> void:
	var s := _cs(e)
	e.role = str(s.get("role", "damage"))
	var ratio: float = e.hp / e.max_hp if e.max_hp > 0.0 else 1.0
	e.max_hp = roundf(_lv_stat(e, "health"))
	e.hp = e.max_hp * ratio
	e.dmg = _lv_stat(e, "damage")
	e.armor = _lv_stat(e, "armor")
	e.swing_time = float(s.get("swing", 2.2))
	var rch := float(s.get("reach", 0))
	e.reach = rch if rch > 0.0 else 0.0
	var cname := str(cb.class_data(e.cls_id).get("name", e.cls_id))
	e.title = cname
	e.label.text = e.name + "\n<Level " + str(e.lv) + " " + cname + ">"
	e.label.modulate = Color("#9fff9f") if e.in_party else Color.WHITE


# ---------------- party ----------------
func invite(e) -> void:
	if e.in_party:
		return
	if members().size() >= int(data.get("party_size", 2)):
		hud.error("Your party is full")
		return
	if e.dead:
		hud.error(e.name + " is recovering at the chapel")
		return
	e.in_party = true
	e.lv = main.P.lv
	_restat(e)
	e.foe = null
	for m in cb.mobs:
		m.threat.erase(e)
	if cb.dist(e, main.P) > 60.0:
		_bring(e)
	var lines: Array = data.get("join", ["Lead the way."])
	hud.chat("say", e.name + " joins your party: \"" + str(lines[rng.randi() % lines.size()]) + "\"")
	refresh_ui()
	main._save()


func remove(e) -> void:
	if not e.in_party:
		return
	e.in_party = false
	e.foe = null
	_restat(e)
	var lines: Array = data.get("leave", ["Good hunting!"])
	hud.chat("say", e.name + " leaves your party: \"" + str(lines[rng.randi() % lines.size()]) + "\"")
	if main.P.target == e:
		main.P.target = null
	refresh_ui()
	main._save()


func _bring(e) -> void:
	var P = main.P
	# On the watchtower there is little room, so they arrive right beside you.
	var p := Vector3(P.x, 0, P.z) if P.up else _walkable_near(P.x - sin(P.face) * 3.0, P.z - cos(P.face) * 3.0)
	e.up = P.up
	e.x = p.x
	e.z = p.z
	cb.fx(e, Color("#9fd8ff"), 1.4)


func to_save() -> Array:
	var out: Array = []
	for e in members():
		out.append(e.adv_id)
	return out


func from_save(ids) -> void:
	for e in advs:
		e.in_party = false
	if ids is Array:
		for id in ids:
			for e in advs:
				if e.adv_id == str(id) and not e.in_party and members().size() < int(data.get("party_size", 2)):
					e.in_party = true
					e.dead = false
					e.lv = main.P.lv
					_restat(e)
					e.hp = e.max_hp
					_bring(e)
	refresh_ui()


func on_death(e) -> void:
	e.respawn_at = cb.now + float(data.get("respawn_seconds", 30))
	e.foe = null
	if cb._near_player(e):
		hud.chat("sys", e.name + " has died.")
	refresh_ui()


# ---------------- behaviour ----------------
func tick(dt: float) -> void:
	var P = main.P
	for e in advs:
		cb._tick_buffs(e, dt)
		if e.dead:
			if cb.now > e.respawn_at:
				_revive(e)
		else:
			if e.in_party and (e.lv != P.lv or int(e.ex.get("gear_lv", 0)) != main.items.gear_levels()):
				e.lv = P.lv
				e.ex["gear_lv"] = main.items.gear_levels()
				_restat(e)
			if cb.now - e.combat_t > 5.0 and e.hp < e.max_hp:
				e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.04 * dt)
			e.moving = false
			if e.in_party:
				_ai_member(e, dt)
			else:
				_ai_roam(e, dt)
			_chatter(e, dt)
		_place(e, dt)
	t_ui += dt
	if t_ui > 0.25:
		t_ui = 0.0
		_update_frames()
		if hud.panels["group"].visible:
			_fill_list()


func _revive(e) -> void:
	e.dead = false
	e.hp = e.max_hp
	e.buffs = []
	var root: Node3D = e.m["root"]
	root.rotation.x = 0.0
	if e.in_party:
		_bring(e)
	else:
		var rp: Array = cb.cd.get("release_point", [70.5, 82.5])
		var p: Vector3 = main.wd.tw(float(rp[0]), float(rp[1]))
		var fs: Vector2 = main.wd.free_spot(p.x + 1.2, p.z)
		e.x = fs.x
		e.z = fs.y
	e.label.visible = true


func _place(e, dt: float) -> void:
	var P = main.P
	var pd := Vector2(P.x - e.x, P.z - e.z).length()
	e.y = main.floor_of(e)
	if pd > main.gfx.view_distance + 20.0:
		return
	main._place(e, dt, e.cur_speed / 7.5 if e.moving else 0.0)
	var root: Node3D = e.m["root"]
	if e.dead:
		root.rotation.x = lerpf(root.rotation.x, -1.45, minf(1.0, dt * 6.0))
		e.label.visible = false
		return
	e.label.visible = pd < 34.0
	if e.cast != null:
		main.models.cast_pose(e.m, 1.0)
	elif e.atk_t > 0.0:
		main.models.attack_pose(e.m, e.atk_t / cb.SWING_ANIM)


func _reach(e, foe) -> float:
	return e.reach if e.reach > 0.0 else 1.9 + foe.r


func _fight(e, foe, dt: float) -> void:
	var d: float = cb.dist(e, foe)
	var rch := _reach(e, foe)
	if d > rch:
		if e.cast == null and not cb.rooted(e):
			if main._move_toward(e, foe.x, foe.z, 7.0, dt, foe.up) and cb.dist(e, foe) > rch:
				# Can't reach it (a tree or wall in the way): give up for a while.
				e.foe = null
				e.scan = 4.0
				return
	else:
		e.face = lerp_angle(e.face, atan2(foe.x - e.x, foe.z - e.z), minf(1.0, dt * 10.0))
	e.act_cd -= dt
	if d <= rch + 0.3 and e.act_cd <= 0.0 and e.cast == null:
		var s := _cs(e)
		e.act_cd = e.swing_time
		e.atk_t = cb.SWING_ANIM
		if s.has("fx"):
			if str(s.get("spell", "")) == "fire":
				cb.spells.fireball(e, foe, 0.32)
			else:
				cb.bolt_fx(e, foe, Color(str(s["fx"])))
		cb.deal(e, foe, e.dmg * rng.randf_range(0.88, 1.12), float(s.get("threat", 1.0)))


## Clerics heal whoever needs it most. Returns true while busy healing.
func _heal(e, group: Array, dt: float) -> bool:
	if e.role != "healer":
		return false
	var s := _cs(e)
	if e.cast != null:
		var tgt = e.cast["target"]
		if not cb.alive(tgt):
			e.cast = null
			return false
		e.face = lerp_angle(e.face, atan2(tgt.x - e.x, tgt.z - e.z), minf(1.0, dt * 8.0))
		e.cast["t"] = float(e.cast["t"]) - dt
		if float(e.cast["t"]) <= 0.0:
			e.cast = null
			var hv: Array = s.get("heal", [18, 7])
			cb.heal(tgt, (float(hv[0]) + cb.power(e.lv) * float(hv[1])) * rng.randf_range(0.9, 1.1), e)
			cb.spells.heal_glow(tgt, Color("#9dffa0"), 0.8)
			e.act_cd = 0.8
		return true
	if e.act_cd > 0.0:
		return false
	var best = null
	var low := 0.65
	for g in group:
		if g == cb.main.P and not cb.in_combat() and bool(cb.crypt_rest().get("free_heals_need_fight", false)):
			continue   # a companion's mana never runs dry, so between fights in the crypt it would undo every wound
		if cb.alive(g) and cb.dist(e, g) < 35.0 and g.hp / g.max_hp < low:
			low = g.hp / g.max_hp
			best = g
	if best == null:
		return false
	e.cast = {"t": float(s.get("heal_cast", 1.8)), "target": best}
	return true


func _ai_member(e, dt: float) -> void:
	var P = main.P
	if cb.dist(e, P) > 60.0:
		_bring(e)
	# out of whatever a boss is about to bring down, half a second after seeing it
	if main.fights != null and main.fights.dodge(e, dt, 0.5):
		e.cast = null
		return
	var group: Array = [P] + members()
	if _heal(e, group, dt):
		return
	var foe = _party_foe(e)
	e.foe = foe
	if foe != null:
		_fight(e, foe, dt)
		return
	# Follow a little behind the player, one on each side.
	if P.up:
		# The watchtower's ramp is narrow: go up it one behind the other.
		if cb.dist(e, P) > 1.8 + 0.8 * members().find(e):
			main._move_toward(e, P.x, P.z, 7.5, dt, true)
		return
	var i := members().find(e)
	var side := -1.0 if i == 0 else 1.0
	var bx: float = P.x - sin(P.face) * 2.4 + cos(P.face) * side * 1.6
	var bz: float = P.z - cos(P.face) * 2.4 - sin(P.face) * side * 1.6
	var d := Vector2(bx - e.x, bz - e.z).length()
	if d > 1.2:
		var spd := 7.5 if d > 4.0 else maxf(P.cur_speed, 3.0)
		main._move_toward(e, bx, bz, spd, dt)
	else:
		e.face = lerp_angle(e.face, P.face, minf(1.0, dt * 4.0))


func _party_foe(e):
	var P = main.P
	var group: Array = [P] + members()
	var t = P.target
	if cb.alive(t) and t.kind == "mob" and not t.evading and cb.dist(P, t) < 40.0 and (P.auto == t or not t.threat.is_empty()):
		# A tank first peels off anything hitting someone else.
		if e.role == "tank":
			var loose = _loose_mob(e, group)
			if loose != null:
				return loose
		return t
	var best = null
	var bd := 35.0
	for m in cb.mobs:
		if not cb.alive(m) or m.evading:
			continue
		var engaged := false
		for g in group:
			if m.threat.has(g):
				engaged = true
				break
		if engaged and cb.dist(e, m) < bd:
			bd = cb.dist(e, m)
			best = m
	return best


func _loose_mob(e, group: Array):
	for m in cb.mobs:
		if not cb.alive(m) or m.evading or m.threat.is_empty():
			continue
		var top = null
		var tv := -1.0
		for k in m.threat:
			if float(m.threat[k]) > tv:
				tv = float(m.threat[k])
				top = k
		if top != e and group.has(top) and cb.dist(e, m) < 25.0:
			return m
	return null


## True when the player has picked this mob (targeted, auto-attacking, walking to it or
## charging it). Roaming adventurers leave it alone until someone hits it, so they never
## steal the player's kill.
func _players_mark(m) -> bool:
	var P = main.P
	return m == P.target or m == P.auto or m == P.charging or m == main.approach


func _ai_roam(e, dt: float) -> void:
	var P = main.P
	if _heal(e, [e], dt):
		return
	var foe = null
	for m in cb.mobs:
		if cb.alive(m) and m.threat.has(e):
			foe = m
			break
	if foe == null and e.foe != null and cb.alive(e.foe) and not e.foe.evading and e.foe.tag != "p" and not (e.foe.tag == "" and _players_mark(e.foe)):
		foe = e.foe
	if foe == null:
		e.scan -= dt
		if e.scan <= 0.0 and e.hp > e.max_hp * 0.7:
			e.scan = 1.0
			var bd := float(data.get("hunt_radius", 16))
			for m in cb.mobs:
				if not cb.alive(m) or m.evading or not m.threat.is_empty() or m.tag != "" or m.lv > e.lv + 1 or _players_mark(m):
					continue
				if Vector2(m.x - e.hx, m.z - e.hz).length() > bd + 6.0 or cb.dist(m, P) < 12.0:
					continue
				var d: float = cb.dist(e, m)
				if d < bd:
					bd = d
					foe = m
	e.foe = foe
	if foe != null:
		if Vector2(foe.x - e.hx, foe.z - e.hz).length() > 40.0:
			e.foe = null
		else:
			_fight(e, foe, dt)
			return
	# Wander around home between hunts.
	if Vector2(e.x - e.hx, e.z - e.hz).length() > 30.0:
		main._move_toward(e, e.hx, e.hz, 6.0, dt)
		return
	e.wander_t -= dt
	if e.wander_t <= 0.0:
		e.wander_t = rng.randf_range(3.0, 9.0)
		e.tx = e.hx + rng.randf_range(-10.0, 10.0)
		e.tz = e.hz + rng.randf_range(-10.0, 10.0)
		e.has_target = main.wd.walkable(e.tx, e.tz, 0.4)
	if e.has_target and main._move_toward(e, e.tx, e.tz, 2.2, dt):
		e.has_target = false


func _chatter(e, dt: float) -> void:
	e.say_cd -= dt
	if e.say_cd > 0.0:
		return
	e.say_cd = rng.randf_range(90.0, 200.0)
	if cb.dist(e, main.P) < 18.0 and e.foe == null:
		var lines: Array = data.get("chatter", [])
		if not lines.is_empty():
			hud.chat("say", e.name + " says: " + str(lines[rng.randi() % lines.size()]))


# ---------------- interface ----------------
func _build_ui() -> void:
	gf_box = hud._panel("group", "Group Finder (G)", 480, 470)
	gf_box.add_child(hud._wrap("Adventurers hunting in Thornwatch Woods. Invite up to two to fight beside you. Companions match your level, follow you and attack your target. Clerics heal. Click a party frame to target a companion.", 13, hud.DIM))
	gf_list = VBoxContainer.new()
	gf_list.add_theme_constant_override("separation", 4)
	gf_box.add_child(gf_list)
	for i in int(data.get("party_size", 2)):
		var pn := PanelContainer.new()
		hud._place(pn, 0, 0, 0, 0, 10, 146 + i * 62, 220, 202 + i * 62)
		pn.mouse_filter = Control.MOUSE_FILTER_STOP
		pn.visible = false
		hud.game_box.add_child(pn)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pn.add_child(v)
		var nm: Label = hud._label("", 14, hud.INK, true)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(nm)
		var bar: Control = hud._bar(Color("#2f9e3a"), Vector2(190, 14))
		v.add_child(bar)
		pn.gui_input.connect(_on_frame_input.bind(i))
		frames.append({"panel": pn, "name": nm, "bar": bar})


func _on_frame_input(ev: InputEvent, i: int) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		var ms := members()
		if i < ms.size():
			main.P.target = ms[i]


func toggle() -> void:
	hud.toggle_panel("group")
	if hud.panels["group"].visible:
		_fill_list()


func refresh_ui() -> void:
	_update_frames()
	if hud.panels.has("group") and hud.panels["group"].visible:
		_fill_list()


func _update_frames() -> void:
	var ms := members()
	for i in frames.size():
		var f: Dictionary = frames[i]
		var pn: PanelContainer = f["panel"]
		if i >= ms.size():
			pn.visible = false
			continue
		var e = ms[i]
		pn.visible = true
		var nm: Label = f["name"]
		nm.text = e.name + "  Lv " + str(e.lv) + " " + e.title
		var sel: bool = main.P.target == e
		nm.add_theme_color_override("font_color", hud.GOLD if sel else hud.INK)
		hud._set_bar(f["bar"], e.hp, e.max_hp, "Dead" if e.dead else "%d / %d" % [int(ceil(e.hp)), int(e.max_hp)])


func _fill_list() -> void:
	hud._clear(gf_list)
	var full := members().size() >= int(data.get("party_size", 2))
	for e in advs:
		var row := HBoxContainer.new()
		gf_list.add_child(row)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 0)
		row.add_child(v)
		var nm: Label = hud._label(e.name + ("  (in your party)" if e.in_party else ""), 16, Color("#9fff9f") if e.in_party else hud.INK, true)
		v.add_child(nm)
		var status := "Fighting" if e.foe != null else "Exploring"
		if e.dead:
			status = "Recovering at the chapel"
		elif e.in_party:
			status = "With you" if e.foe == null else "Fighting beside you"
		var sub: Label = hud._label("Level " + str(e.lv) + " " + e.title + " · " + e.role.capitalize() + " · " + status, 13, hud.DIM)
		v.add_child(sub)
		if e.in_party:
			row.add_child(hud._button("Remove", remove.bind(e)))
		else:
			var b: Button = hud._button("Invite", invite.bind(e))
			b.disabled = full or e.dead
			row.add_child(b)
