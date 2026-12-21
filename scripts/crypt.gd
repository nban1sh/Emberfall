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
const BONY := {"skeleton": Color(1.0, 0.5, 0.15), "warden": Color(1.0, 0.35, 0.1), "bonecaller": Color(0.45, 0.85, 1.0),
	"gaol_skeleton": Color(0.55, 1.0, 0.75), "gaol_warden": Color(0.45, 0.95, 0.65), "keeper_hollis": Color(0.7, 1.0, 0.8),
	"ember_dead": Color(1.0, 0.45, 0.05), "ember_brute": Color(1.0, 0.3, 0.0)}
# Deep creatures that get a look of their own: dark chitin for the spiders, the dragon's size.
const DEEP_LOOK := {"cave_lurker": "chitin", "brood_queen": "chitin", "vhalgrath": "dragon"}
var _chitin: StandardMaterial3D

# Bone tint for the deep undead: green-grey gaol bones, scorched vault bones.
const BONE_TINT := {"warden": Color(0.85, 0.82, 0.75), "gaol_skeleton": Color(0.72, 0.76, 0.66), "gaol_warden": Color(0.68, 0.72, 0.62),
	"keeper_hollis": Color(0.75, 0.78, 0.7), "ember_dead": Color(0.42, 0.33, 0.28), "ember_brute": Color(0.36, 0.28, 0.24)}

# Deep-crypt thread, Dec 19: twelve levels. What the player has opened, found and read down there is
# kept in its own small save file, so main.gd's save stays as it is.
const DEEP_SAVE := "user://emberfall_deep.json"
const PART_TEXT := {
	"gaol": "Older stone. Iron. The smell of the damp and the long dead. This was a prison before it was a tomb.",
	"deep": "The masonry ends in broken rock. These caves were never dug by men, and something has been digging in them since.",
	"vault": "Black stone, warm to the touch. The air shimmers. Whatever Aldmere was built to keep, it is down here."}
var deep := {"name": "", "seals": [], "attuned": [], "read": [], "parts": []}
var deep_loaded := false
var seal_msg_t := 0.0
var near_way := ""            # id of the waystone the player stands at
var panel: PanelContainer     # waystone and reading window
var pending_lore = null
# Monsters on crypt levels the player isn't on are taken out of combat's list ("parked") and put
# back when the player arrives, so 400-odd crypt monsters don't run their AI every frame.
var parked := {}              # level -> Array of mobs
var parked_once := false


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
	if not deep_loaded:
		_load_deep()
	var lv: int = wd.crypt_level((P.x / wd.C) - wd.CT0) if inside else 0
	if lv != level:
		level = lv
		if lv > 0:
			cb.build_level(lv)
			_theme(lv)
			var li: Dictionary = wd.cr.get("level_info", [])[lv - 1]
			main.hud.banner(str(li.get("name", "")), str(li.get("part", wd.cr.get("name", ""))) + ", level " + str(lv) + " of " + str(wd.cr.get("level_info", []).size()))
			var th := str(li.get("theme", "barrow"))
			if PART_TEXT.has(th) and not deep["parts"].has(th):
				deep["parts"].append(th)
				_save_deep()
				main.hud.chat("sys", str(PART_TEXT[th]))
		cb.show_level(lv)
		_park(lv)
	if not parked_once:
		parked_once = true
		_park(level)
	t_slow -= dt
	if t_slow <= 0.0:
		t_slow = 0.5
		_dress_undead()
		_chests()
		_cull()
		_seals()
		# make the next level's walls ahead of time, so its stair doesn't stall
		if level > 0 and not cb.prebuild_busy():
			for n in [level + 1, level - 1]:
				if n >= 1 and n <= wd.cr.get("level_info", []).size() and not cb.levels.has(n):
					cb.prebuild(n)
					break
	if not inside or P.dead:
		return
	seal_msg_t -= dt
	_stairs()
	_waystones()
	_lore_tags()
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
	env.fog_light_color = env.fog_light_color.lerp(Color(str(cfg.get("fog_color", "#000000"))), u)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(str(cfg.get("ambient", "#50566e"))), u)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, float(cfg.get("ambient_energy", 0.4)), u)
	env.tonemap_exposure = lerpf(env.tonemap_exposure, 1.15, u)


# ---------------- stairs ----------------
func _stairs() -> void:
	var P = main.P
	for s in cb.stairs:
		if int(s["level"]) != level:
			continue
		var p: Vector3 = s["pos"]
		var d := Vector2(p.x - P.x, p.z - P.z).length()
		var tag = s["tag"]
		var sealed := is_sealed(s)
		if tag != null:
			tag.visible = d < 9.0
			tag.text = str(s["label"]) + ("\n(sealed)" if sealed else "")
		if s.get("seal") != null and is_instance_valid(s["seal"]):
			(s["seal"] as Node3D).visible = sealed
		if sealed:
			if d < 2.2 and seal_msg_t <= 0.0:
				seal_msg_t = 6.0
				main.hud.error(str(s["sealed_text"]))
			continue
		if d < 1.25 and main.door_cd <= 0.0:
			cb.build_level(wd.crypt_level((s["to"].x / wd.C) - wd.CT0))
			main.teleport(s["to"], float(s["face"]))
			main.hud.chat("sys", "You take the stair " + ("down" if s["dir"] == "down" else "up") + ".")
			return


## A stair stays shut until the boss named in barrow.json "sealed_by" has been killed once.
func is_sealed(s: Dictionary) -> bool:
	var by := str(s.get("sealed_by", ""))
	return by != "" and not deep["seals"].has(by)


func _seals() -> void:
	for s in cb.stairs:
		var by := str(s.get("sealed_by", ""))
		if by == "" or deep["seals"].has(by):
			continue
		for m in all_mobs():
			if str(m.mob_type) == by and m.dead:
				deep["seals"].append(by)
				_save_deep()
				var txt: String = {"hollow_king": "Behind the Hollow King's throne, a seal of cold iron cracks and falls away.",
					"gaoler": "Brannoc's keys clatter to the floor. The chains on the deep stair fall slack.",
					"skrag": "Skrag's magic dies with him. The hot rock across the stair cools and crumbles."}.get(by, "A seal breaks somewhere in the dark.")
				main.hud.banner("A way opens below", "")
				main.hud.chat("sys", txt)
				break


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
		if not is_instance_valid(node):
			continue
		var p: Vector3 = t["pos"]
		var near := Vector2(p.x - P.x, p.z - P.z).length()
		var fire := str(t.get("kind", "spikes")) == "fire"
		if f < 0.06 and not t.get("sprung", false):
			t["sprung"] = true
			if near < 8.0:
				main.sfx("spikes" if not fire else "magic", clampf(1.2 - near / 8.0, 0.2, 1.0))
		elif f >= 0.06:
			t["sprung"] = false
		if fire:
			var fl: Node3D = node.get_node_or_null("flame")
			if fl != null:
				fl.scale = Vector3(1.0, maxf(0.05, rise * (1.0 + 0.15 * sin(clock * 23.0))), 1.0)
			var li: OmniLight3D = node.get_node_or_null("light")
			if li != null:
				li.light_energy = rise * 2.6
		else:
			node.position.y = p.y - 0.9 + rise * 0.9
		if rise > 0.7 and trap_cd <= 0.0 and Vector2(p.x - P.x, p.z - P.z).length() < 0.95:
			trap_cd = 1.0
			var a := roundi(P.max_hp * float(t["damage"]))
			P.hp -= a
			main.combat.float_text(P, str(a), Color("#ff5a4a"))
			main.sfx("hurt")
			main.hud.chat("sys", ("Spikes tear at you for " if str(t.get("kind", "spikes")) != "fire" else "Fire from the vent burns you for ") + str(a) + ".")
			if P.hp <= 0.0:
				main.combat.kill(P)


# ---------------- chests and urns ----------------
## Each chest is a lootable container in items.gd, filled from its loot table in items.json the
## first time it is needed. A looted chest stays empty until the game is restarted.
func _chests() -> void:
	var it = main.items
	for i in cb.chests.size():
		var s: Dictionary = chest_state[i]
		if s["looted"] or cb.chests[i]["node"] == null:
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
	if lv > 0:
		e.lv = int(wd.cr["level_info"][lv - 1].get("mob_levels", [e.lv, e.lv])[1])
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
	if panel != null and panel.visible:
		return
	# a story piece under the cursor: read it (walk over first if it's far)
	for l in cb.lore:
		if int(l["level"]) != level or l["node"] == null:
			continue
		var lp: Vector3 = l["pos"] + Vector3(0, 1.0, 0)
		if cam.is_position_behind(lp) or lp.distance_to(cam.position) > 40.0:
			continue
		if cam.unproject_position(lp).distance_to(mp) < 70.0:
			get_viewport().set_input_as_handled()
			if Vector2(lp.x - P.x, lp.z - P.z).length() < 3.0:
				read_lore(l)
			else:
				pending_lore = l
				main.approach = null
				main.ctx = lp.x
				main.ctz = lp.z
				main.click_target = true
			return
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
		_deep_damage(m)
		if m.m != null and DEEP_LOOK.has(str(m.mob_type)):
			_dress_deep(m)
		if not BONY.has(str(m.mob_type)) or m.m == null:
			continue
		var root: Node3D = m.m["root"]
		if root.has_meta("bones_dressed") or root.has_meta("bones_failed"):
			continue
		var tint: Color = BONE_TINT.get(str(m.mob_type), Color(1, 1, 1))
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
		var on := my > 0 and ml == my
		root.visible = on
		# off-level monsters stop animating too (their AI still runs, nothing can reach them)
		root.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


# ---------------- deep-crypt save ----------------
func _load_deep() -> void:
	if main.P == null:
		return
	deep_loaded = true
	if FileAccess.file_exists(DEEP_SAVE):
		var f := FileAccess.open(DEEP_SAVE, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary and str(d.get("name", "")) == str(main.P.name):
				for k in ["seals", "attuned", "read", "parts"]:
					deep[k] = d.get(k, [])
	deep["name"] = str(main.P.name)
	if not deep["attuned"].has("barrow"):
		deep["attuned"].append("barrow")


func _save_deep() -> void:
	var f := FileAccess.open(DEEP_SAVE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(deep))


## Light, fog and ambient for the level's part (barrow.json "runtime_themes"), over the base "runtime".
func _theme(lv: int) -> void:
	var li: Dictionary = wd.cr["level_info"][lv - 1]
	cfg = wd.cr.get("runtime", {}).duplicate()
	var t: Dictionary = wd.cr.get("runtime_themes", {}).get(str(li.get("theme", "barrow")), {})
	for k in t:
		cfg[k] = t[k]
	# The build thread's lighting.json "crypt_moods" (main.crypt_mood) wins where it has a value.
	if main.has_method("crypt_mood"):
		var mood: Dictionary = main.crypt_mood(lv)
		for k in ["ambient", "ambient_energy", "fog_density", "fog_color"]:
			if mood.has(k):
				cfg[k] = mood[k]
		if mood.has("lamp_color"):
			cfg["light_color"] = mood["lamp_color"]
	light.light_color = Color(str(cfg.get("light_color", "#ffd2a0")))
	light.omni_range = float(cfg.get("light_range", 11.0))


# ---------------- waystones ----------------
## Standing at a waystone attunes it; the window then lists every attuned stone to travel to.
func _waystones() -> void:
	var P = main.P
	var at := ""
	for w in cb.waystones:
		if int(w["level"]) != level or w["node"] == null:
			continue
		var p: Vector3 = w["pos"]
		var d := Vector2(p.x - P.x, p.z - P.z).length()
		var n: Node3D = w["node"]
		var tag: Label3D = n.get_node_or_null("tag")
		if tag != null:
			tag.visible = d < 9.0
			tag.text = "Waystone: " + str(w["name"])
		var ring: Node3D = n.get_node_or_null("ring")
		if ring != null:
			ring.rotation.y = clock * 0.8
		if d < 1.9:
			at = str(w["id"])
			if not deep["attuned"].has(at):
				deep["attuned"].append(at)
				_save_deep()
				main.hud.banner("Waystone attuned", str(w["name"]))
				main.hud.chat("sys", "The waystone hums as you touch it. You can travel here from any waystone you have touched.")
				main.sfx("magic")
	if at != near_way:
		near_way = at
		if at != "":
			_open_waystone(at)
		elif panel != null and panel.visible and panel.get_meta("kind", "") == "way":
			panel.visible = false


func travel(id: String) -> void:
	for w in cb.waystones:
		if str(w["id"]) == id:
			cb.build_level(int(w["level"]))
			if panel != null:
				panel.visible = false
			main.teleport(w["to"], PI)
			main.hud.chat("sys", "The waystone's light folds round you, and you stand at " + str(w["name"]) + ".")
			near_way = id
			return


func _panel() -> PanelContainer:
	if panel != null:
		return panel
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.2
	panel.offset_left = -210
	panel.offset_right = 210
	panel.visible = false
	var parent: Node = main.hud.get("ui_root")
	if parent == null:
		parent = main.hud
	parent.add_child(panel)
	return panel


func _clear_panel() -> VBoxContainer:
	var p := _panel()
	for c in p.get_children():
		p.remove_child(c)
		c.queue_free()
	var mg := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mg.add_theme_constant_override("margin_" + side, 14)
	p.add_child(mg)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	mg.add_child(vb)
	return vb


func _open_waystone(here: String) -> void:
	var vb := _clear_panel()
	panel.set_meta("kind", "way")
	var t := Label.new()
	t.text = "Waystone"
	t.add_theme_font_size_override("font_size", 22)
	vb.add_child(t)
	var sub := Label.new()
	sub.text = "Travel to a waystone you have touched:"
	vb.add_child(sub)
	for w in cb.waystones:
		var id := str(w["id"])
		if id == here or not deep["attuned"].has(id):
			continue
		var b := Button.new()
		b.text = str(w["name"]) + "  (level " + str(w["level"]) + ")"
		b.pressed.connect(travel.bind(id))
		vb.add_child(b)
	if vb.get_child_count() == 2:
		sub.text = "No other waystone is attuned yet. Touch the waystones deeper down to travel between them."
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func(): panel.visible = false)
	vb.add_child(close)
	panel.visible = true


# ---------------- story pieces ----------------
func _lore_tags() -> void:
	var P = main.P
	for l in cb.lore:
		if int(l["level"]) != level or l["node"] == null:
			continue
		var p: Vector3 = l["pos"]
		var d := Vector2(p.x - P.x, p.z - P.z).length()
		var tag: Label3D = (l["node"] as Node3D).get_node_or_null("tag")
		if tag != null:
			tag.visible = d < 8.0
			tag.text = str(l["title"]) + ("" if deep["read"].has(l["id"]) else "\n(click to read)")
	if pending_lore != null:
		var lp: Vector3 = pending_lore["pos"]
		if Vector2(lp.x - P.x, lp.z - P.z).length() < 2.6:
			read_lore(pending_lore)
			pending_lore = null


func read_lore(l: Dictionary) -> void:
	main.click_target = false
	var vb := _clear_panel()
	panel.set_meta("kind", "lore")
	var t := Label.new()
	t.text = str(l["title"])
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color("#ffe2a8"))
	vb.add_child(t)
	var body := Label.new()
	body.text = str(l["text"])
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(390, 0)
	vb.add_child(body)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func(): panel.visible = false)
	vb.add_child(close)
	panel.visible = true
	if not deep["read"].has(l["id"]):
		deep["read"].append(l["id"])
		_save_deep()
		main.hud.chat("sys", "You read: " + str(l["title"]) + ".")


func _dress_deep(m) -> void:
	var root: Node3D = m.m["root"]
	if root.has_meta("deep_dressed"):
		return
	root.set_meta("deep_dressed", true)
	match DEEP_LOOK[str(m.mob_type)]:
		"chitin":
			if _chitin == null:
				_chitin = StandardMaterial3D.new()
				_chitin.albedo_color = Color("#3a2a1e")
				_chitin.roughness = 0.4
				_chitin.metallic_specular = 0.5
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = _chitin
		"dragon":
			# a big body: melee reaches it from further out, and nothing walks inside it
			m.r = 2.2
			# embers glowing along its edges, so the black hide reads against the dark
			var sh := Shader.new()
			sh.code = "shader_type spatial;\nrender_mode blend_add, unshaded, cull_back;\nvoid fragment() {\n\tfloat f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);\n\tALBEDO = vec3(1.0, 0.32, 0.06) * f * 1.4;\n}\n"
			var ov := ShaderMaterial.new()
			ov.shader = sh
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_overlay = ov
			var l := OmniLight3D.new()
			l.light_color = Color("#ff5a20")
			l.light_energy = 1.6
			l.omni_range = 9.0
			l.position = Vector3(0, 3.0, 2.0)
			root.add_child(l)


# ---------------- parking monsters off-level ----------------
func _park(lv: int) -> void:
	var cmb = main.combat
	for m in cmb.mobs.duplicate():
		if not wd.in_crypt(m.x, m.z):
			continue
		var ml: int = wd.crypt_level((m.x / wd.C) - wd.CT0)
		if ml == lv or ml == 0:
			continue
		cmb.mobs.erase(m)
		if not parked.has(ml):
			parked[ml] = []
		parked[ml].append(m)
		m.threat.clear()
		if m.m != null and is_instance_valid(m.m["root"]):
			m.m["root"].visible = false
			m.m["root"].process_mode = Node.PROCESS_MODE_DISABLED
		if m.label != null:
			m.label.visible = false
		if main.P != null and main.P.target == m:
			main.P.target = null
	if parked.has(lv):
		for m in parked[lv]:
			if not cmb.mobs.has(m):
				cmb.mobs.append(m)
		parked.erase(lv)


## Every crypt monster, in combat's list or parked.
func all_mobs() -> Array:
	var out: Array = main.combat.mobs.duplicate()
	for k in parked:
		out.append_array(parked[k])
	return out


## Gear doesn't grow past the barrow's yet, while monster damage grows with level, so deeper down a
## pack would kill much faster than one in the barrow. Deep monsters hit a little softer to keep
## that in hand: still harder floor by floor, never a wall (deep-crypt thread, Dec 19).
func _deep_damage(m) -> void:
	if m.kind != "mob" or not wd.in_crypt(m.x, m.z):
		return
	var ml: int = wd.crypt_level((m.x / wd.C) - wd.CT0)
	if ml < 4:
		return
	var rules: Dictionary = main.combat.ed.get("rules", {})
	var raw: float = (float(rules.get("damage_base", 3)) + m.lv * float(rules.get("damage_per_level", 2.4))) * (float(rules.get("rare_damage_mult", 1.25)) if m.rare else 1.0)
	var base: float = float(m.ex.get("base_dmg", m.dmg))
	if absf(base - raw) <= 0.01:
		var f := deep_damage_factor(int(m.lv))
		var ratio: float = m.dmg / maxf(base, 0.01)
		m.ex["base_dmg"] = raw * f
		m.dmg = raw * f * ratio
	# health too: a fresh spawn has exactly the rules' health; softened once, it no longer matches
	var td: Dictionary = main.combat.ed["types"].get(str(m.mob_type), {})
	var raw_hp: float = roundf((float(rules.get("hp_base", 45)) + m.lv * float(rules.get("hp_per_level", 30))) * (float(rules.get("rare_hp_mult", 1.8)) if m.rare else 1.0) * float(td.get("hp_mult", 1.0)))
	if absf(m.max_hp - raw_hp) <= 0.5:
		var fh := deep_health_factor(int(m.lv))
		var part: float = m.hp / maxf(m.max_hp, 1.0)
		m.max_hp = roundf(raw_hp * fh)
		m.hp = m.max_hp * part


## How much a deep monster's health is lowered (1.0 at level 6, about 0.6 at 18).
static func deep_health_factor(mlv: int) -> float:
	return clampf(pow(225.0 / (45.0 + 30.0 * float(mlv)), 0.6), 0.55, 1.0)


## How much a deep monster of this level's hits are softened (1.0 at level 7, about 0.7 at 20).
static func deep_damage_factor(mlv: int) -> float:
	var hp_ratio := (541.0 + float(mlv + 1 - 7) * 21.0) / 541.0
	var dmg_ratio := 17.4 / (3.0 + 2.4 * float(mlv))
	return clampf(pow(hp_ratio * dmg_ratio, 0.6), 0.65, 1.0)
