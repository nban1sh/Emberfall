extends RefCounted
## Simulated adventurers: other "players" who hunt creatures around Thornwatch Woods,
## the Group Finder (G) that invites up to two of them into your party, and the party frames.
## Companions follow you, fight what you fight, and clerics heal. Data in data/adventurers.json.

const PartyTalk = preload("res://scripts/party_talk.gd")
const Detour = preload("res://scripts/detour.gd")
const BEHIND := 4.0   # seconds a companion may fail to get nearer before being brought to you

var main
var cb
var hud
var data: Dictionary = {}
var advs: Array = []
var rng := RandomNumberGenerator.new()
var talk = PartyTalk.new()   # party_talk.gd: what they say
var pick_up = preload("res://scripts/party_revive.gd").new()   # helping the fallen up
var gear = preload("res://scripts/party_gear.gd").new()   # what each adventurer has earned
var moves = preload("res://scripts/party_moves.gd").new()   # their skills in a fight
var gear_of = null   # whose gear the Group Finder is showing
# interface
var gf_box: VBoxContainer
var gf_list: VBoxContainer
var frames: Array = []   # a small unit_frame.gd for each companion, and the row of effects beside it
var rows: Array = []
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
	gear.main = main_ref
	moves.party = self
	cb = main.combat
	hud = main.hud
	for r in data.get("roster", []):
		_spawn(r)
	talk.setup(main)
	pick_up.setup(self)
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
	# Their own gear counts as extra levels, and never less than half of yours (party_gear.gd).
	var g: int = gear.levels(e.adv_id) if e.in_party and main.items != null else 0
	return float(v[0]) + (main.combat.power(e.lv) - 1.0 + float(g)) * float(v[1])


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
	e.ex["look"] = lk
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
	hud.chat("say", e.name + " joins your party: \"" + talk.line(e.adv_id, "join") + "\"")
	refresh_ui()
	main._save()


func remove(e) -> void:
	if not e.in_party:
		return
	e.in_party = false
	e.foe = null
	_restat(e)
	hud.chat("say", e.name + " leaves your party: \"" + talk.line(e.adv_id, "leave") + "\"")
	if main.P.target == e:
		main.P.target = null
	refresh_ui()
	main._save()


func _bring(e) -> void:
	var P = main.P
	# On the watchtower there is little room, so they arrive right beside you.
	var p := Vector3(P.x, 0, P.z) if P.up else _walkable_near(P.x - sin(P.face) * 3.0, P.z - cos(P.face) * 3.0)
	if not P.up and not _sees(P, p.x, p.z):
		p = Vector3(P.x, 0, P.z)   # never on the far side of a wall
	e.ex.erase("detour")
	e.ex.erase("behind")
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
					main.models.revive(e.m)
					e.lv = main.P.lv
					_restat(e)
					e.hp = e.max_hp
					_bring(e)
	talk.reset()
	pick_up.reset()
	refresh_ui()


func on_death(e) -> void:
	e.respawn_at = cb.now + float(data.get("respawn_seconds", 30))
	e.foe = null
	if e.in_party:
		pick_up.fell(e)
	elif cb._near_player(e):
		hud.event(e.name + " has died.")
	refresh_ui()


# ---------------- behaviour ----------------
func tick(dt: float) -> void:
	var P = main.P
	for e in advs:
		cb._tick_buffs(e, dt)
		gear.redress(e)
		if e.dead:
			if not e.in_party and cb.now > e.respawn_at:
				_revive(e)
		else:
			if e.in_party and (e.lv != P.lv or int(e.ex.get("gear_lv", 0)) != gear.levels(e.adv_id)):
				e.lv = P.lv
				e.ex["gear_lv"] = gear.levels(e.adv_id)
				_restat(e)
			if cb.now - e.combat_t > 5.0 and e.hp < e.max_hp:
				e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.04 * dt)
			e.moving = false
			if e.in_party:
				_ai_member(e, dt)
			else:
				_ai_roam(e, dt)
			if not e.in_party:
				talk.passing(e, dt)
		_place(e, dt)
	pick_up.tick(dt)
	talk.tick(dt)
	_update_frames()
	t_ui += dt
	if t_ui > 0.25:
		t_ui = 0.0
		if hud.panels["group"].visible and gear_of == null:
			_fill_list()


func _revive(e) -> void:
	e.dead = false
	e.hp = e.max_hp
	e.buffs = []
	var root: Node3D = e.m["root"]
	root.rotation.x = 0.0
	main.models.revive(e.m)
	if e.in_party:
		_bring(e)
		talk.about("back", 1.5, "", e)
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
		# down and lying still: the death clip, or tipped onto their back where a body has none
		if not main.models.death_pose(e.m):
			root.rotation.x = lerpf(root.rotation.x, -1.45, minf(1.0, dt * 6.0))
		e.label.visible = e.in_party and pd < 12.0
		e.label.position.y = 1.2
		return
	e.label.position.y = 2.35
	e.label.visible = pd < 34.0
	if e.cast != null:
		main.models.cast_pose(e.m, 1.0)
	elif e.atk_t > 0.0:
		main.models.attack_pose(e.m, e.atk_t / cb.SWING_ANIM)


func _reach(e, foe) -> float:
	return e.reach if e.reach > 0.0 else 1.9 + foe.r


## False when a crypt wall stands between a (someone) and the place x, z: no shooting through stone.
func _sees(a, x: float, z: float) -> bool:
	return main.wd.crypt_sees(a.x, a.z, x, z)


## main.gd _move_toward, going round whatever is too wide to slide past. True once there, or given up.
func _go(e, x: float, z: float, spd: float, dt: float, up: bool = false) -> bool:
	var there := Vector2(x, z)
	var to := there
	if not up and not e.up:   # the watchtower's stairs have waypoints of their own
		to = Detour.toward(main.wd, e, there, dt)
	return main._move_toward(e, to.x, to.y, spd, dt, up) and to == there


func _fight(e, foe, dt: float) -> void:
	var d: float = cb.dist(e, foe)
	var rch := _reach(e, foe)
	var seen := _sees(e, foe.x, foe.z)
	if d > rch or not seen:
		if e.cast == null and not cb.rooted(e):
			if _go(e, foe.x, foe.z, 7.0, dt, foe.up) and (cb.dist(e, foe) > rch or not _sees(e, foe.x, foe.z)):
				# Can't reach it (a tree or wall in the way): give up for a while.
				e.foe = null
				e.scan = 4.0
				return
	else:
		e.face = lerp_angle(e.face, atan2(foe.x - e.x, foe.z - e.z), minf(1.0, dt * 10.0))
	e.act_cd -= dt
	if seen and d <= rch + 0.3 and e.act_cd <= 0.0 and e.cast == null:
		var s := _cs(e)
		e.act_cd = e.swing_time
		e.atk_t = cb.SWING_ANIM
		if e.in_party and moves.strike(e, foe):
			return
		if s.has("fx"):
			if str(s.get("spell", "")) == "fire":
				cb.spells.fireball(e, foe, 0.32)
			else:
				cb.bolt_fx(e, foe, Color(str(s["fx"])))
		cb.deal(e, foe, e.dmg * rng.randf_range(0.88, 1.12), float(s.get("threat", 1.0)))


## A companion's mana never runs dry, so between fights in the crypt it would undo every wound of yours.
func _may_mend(g) -> bool:
	return not (g == cb.main.P and not cb.in_fight() and bool(cb.crypt_rest().get("free_heals_need_fight", false)))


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
	var hv: Array = s.get("heal", [18, 7])
	if e.in_party and moves.help(e, group.filter(_may_mend), float(hv[0]) + cb.power(e.lv) * float(hv[1])):
		return true
	var best = null
	var low := 0.65
	for g in group:
		if not _may_mend(g):
			continue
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
	if not main.wd.walkable(bx, bz, 0.3) or not _sees(P, bx, bz):
		bx = P.x   # their place is inside a tombstone or past a wall: come to you instead
		bz = P.z
	if _left_behind(e, dt):
		_bring(e)
		return
	var d := Vector2(bx - e.x, bz - e.z).length()
	if d > 1.2:
		var spd := maxf(P.cur_speed, 7.5 if d > 4.0 else 3.0)   # they keep up with a faster player
		_go(e, bx, bz, spd, dt)
	else:
		e.face = lerp_angle(e.face, P.face, minf(1.0, dt * 4.0))


## Snagged on something: well away from you and no nearer for a while.
func _left_behind(e, dt: float) -> bool:
	var far: float = cb.dist(e, main.P)
	var s: Array = e.ex.get("behind", [INF, 0.0])
	if far < 8.0:
		s = [INF, 0.0]
	elif far < float(s[0]) - 0.5:
		s = [far, 0.0]
	else:
		s = [s[0], float(s[1]) + dt]
	e.ex["behind"] = s
	return float(s[1]) > BEHIND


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
		if engaged and cb.dist(e, m) < bd and _sees(e, m.x, m.z):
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


# ---------------- interface ----------------
func _build_ui() -> void:
	gf_box = hud._panel("group", "Group Finder ({group})", 480, 470)
	gf_box.add_child(hud._wrap("Adventurers hunting in Thornwatch Woods. Invite up to two to fight beside you. Companions match your level, follow you and attack your target. Clerics heal. Click a party frame to target a companion, or right-click it to see their gear.", 13, hud.DIM))
	gf_list = VBoxContainer.new()
	gf_list.add_theme_constant_override("separation", 4)
	gf_box.add_child(gf_list)
	for i in int(data.get("party_size", 2)):
		var fr = hud.UnitFrame.new(hud, false, true)
		hud._place(fr, 0, 0, 0, 0, 42, 156 + i * 64, 228, 200 + i * 64)
		fr.visible = false
		hud.game_box.add_child(fr)
		fr.gui_input.connect(_on_frame_input.bind(i))
		frames.append(fr)
		var row = hud.StatusRow.new(main)
		row.scale = Vector2(0.8, 0.8)
		hud.game_box.add_child(row)
		rows.append(row)


func _on_frame_input(ev: InputEvent, i: int) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		var ms := members()
		if i >= ms.size():
			return
		if ev.button_index == MOUSE_BUTTON_RIGHT:
			open_gear(ms[i])
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			main.P.target = ms[i]


## Opens the Group Finder on what e wears.
func open_gear(e) -> void:
	if not hud.panels["group"].visible:
		hud.toggle_panel("group")
	_show_gear(e)


func toggle() -> void:
	hud.toggle_panel("group")
	gear_of = null
	if hud.panels["group"].visible:
		_fill_list()


func refresh_ui() -> void:
	_update_frames()
	if hud.panels.has("group") and hud.panels["group"].visible:
		_fill_list()


func _update_frames() -> void:
	var ms := members()
	for i in frames.size():
		var fr = frames[i]
		var e = ms[i] if i < ms.size() else null
		fr.show_for(e, {} if e == null else {"beside": e.title, "name_col": hud.GOLD if main.P.target == e else hud.INK})
		if e != null:
			fr.modulate.a = 1.0 if cb.dist(e, main.P) < fr.FAR else 0.55
		rows[i].show_for(e, fr.position + Vector2(fr.size.x + 6, 10))


func _fill_list() -> void:
	hud._clear(gf_list)
	if gear_of != null:
		_fill_gear(gear_of)
		return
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
			status = "Down" if e.in_party else "Recovering at the chapel"
		elif e.in_party:
			status = "With you" if e.foe == null else "Fighting beside you"
		var sub: Label = hud._label("Level " + str(e.lv) + " " + e.title + " · " + e.role.capitalize() + " · " + status, 13, hud.DIM)
		v.add_child(sub)
		row.add_child(hud._button("Gear", _show_gear.bind(e)))
		if e.in_party:
			row.add_child(hud._button("Remove", remove.bind(e)))
		else:
			var b: Button = hud._button("Invite", invite.bind(e))
			b.disabled = full or e.dead
			row.add_child(b)


func _show_gear(e) -> void:
	gear_of = e
	_fill_list()


## What one adventurer wears, with the usual card for each piece under the mouse.
func _fill_gear(e) -> void:
	var head := HBoxContainer.new()
	gf_list.add_child(head)
	var nm: Label = hud._label(e.name + "'s gear", 16, hud.INK, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nm)
	head.add_child(hud._button("Back", _show_gear.bind(null)))
	var own: int = gear.own_levels(e.adv_id)
	var say := "Worth %d extra levels." % own
	if e.in_party and gear.levels(e.adv_id) > own:
		say = "Worth %d extra levels. They fight with %d, half of what yours is worth." % [own, gear.levels(e.adv_id)]
	gf_list.add_child(hud._wrap(say, 13, hud.DIM))
	var mine: Dictionary = gear.worn.get(e.adv_id, {})
	if mine.is_empty():
		gf_list.add_child(hud._wrap("Nothing earned yet. Take them into the crypt.", 14))
	var items = main.items
	for slot in items.data["slot_order"]:
		if not mine.has(slot):
			continue
		var id := str(mine[slot])
		var kind := str(items.slot_kind(slot))
		var l: Label = hud._label("%s:  %s" % [str(items.data["slots"].get(kind, kind)), str(items.item(id)["name"])], 14, items.rarity_color(id))
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		main.inv_ui.hook_tip(l, id)
		gf_list.add_child(l)
