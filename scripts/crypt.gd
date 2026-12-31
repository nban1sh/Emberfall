## The Barrow of the Stones while the game runs: the dark and the player's own light, stairs
## between the levels, ambushes, spike traps, chests, breakable urns and bony undead.
## Owned by the crypt thread. main.gd adds one of these as a child after the world is built.
extends Node

const LazySkin = preload("res://scripts/lazy_skin.gd")
const SkeletonModel = preload("res://scripts/skeleton_model.gd")
const CryptSecrets = preload("res://scripts/crypt_secrets.gd")
const CryptSurprises = preload("res://scripts/crypt_surprises.gd")
const CryptFallen = preload("res://scripts/crypt_fallen.gd")
const CryptSparks = preload("res://scripts/crypt_sparks.gd")
const LastDoor = preload("res://scripts/last_door.gd")
const LAST_DOOR := "last_door"   # a place set_out() can go to besides the waystones
const CANDLE := "candle"         # another: where the player lit a Homeward Candle (portal.gd)

var main
var wd
var cb                    # crypt_builder.gd, with the chests, traps, urns and stairs it built
var light: OmniLight3D
var sparks: MultiMeshInstance3D   # in the air over the embers of the deeper floors (crypt_sparks.gd)
var level := 0            # crypt level the player is on, 0 outside
var base_fog := -1.0
var clock := 0.0
var t_slow := 0.0
var trap_cd := 0.0
var ambient_t := 12.0      # seconds to the next distant whisper, chain or groan
var pending_urn = null
var events := {}          # id -> {"armed": bool, "mobs": Array, "t": float}
var secrets               # crypt_secrets.gd: the hidden rooms
var surprises             # crypt_surprises.gd: shrines, oil, the hunter, prisoners
var fallen                # crypt_fallen.gd: who has died on this trip and stays dead
var last_door             # last_door.gd: the door to the last boss
var chest_state: Array = []   # per chest: {"c": corpse dict or null, "looted": bool}
var cfg := {}

# Undead that wear the bone model, and how their eyes glow.
const BONY := {"skeleton": Color(1.0, 0.5, 0.15), "warden": Color(1.0, 0.35, 0.1), "bonecaller": Color(0.45, 0.85, 1.0),
	"gaol_skeleton": Color(0.55, 1.0, 0.75), "gaol_warden": Color(0.45, 0.95, 0.65), "keeper_hollis": Color(0.7, 1.0, 0.8),
	"ember_dead": Color(1.0, 0.45, 0.05), "ember_brute": Color(1.0, 0.3, 0.0),
	"palace_guard": Color(1.0, 0.72, 0.3), "marble_guard": Color(1.0, 0.6, 0.2)}
# Deep creatures that get a look of their own: dark chitin for the spiders, the demon's size.
const DEEP_LOOK := {"cave_lurker": "chitin", "bone_weaver": "bone", "brood_queen": "chitin", "vhalgrath": "demon"}
var _chitin: StandardMaterial3D
var _pale: ShaderMaterial

# Bone tint for the deep undead: green-grey gaol bones, scorched vault bones.
const BONE_TINT := {"warden": Color(0.85, 0.82, 0.75), "gaol_skeleton": Color(0.76, 0.82, 0.76), "gaol_warden": Color(0.72, 0.78, 0.72),
	"keeper_hollis": Color(0.75, 0.78, 0.7), "ember_dead": Color(0.62, 0.46, 0.38), "ember_brute": Color(0.55, 0.4, 0.33),
	"palace_guard": Color(0.84, 0.76, 0.64), "marble_guard": Color(0.5, 0.46, 0.47)}

# Deep-crypt thread, Dec 19: twelve levels (fifteen since the Buried Court). What the player has opened, found and read down there is
# kept in its own small save file, so main.gd's save stays as it is.
var DEEP_SAVE := "user://emberfall_deep_1.json"   # the character slot's own crypt save, set by main.use_slot
const PART_TEXT := {
	"gaol": "Older stone. Iron. The smell of the damp and the long dead. This was a prison before it was a tomb.",
	"deep": "The masonry ends in broken rock. These caves were never dug by men, and something has been digging in them since.",
	"vault": "Black stone, warm to the touch. The air shimmers. Whatever Aldmere was built to keep, it is down here.",
	"court": "Black marble and candlelight. Somebody has swept the stairs. Far off there is a sound like a great many people sitting very still."}
var deep := {"name": "", "seals": [], "attuned": [], "read": [], "parts": [], "lit": [], "lifted": [],
	"found": [], "uncursed": [], "looted": [], "spotted": [],     # hidden rooms opened, their curses broken, their chests emptied
	"walked": [],      # floors the player has set foot on
	"rescued": [],     # prisoners led out, who live in the fort now (crypt_surprises.gd)
	"blessed": []}     # "shrine" once blessed there, "door_seen" and "door_open" for the last door
var deep_loaded := false
var seal_msg_t := 0.0
var near_way := ""            # id of the waystone the player stands at
var in_camp := ""             # id of the safe camp the player stands in (barrow.json camps)
var camps_seen := {}          # camps already named to the player since the game started
var outdoor: Array = []        # the waystones outdoors, the fort's first
var fort_way: Dictionary = {}  # the waystone in Fort Aldmere: {"id", "name", "level": 0, "pos", "to", "node"}
var panel: PanelContainer     # waystone and reading window
var pending_lore = null
# Monsters on crypt levels the player isn't on are taken out of combat's list ("parked") and put
# back when the player arrives, so 400-odd crypt monsters don't run their AI every frame.
var parked := {}              # level -> Array of mobs
var parked_once := false
# The light loop: braziers the player lights, and how lit the floor is.
var lit_frac := 0.0           # share of this floor's braziers that burn
var gloom := 0.0              # 1 out in the halls, 0 in a boss's room or a safe camp, which keep their own light
var gloom_at := 0             # the floor that was worked out for
var pending_beacon = null
var lit_label: Label       # what a key does here, low in the middle of the screen
var status_label: Label    # the hidden rooms found and a prisoner being led, at the top


func setup(main_ref) -> void:
	main = main_ref
	wd = main.wd
	cb = main.wb.crypt_build
	cfg = wd.cr.get("runtime", {})
	light = OmniLight3D.new()
	light.light_color = Color(str(cfg.get("light_color", "#ffd2a0")))
	light.omni_range = float(cfg.get("light_range", 11.0))
	light.light_energy = float(cfg.get("light_energy", 1.6))
	light.omni_attenuation = float(cfg.get("light_attenuation", 1.1))
	light.visible = false
	main.world_root.add_child(light)
	sparks = CryptSparks.new()
	light.add_child(sparks)      # it goes where the player goes, and is hidden outdoors
	if cb != null:
		sparks.setup(float(wd.cr.get("floor_y", -40.0)), cb.sparks(wd.cr.get("level_info", []).size()))
	for ev in wd.cr.get("events", []):
		events[str(ev["id"])] = {"armed": true, "mobs": [], "t": 0.0}
	if cb != null:
		for i in cb.chests.size():
			chest_state.append({"c": null, "looted": false})
	secrets = CryptSecrets.new()
	secrets.setup(self)
	surprises = CryptSurprises.new()
	surprises.setup(self)
	fallen = CryptFallen.new()
	fallen.setup(main)
	_outdoor_waystones()
	last_door = LastDoor.new()
	last_door.setup(main)


## The stones outdoors: the one in the fort's square (barrow.json "fort_waystone") and the one on the
## closed Kingsroad (the zone's "waystone"). The fort's is always attuned: a character can come home from
## any other, and go back to any they have touched. Quitting to the title keeps the scenery but not the
## nodes under world_root, so they are made anew with each game.
func _outdoor_waystones() -> void:
	outdoor = []
	if cb == null:
		return
	for w: Dictionary in [wd.cr.get("fort_waystone", {}), wd.d.get("waystone", {})]:
		if not w.has("to"):
			continue
		var at: Vector3 = wd.tw(float(w["at"][0]), float(w["at"][1]))
		var low := INF
		var high := -INF
		for k in 8:   # the ground round its foot: it stands on the highest and reaches down to the lowest
			var a := k / 8.0 * TAU
			var y: float = wd.floor_y(at.x + cos(a) * 0.9, at.z + sin(a) * 0.9)
			low = minf(low, y)
			high = maxf(high, y)
		at.y = high
		outdoor.append({"id": str(w["id"]), "name": str(w["name"]), "level": 0, "pos": at,
			"to": wd.tw(float(w["to"][0]), float(w["to"][1])), "node": cb.props.waystone_at(main.world_root, at, high - low + 0.1)})
	if not outdoor.is_empty():
		fort_way = outdoor[0]


const DRESS_AT_ONCE := 4     # undead given their looks in one frame: a whole floor's at once is a hitch
var undressed := false       # some on this floor still wait for theirs
var leave_out := true    # whether what stands behind walls is left out of the picture; the speed test turns it off to compare
var _round: Array = []   # what is still to do of the twice-a-second round: one job a frame, or together they are a hitch


func _process(delta: float) -> void:
	if main == null or not main.started or main.P == null or cb == null:
		return
	var dt := minf(delta, 0.1)
	clock += dt
	var P = main.P
	var inside: bool = wd.in_crypt(P.x, P.z)
	_dark(inside, dt)
	light.visible = inside
	if inside:
		light.position = Vector3(P.x, P.y + 3.5, P.z)
		RenderingServer.global_shader_parameter_set("crypt_player", Vector3(P.x, P.y, P.z))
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
			if not deep["walked"].has(lv):
				deep["walked"].append(lv)
				_save_deep()
			var li: Dictionary = wd.cr.get("level_info", [])[lv - 1]
			var th := str(li.get("theme", "barrow"))
			if PART_TEXT.has(th) and not deep["parts"].has(th):
				deep["parts"].append(th)
				_save_deep()
				main.hud.event(str(PART_TEXT[th]))
		cb.show_level(lv)
		main.omens.enter(lv)   # first: a new trip rolls the surprises afresh, and they look at the omen
		surprises.enter(lv)
		_park(lv)
		main.omens.settle()
		main.bounties.enter(lv)
		if lv > 0:
			var li: Dictionary = wd.cr["level_info"][lv - 1]
			main.hud.banner(str(li.get("name", "")), str(li.get("part", wd.cr.get("name", ""))) + ", level " + str(lv) + " of " + str(wd.cr.get("level_info", []).size()) + "\nOmen: " + str(main.omens.current()["name"]))
		_beacons()
		undressed = lv > 0
	if not parked_once:
		parked_once = true
		_park(level)
	# What stands wholly behind the crypt's rock, or the fort's walls and houses, is not drawn.
	var eye: Vector3 = main.cam.global_position
	main.get_viewport().use_occlusion_culling = leave_out and (cb.hides(level, eye) if level > 0 else main.wb.fort.hides(eye, main.cam.far))
	main.omens.tick(dt)
	main.bounties.tick(dt)
	if going != "":
		_set_out_tick(dt)
	t_slow -= dt
	if t_slow <= 0.0 and _round.is_empty():
		t_slow = 0.5
		undressed = true
		_round = [fallen.flush, _chests, _cull, _seals, _beacons, _spot_braziers, _make_ahead]
	if not _round.is_empty():
		(_round.pop_front() as Callable).call()
	if undressed:
		undressed = not _dress_undead(DRESS_AT_ONCE)
	elif Engine.get_process_frames() % 3 == 0:
		_dress_ahead()
	surprises.tick(dt)
	if not inside:
		fallen.tick()
	if not inside and not P.dead:
		_waystones()
	last_door.tick(dt)
	main.shrine.tick()
	if not inside or P.dead:
		_light_hud(false)
		return
	seal_msg_t -= dt
	_stairs()
	_waystones()
	_warm()
	_camp()
	_lore_tags()
	_events(dt)
	_traps(dt)
	secrets.tick(dt)
	# Now and then something stirs out in the dark.
	ambient_t -= dt
	if ambient_t <= 0.0:
		ambient_t = randf_range(18.0, 40.0)
		main.sfx("crypt_ambient", randf_range(0.6, 1.0))
	_light_hud(main.fights == null or not main.fights.busy())
	if pending_beacon != null and Vector2(pending_beacon["pos"].x - P.x, pending_beacon["pos"].z - P.z).length() < 2.8:
		_light_beacon(pending_beacon)
		pending_beacon = null
	if pending_urn != null and Vector2(pending_urn["pos"].x - P.x, pending_urn["pos"].z - P.z).length() < 2.4:
		_break_urn(pending_urn)
		pending_urn = null


## The last job of the round.
func _make_ahead() -> void:
	# make the next level's walls ahead of time, so its stair doesn't stall
	# and those of the floors a waystone can take the player to
	if (level > 0 or near_way != "") and going == "" and not cb.prebuild_busy():
		var near: Array = [level + 1, level - 1] if level > 0 else []
		var far: Array = cb.waystones.filter(func(w): return is_attuned(str(w["id"]))).map(func(w): return int(w["level"]))
		for n in (far + near if near_way != "" else near + far):
			if n >= 1 and n <= wd.cr.get("level_info", []).size() and not cb.ready(n):
				cb.prebuild(n)
				break


# ---------------- light and dark ----------------
const GLOOM_TIME := 1.5   # seconds the gloom takes to draw back at a boss's door or a camp, and to close in again
const FARTHEST := 170.0   # metres; the longest line of sight on any floor is 150 (tests/crypt_sight_check.gd)


## Inside, the world is almost black: thick black fog, a dim cold ambient, and only the player's
## light and the lit rooms to see by. Runs after day_night.gd has set the sky each frame.
func _dark(inside: bool, dt: float) -> void:
	var env: Environment = main.sky.env
	var u: float = main.sky.under
	# The sun gives no light down here, but as long as it is there the graphics card draws its shadows and works
	# them out for every pixel. And lamps are sorted by depth in 32 steps of the view distance, stone in 16, so
	# seeing no further than there is anything to see means fewer lamps a pixel and less drawn behind stone.
	main.sky.sun.visible = u < 1.0
	main.cam.far = minf(main.gfx.view_distance + 80.0, FARTHEST) if u >= 1.0 else main.gfx.view_distance + 80.0
	if u <= 0.0:
		_half_light(Color.BLACK, 0.0, 0.0)
		base_fog = env.fog_density
		env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
		env.background_mode = Environment.BG_SKY
		return
	if base_fog < 0.0:
		base_fog = env.fog_density
	# the light loop: the more of a floor's braziers are lit, the further the dark draws back
	var ll: Dictionary = wd.cr.get("light_loop", {})
	var amb_c := Color(str(cfg.get("ambient", "#50566e")))
	var amb_e := float(cfg.get("ambient_energy", 0.4))
	var fm := 1.0
	# How much darker still the halls are while their braziers are cold. It is gone once all of them burn.
	var here := level if inside else 0
	var to := 0.0 if _keeps_light() else 1.0
	gloom = move_toward(gloom, to, dt / GLOOM_TIME) if gloom_at == here else to
	gloom_at = here
	var dim := float(cfg.get("gloom", 0.0)) * gloom
	if not ll.is_empty():
		var lc := Color(str(cfg.get("lit_ambient", ll.get("lit_ambient", "#a89880"))))
		amb_c = amb_c.lerp(amb_c.lerp(lc, 0.85), lit_frac)
		amb_e = lerpf(amb_e * float(ll.get("dark_ambient_mult", 1.0)) * (1.0 - dim), float(cfg.get("lit_ambient_energy", ll.get("lit_ambient_energy", 2.0))), lit_frac)
		fm = lerpf(float(ll.get("dark_fog_mult", 1.0)) * (1.0 + dim), float(ll.get("lit_fog_mult", 0.5)), lit_frac)
	# In a safe camp the dark is a warm one (lighting.json is the crypt's; these are the camp's own).
	var home: float = wd.camp_deep(main.P.x, main.P.z)
	amb_c = amb_c.lerp(CAMP_AMBIENT, home)
	amb_e = lerpf(amb_e, CAMP_AMBIENT_ENERGY, home)
	env.fog_density = lerpf(base_fog, float(cfg.get("fog_density", 0.05)) * fm * (1.0 - 0.6 * home), u)
	# No sky down here for wet stone and iron to mirror.
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if u > 0.5 else Environment.REFLECTION_SOURCE_BG
	# And where a floor's far walls are left out (crypt_builder.gd), the dark shows, not the sky.
	env.background_mode = Environment.BG_COLOR if u > 0.5 else Environment.BG_SKY
	env.background_color = Color(str(cfg.get("fog_color", "#000000")))
	env.fog_light_color = env.fog_light_color.lerp(Color(str(cfg.get("fog_color", "#000000"))), u)
	env.ambient_light_color = env.ambient_light_color.lerp(amb_c, u)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, amb_e, u)
	env.tonemap_exposure = lerpf(env.tonemap_exposure, 1.15, u)
	_half_light(Color(str(cfg.get("fill", "#6a5cb0"))).lerp(CAMP_FILL, home), lerpf(float(cfg.get("fill_energy", 0.5)) * lerpf(0.75 * (1.0 - dim), 1.15, lit_frac), CAMP_FILL_ENERGY, home), u)


## True where the unlit gloom doesn't reach: a boss's room and a safe camp are lit by their own fires.
func _keeps_light() -> bool:
	if in_camp != "":
		return true
	var x: float = main.P.x / wd.C - wd.CT0
	var y: float = main.P.z / wd.C - wd.CZ0
	for a in wd.cr.get("arenas", []):
		if int(a["level"]) == level and Rect2(a["x"], a["y"], a["w"], a["h"]).has_point(Vector2(x, y)):
			return true
	return false


const CAMP_AMBIENT := Color("#bd9a7a")
const CAMP_AMBIENT_ENERGY := 0.95
const CAMP_FILL := Color("#b48a68")
const CAMP_FILL_ENERGY := 0.55

var _half := Vector4(-1, 0, 0, 0)


## The painted half-light between the fires (assets/shaders/crypt_light.gdshaderinc).
func _half_light(c: Color, energy: float, u: float) -> void:
	var l := c.srgb_to_linear() * energy * u
	var v := Vector4(l.r, l.g, l.b, u)
	if v.is_equal_approx(_half):
		return
	_half = v
	RenderingServer.global_shader_parameter_set("crypt_fill", Vector3(v.x, v.y, v.z))
	RenderingServer.global_shader_parameter_set("crypt_in", u)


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
			if s["open"] != null:
				(s["open"] as Node3D).visible = not sealed
		if not sealed and main.fights != null and main.fights.busy():
			continue   # no slipping out of a boss fight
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
	var shut: Array = cb.stairs.filter(func(s): return str(s.get("sealed_by", "")) != "" and not deep["seals"].has(str(s["sealed_by"])))
	if shut.is_empty():
		return
	# Everyone in the world is gone through once, not once for each stair: that was a stutter twice a second.
	var fallen_types := {}
	for m in all_mobs():
		if m.dead:
			fallen_types[str(m.mob_type)] = true
	for s in shut:
		var by := str(s["sealed_by"])
		if not fallen_types.has(by) or deep["seals"].has(by):
			continue
		deep["seals"].append(by)
		_save_deep()
		var txt := str(main.fights.data.get(by, {}).get("opens", "A seal breaks somewhere in the dark."))
		main.hud.banner("A way opens below", "")
		main.hud.event(txt)


# ---------------- ambushes ----------------
func _events(dt: float) -> void:
	var P = main.P
	for ev in wd.cr.get("events", []):
		if fallen.is_sprung(str(ev["id"])):
			continue
		var st: Dictionary = events[str(ev["id"])]
		if not st["armed"]:
			# Killed to the last, they are done for this trip. If they only crumbled because the player
			# fell, it arms itself again once the time has passed.
			st["t"] -= dt
			var alive := 0
			for m in st["mobs"]:
				if main.combat.mobs.has(m) and not m.dead:
					alive += 1
			if alive == 0:
				fallen.ambush_over(str(ev["id"]), st["mobs"])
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
				main.sfx("spikes" if not fire else "fire_burst", clampf(1.2 - near / 8.0, 0.2, 1.0))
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
		if rise > 0.7 and near < 40.0:
			surprises.trap_bites(t)
		if rise > 0.7 and trap_cd <= 0.0 and not main.god_mode and Vector2(p.x - P.x, p.z - P.z).length() < 0.95:
			trap_cd = 1.0
			var a := roundi(P.max_hp * float(t["damage"]))
			P.hp -= a
			var hot: bool = str(t.get("kind", "spikes")) == "fire"
			main.combat.hurt_log.note(null, a, {"move": "Fire Vent" if hot else "Floor Spikes", "tip": "It rises and falls in a steady beat. Cross while it is down."})
			main.combat.took(a)
			main.sfx_own("hurt")
			main.hud.chat("sys", ("Spikes tear at you for " if str(t.get("kind", "spikes")) != "fire" else "Fire from the vent burns you for ") + str(a) + ".")
			if P.hp <= 0.0:
				main.talents.casters.rescue(P)
			if P.hp <= 0.0:
				main.combat.kill(P)


# ---------------- chests and urns ----------------
## Each chest is a lootable container in items.gd, filled from its loot table in items.json the
## first time it is needed. A looted chest stays empty until the game is restarted.
func _chests() -> void:
	var it = main.items
	for i in cb.chests.size():
		var s: Dictionary = chest_state[i]
		if cb.chests[i]["node"] == null:
			continue
		if s["looted"]:
			_open_lid(cb.chests[i], true)
			continue
		var sid := str(cb.chests[i]["secret"])
		if sid != "" and not secrets.chest_ready(sid):
			if deep["looted"].has(sid):
				s["looted"] = true
				_open_lid(cb.chests[i], true)
			continue
		var c = s["c"]
		if c != null and it.corpses.has(c):
			if it.open_corpse == c and not s.get("heard", false):
				s["heard"] = true
				_open_lid(cb.chests[i])
				main.sfx("chest_open")
			if sid != "" and [int(c["money"]), c["items"].size()] != s["full"]:
				secrets.looted(sid)
			continue
		if c != null and int(c["money"]) <= 0 and c["items"].is_empty():
			s["looted"] = true
			_open_lid(cb.chests[i], true)
			if not s.get("heard", false):     # emptied at one go, without its window
				main.sfx("chest_open")
			if sid != "":
				secrets.looted(sid)
			continue
		s["c"] = _fill(cb.chests[i]["table"], cb.chests[i]["pos"], float(cb.chests[i]["rot"]), "Chest")
		if s["c"] == null:
			s["looted"] = true
		else:
			s["full"] = [int(s["c"]["money"]), s["c"]["items"].size()]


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


## Swings a chest's lid up, once. empty: nothing is left in it.
func _open_lid(ch: Dictionary, empty := false) -> void:
	var n: Node3D = ch["node"]
	if not is_instance_valid(n):
		return
	if n.has_meta("coins"):
		n.get_meta("coins").visible = not empty
	if n.get_meta("open", false):
		return
	n.set_meta("open", true)
	create_tween().tween_property(n.get_meta("lid"), "rotation:x", cb.LID_OPEN, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Shuts a chest that has been filled again.
func _shut_lid(ch: Dictionary) -> void:
	var n = ch["node"]
	if is_instance_valid(n) and n.get_meta("open", false):
		n.set_meta("open", false)
		n.get_meta("lid").rotation.x = 0.0
		if n.has_meta("coins"):
			n.get_meta("coins").visible = false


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
	var cam: Camera3D = main.cam
	var mp: Vector2 = event.position
	if P.dead or panel != null and panel.visible:
		return
	if main.portal.click(mp, cam):
		get_viewport().set_input_as_handled()
		return
	if not wd.in_crypt(P.x, P.z):
		if main.shrine.click(mp, cam):
			get_viewport().set_input_as_handled()
		return
	if secrets.click(mp, cam) or surprises.click(mp, cam):
		get_viewport().set_input_as_handled()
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
	# a cold brazier under the cursor: light it (walk over first if it's far)
	for b in cb.beacons:
		if int(b["level"]) != level or b["lit"]:
			continue
		var bp: Vector3 = b["pos"] + Vector3(0, 1.2, 0)
		if cam.is_position_behind(bp) or bp.distance_to(cam.position) > 45.0:
			continue
		if cam.unproject_position(bp).distance_to(mp) < 60.0:
			get_viewport().set_input_as_handled()
			if Vector2(bp.x - P.x, bp.z - P.z).length() < 2.8:
				_light_beacon(b)
			else:
				pending_beacon = b
				main.approach = null
				main.ctx = bp.x
				main.ctz = bp.z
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
## With most, it stops after that many and returns false if others still wait.
func _dress_undead(most := 0) -> bool:
	var n := 0
	for m in main.combat.mobs:
		_floor_toughness(m)
		if _dressed(m):
			continue
		if most > 0 and n >= most:
			return false
		n += 1
		_dress(m)
	return true


## One of the undead on the floors the player can walk to from here gets its looks while it is still out of
## sight, so that a floor doesn't stall the game in the moment the player sets foot on it.
func _dress_ahead() -> void:
	for n in [level + 1, level - 1]:
		for m in parked.get(n, []):
			if not _dressed(m):
				_dress(m)
				return


## Whether a creature has the looks it should have here, or can't be given any.
func _dressed(m) -> bool:
	if m.m == null or not is_instance_valid(m.m["root"]):
		return true
	var root: Node3D = m.m["root"]
	if DEEP_LOOK.has(str(m.mob_type)) and not root.has_meta("deep_dressed"):
		return false
	return not BONY.has(str(m.mob_type)) or root.has_meta("bones_dressed") or root.has_meta("bones_failed")


func _dress(m) -> void:
	if DEEP_LOOK.has(str(m.mob_type)):
		_dress_deep(m)
	var root: Node3D = m.m["root"]
	if not BONY.has(str(m.mob_type)) or root.has_meta("bones_dressed") or root.has_meta("bones_failed"):
		return
	var tint: Color = BONE_TINT.get(str(m.mob_type), Color(1, 1, 1))
	# Later undead wear an iron helm and breastplate (enemies.json "bone_armor").
	var armor := bool(main.combat.ed.get("types", {}).get(str(m.mob_type), {}).get("bone_armor", false))
	# What a plain skeleton still wears goes by where it stands, so it is the same on every visit.
	var kit := int(absf(m.x) * 7.0) + int(absf(m.z) * 13.0)
	if not SkeletonModel.dress(root, BONY[str(m.mob_type)], tint, armor, kit):
		root.set_meta("bones_failed", true)
	LazySkin.watch(root)


const SEE_MOBS := 80.0   # metres; the crypt's dark has swallowed a creature well before that

## Mobs on other crypt levels, or in the crypt while the player is outside, are hidden so the
## renderer skips them. Their AI still runs; nothing out there can reach the player anyway.
func _cull() -> void:
	if main.speed_test != null and main.speed_test.running:
		return   # it hides and stops creatures itself
	var P = main.P
	for h: Node3D in main.wb.stalled:   # the stable's horses only move while someone is near
		var close := Vector2(h.global_position.x - P.x, h.global_position.z - P.z).length() < 110.0
		h.process_mode = Node.PROCESS_MODE_INHERIT if close else Node.PROCESS_MODE_DISABLED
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
		root.visible = on and Vector2(m.x - P.x, m.z - P.z).length() < SEE_MOBS
		main._set_running(m)   # and whoever is hidden stops animating too


# ---------------- deep-crypt save ----------------
## Opens the hidden rooms a saved character has found, before the player is placed. The deep save is
## read in full once they stand where they were (_process), because it looks at which floor that is.
func open_found() -> void:
	_load_deep()
	deep_loaded = false


## Marks the player has earned in the crypt and around it, kept in deep["blessed"] and saved with the
## character: "shrine" once blessed at the Forgotten Shrine, "door_seen" and "door_open" for the last door.
## Anything else that has to stay shut until the player has done something (a boss's door, a sealed
## room) can keep its own mark here; a quest objective {"kind": "bless", "target": <mark>} counts it.
func has_mark(id: String) -> bool:
	return deep["blessed"].has(id)


## Gives a mark once. Saves the crypt unless save is false (while the save itself is being read).
func mark(id: String, save := true) -> void:
	if deep["blessed"].has(id):
		return
	deep["blessed"].append(id)
	if save:
		_save_deep()


func _load_deep() -> void:
	going = ""
	if main.P == null:
		return
	deep_loaded = true
	var trip = {}
	if FileAccess.file_exists(DEEP_SAVE):
		var f := FileAccess.open(DEEP_SAVE, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary and str(d.get("name", "")) == str(main.P.name):
				for k in ["seals", "attuned", "read", "parts", "lit", "lifted", "found", "uncursed", "looted", "walked", "rescued", "blessed", "spotted"]:
					deep[k] = d.get(k, [])
				trip = d.get("trip", {})
				# read back from the file as floats
				deep["lifted"] = deep["lifted"].map(func(n): return int(n))
				deep["walked"] = deep["walked"].map(func(n): return int(n))
				if int(d.get("map", 1)) < 3:
					# The floors were enlarged and their braziers moved: a floor lit all through stays
					# lit (see _beacons), the rest start cold again.
					deep["lit"] = []
				if int(d.get("map", 1)) < 5:
					_vault_moved()
					_open_passed(_deepest_known())
				_fewer_braziers(int(d.get("fires", 10)))
				_moved_braziers()
	# whoever wakes on a floor has been let down to it
	_open_passed(wd.crypt_level(main.P.x / wd.C - wd.CT0) if wd.in_crypt(main.P.x, main.P.z) else 0)
	if _beat_the_last():
		for k in ["shrine", "door_open"]:
			mark(k, false)
	deep["name"] = str(main.P.name)
	deep["map"] = main.MAP_VERSION
	deep["fires"] = PER_FLOOR
	surprises.settle()
	if not deep["attuned"].has("barrow"):
		deep["attuned"].append("barrow")
	secrets.restore()
	main.omens.from_save(trip)
	fallen.from_save()


## Since map 5 the Buried Court lies on floors 10 to 12 and the Ember Vault, which used to, on 13 to 15.
static func floor_since_5(n: int) -> int:
	return n + 3 if n >= 10 else n


## A deep save from before map 5: what it says of floors 10 to 12 is about the vault's floors. Seals,
## stones, tablets and braziers go by names and places that have not changed.
func _vault_moved() -> void:
	deep["lifted"] = deep["lifted"].map(func(n): return floor_since_5(n))
	for k in ["found", "uncursed", "looted"]:
		deep[k] = deep[k].map(func(id):
			var kind := str(id).get_slice("_", 0)
			var n := str(id).get_slice("_", 1)
			return "%s_%d" % [kind, floor_since_5(int(n))] if n.is_valid_int() else str(id))


## Since map 4 every floor's boss holds the stair down. A character from before that keeps the way
## open to every floor they had reached: the stairs above floor n lose their seals.
func _open_passed(n: int) -> void:
	for s in wd.cr.get("stairs", []):
		var by := str(s.get("sealed_by", ""))
		if by != "" and int(s["level"]) < n and not deep["seals"].has(by):
			deep["seals"].append(by)


## Whether this character has killed the last boss: the last door (last_door.gd) is newer than some of
## those who have, and stands open for them.
func _beat_the_last() -> bool:
	if main.talents.slain.has(last_door.BOSS):
		return true
	for q in main.qs.list:
		for i in q["objectives"].size():
			var o: Dictionary = q["objectives"][i]
			if str(o["kind"]) == "kill" and str(o["target"]) == last_door.BOSS and main.qs.prog_of(str(q["id"]), i) >= int(o["count"]):
				return true
	return false


## The deepest floor the deep save shows the player has been on.
func _deepest_known() -> int:
	var n := 0
	for w in wd.cr.get("waystones", []):
		if deep["attuned"].has(str(w["id"])):
			n = maxi(n, int(w["level"]))
	for l in wd.cr.get("lore", []):
		if deep["read"].has(str(l["id"])):
			n = maxi(n, int(l["level"]))
	for l in deep["lifted"]:
		n = maxi(n, int(l))
	for b in deep["lit"]:   # "b<twice the tile's x>_<y>"
		n = maxi(n, wd.crypt_level(float(str(b).trim_prefix("b").get_slice("_", 0)) / 2.0))
	for s in wd.cr.get("stairs", []):
		if deep["seals"].has(str(s.get("sealed_by", ""))):
			n = maxi(n, int(s["level"]) + 1)
	return n


## How deep the player has been, for people who talk about it: 0 before the first visit, then the deepest
## floor, and one past the last floor once its boss has died.
func deepest_reached() -> int:
	if not deep_loaded:
		return 0
	var last: int = wd.cr.get("level_info", []).size()
	if main.items.odds.beaten.has(int(wd.cr["level_info"][last - 1]["section"])) or str(main.qs.st("vault_emberfall").get("s", "")) == "d":
		return last + 1
	var n := 0
	for w in deep["walked"]:
		n = maxi(n, int(w))
	# Characters from before "walked" was kept. The first waystone is everyone's, so knowing only of
	# floor 1 counts once something there has been read or lit.
	var known := _deepest_known()
	if known > 1 or not deep["read"].is_empty() or not deep["lit"].is_empty():
		n = maxi(n, known)
	return n


## A new character starts with nothing read, lit or opened, even one named like the last.
func forget_deep() -> void:
	if FileAccess.file_exists(DEEP_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DEEP_SAVE))
	for k in deep:
		if deep[k] is Array:
			deep[k] = []
	deep.erase("trip")
	main.omens.from_save({})
	fallen.from_save()
	deep_loaded = false
	for i in chest_state.size():
		if str(cb.chests[i]["secret"]) != "":
			chest_state[i] = {"c": null, "looted": false}
			_shut_lid(cb.chests[i])


func _save_deep() -> void:
	deep["trip"] = main.omens.trip   # read from the file into omens.gd, which didn't always put it back here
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
		for k in ["ambient", "ambient_energy", "fog_density", "fog_color", "lit_ambient", "lit_ambient_energy", "fill", "fill_energy", "light_energy", "gloom"]:
			if mood.has(k):
				cfg[k] = mood[k]
		if mood.has("lamp_color"):
			cfg["light_color"] = mood["lamp_color"]
	light.light_color = Color(str(cfg.get("light_color", "#ffd2a0")))
	light.omni_range = float(cfg.get("light_range", 11.0))
	sparks.amount(cb.sparks(lv))


# ---------------- waystones ----------------
## Standing at a waystone attunes it; the window then lists every attuned stone to travel to.
func ways() -> Array:
	return outdoor + cb.waystones


func is_attuned(id: String) -> bool:
	return id == str(fort_way.get("id", "")) or deep["attuned"].has(id)


func _waystones() -> void:
	var P = main.P
	var at := ""
	for w in ways():
		if int(w["level"]) != level or w["node"] == null:
			continue
		var p: Vector3 = w["pos"]
		var d := Vector2(p.x - P.x, p.z - P.z).length()
		var n: Node3D = w["node"]
		if level == 0:
			n.visible = d < 60.0
		var tag: Label3D = n.get_node_or_null("tag")
		if tag != null:
			tag.visible = d < 9.0
			tag.text = "Waystone: " + str(w["name"])
			main.NameTags.steady(tag)
		if d < 1.9:
			at = str(w["id"])
			if not is_attuned(at):
				deep["attuned"].append(at)
				_save_deep()
				main.hud.banner("Waystone attuned", str(w["name"]))
				main.hud.chat("sys", "The waystone hums as you touch it. You can travel here from any waystone you have touched.")
				main.sfx("wonder")
	if at != near_way:
		near_way = at
		if at != "" and level > 0 and not P.dead and not main.combat.in_fight() and not main.omens.trip["warmed"].has("way " + at) \
				and (P.hp < P.max_hp * 0.9 or main.combat.res_kind() == "mana" and P.rage < main.combat.rage_max() * 0.9):
			main.omens.trip["warmed"].append("way " + at)   # once a trip, like a brazier's warmth
			main.omens._save()
			main.combat.refresh(1.0, 1.0)
			main.hud.event("The waystone makes you whole. It will not do so again on this trip.")
		if at != "":
			_open_waystone(at)
		elif panel != null and panel.visible and panel.get_meta("kind", "") == "way":
			panel.visible = false


## Walking into a safe camp says that it is safe, the first time this game (the zone name shows it always).
func _camp() -> void:
	var c: Dictionary = wd.camp_at(main.P.x, main.P.z)
	var id := str(c.get("id", ""))
	if id == in_camp:
		return
	in_camp = id
	if id != "" and not camps_seen.has(id):
		camps_seen[id] = true
		main.hud.event("You are in %s. %s" % [str(c["name"]), str(c.get("text", ""))])


## Working out a floor's walls takes seconds. It is done on a worker thread while the light gathers,
## and the player goes when it is ready; a floor that is ready already takes no time at all.
var going := ""   # the waystone the player is on the way to
var going_k := 0.0   # how full the bar is

## Where a waystone, the shrine's flame or a candle's door can set the player down.
func _place(id: String) -> Dictionary:
	if id == LAST_DOOR:
		return {"level": int(last_door.arena["level"]), "to": last_door.front(), "text": "The flame folds round you, and you stand before the last door."}
	if id == CANDLE:
		return main.portal.place()
	for w in ways():
		if str(w["id"]) == id:
			return {"level": int(w["level"]), "to": w["to"], "text": "The waystone's light folds round you, and you stand at " + str(w["name"]) + "."}
	return {}


func set_out(id: String) -> void:
	var w := _place(id)
	if w.is_empty():
		return
	if int(w["level"]) == 0 or cb.ready(int(w["level"])):
		travel(id)
		return
	going = id
	going_k = 0.0
	cb.prebuild(int(w["level"]), true)
	if panel != null:
		panel.visible = false


func _set_out_tick(dt: float) -> void:
	var P = main.P
	if P.moving or P.dead:
		going = ""
		main.hud.set_cast(-1.0, "")
		main.hud.error("Interrupted")
		return
	var n: int = _place(going)["level"]
	if cb.ready(n) and going_k < 1.0:
		going_k = 1.0   # one frame with the bar full: setting the floor up takes a moment too
	elif cb.ready(n):
		var id := going
		going = ""
		main.hud.set_cast(-1.0, "")
		travel(id)
		return
	else:
		cb.prebuild(n, true)
		going_k = lerpf(going_k, maxf(going_k, cb.prebuild_progress(n) * 0.95), minf(dt * 8.0, 1.0))
	main.hud.set_cast(going_k, "The light gathers")


func travel(id: String) -> void:
	var w := _place(id)
	if w.is_empty():
		return
	if int(w["level"]) > 0:
		cb.build_level(int(w["level"]))
	if panel != null:
		panel.visible = false
	main.teleport(w["to"], PI)
	main.hud.event(str(w["text"]))
	if id == CANDLE:
		main.portal.came_back()
		return
	near_way = id


## A test character's F3: every waystone attuned, and a window to go to any of them or the fort.
func test_travel() -> void:
	for w in cb.waystones:
		if not deep["attuned"].has(str(w["id"])):
			deep["attuned"].append(str(w["id"]))
	_save_deep()
	near_way = ""
	_open_waystone("")
	panel.set_meta("kind", "test")
	var vb: VBoxContainer = panel.get_child(0).get_child(0)
	(vb.get_child(0).get_child(1) as Label).text = "Test Travel"
	(vb.get_child(1) as Label).text = "Test travel: go to any waystone, or back to the fort."
	var fort := Button.new()
	fort.text = "Fort Aldmere (the start)"
	fort.pressed.connect(func():
		panel.visible = false
		var sp: Array = wd.d["spawn"]
		main.teleport(wd.tw(float(sp[0]), float(sp[1])), PI)
		main.hud.chat("sys", "Test: back at Fort Aldmere."))
	vb.add_child(fort)
	vb.move_child(fort, 2)


func _panel() -> PanelContainer:
	if panel != null:
		return panel
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", main.hud.UiSkin.new("window"))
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
		mg.add_theme_constant_override("margin_" + side, 4)
	p.add_child(mg)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	mg.add_child(vb)
	return vb


func _open_waystone(here: String) -> void:
	var vb := _clear_panel()
	panel.set_meta("kind", "way")
	main.hud.window_head(vb, "Waystone", func(): panel.visible = false)
	var sub := Label.new()
	sub.text = "Travel to a waystone you have touched:"
	vb.add_child(sub)
	for w in ways():
		var id := str(w["id"])
		var lv := int(w["level"])
		if id == here or not is_attuned(id) or (here == "" and id == str(fort_way.get("id", ""))):   # the test window has its own way to the fort
			continue
		var b := Button.new()
		b.text = str(w["name"]) + ("  (level %d)" % lv if lv > 0 else "")
		b.pressed.connect(set_out.bind(id))
		vb.add_child(b)
	if vb.get_child_count() == 2:
		sub.text = "No other waystone is attuned yet. Touch others, in the woods and down in the crypt, to travel between them."
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if here != "":
		_reset_button(vb)
	panel.visible = true


## "Reset the dungeon" under the list of waystones. It asks for a second click, as it can't be undone.
func _reset_button(vb: VBoxContainer) -> void:
	vb.add_child(HSeparator.new())
	var b := Button.new()
	b.text = "Reset the dungeon"
	var note := Label.new()
	note.text = "Every crypt monster and boss comes back. Your crypt trip ends: loot luck is lost, and so is anything left on the dead."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(390, 0)
	note.visible = false
	b.pressed.connect(func():
		if not note.visible:
			note.visible = true
			b.text = "Click again to reset"
		else:
			reset_dungeon())
	vb.add_child(b)
	vb.add_child(note)


## The crypt trip is over at once and everyone is back, bosses included. Lit braziers, opened chests,
## broken seals and waystones stay as they are. Used inside the crypt, a new trip starts on the spot.
func reset_dungeon() -> void:
	if main.P.dead or main.combat.in_fight() or (main.fights != null and main.fights.busy()):
		main.hud.error("Not while you are fighting")
		return
	going = ""
	if panel != null:
		panel.visible = false
	if main.omens.trip["on"]:
		main.omens._end()
	fallen.refill(true)
	if level > 0:
		surprises.floor_n = 0
		main.omens.enter(level)   # a new trip: it lets everyone in at once
		surprises.enter(level)    # after the omen, which has a say in what there is, as when walking in
		_park(level)
		main.omens.settle()
	main.hud.event("The dungeon is reset. Its dead walk again.")
	main.sfx("wonder")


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
	main.hud.window_head(vb, str(l["title"]), func(): panel.visible = false)
	var body := Label.new()
	body.text = str(l["text"])
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(390, 0)
	vb.add_child(body)
	panel.visible = true
	if not deep["read"].has(l["id"]):
		deep["read"].append(l["id"])
		_save_deep()
		main.hud.event("You read: " + str(l["title"]) + ". It is in your journal (%s)." % main.keys.name_of("journal"))
		main.hud.journal.refresh()


func _dress_deep(m) -> void:
	var root: Node3D = m.m["root"]
	if root.has_meta("deep_dressed"):
		return
	root.set_meta("deep_dressed", true)
	match DEEP_LOOK[str(m.mob_type)]:
		"chitin":
			if _chitin == null:
				# matte, mottled shell with pale edges, lit like the other painted creatures
				_chitin = StandardMaterial3D.new()
				_chitin.albedo_color = Color("#8c8078")
				var nt := NoiseTexture2D.new()
				nt.width = 256
				nt.height = 256
				nt.seamless = true
				nt.noise = FastNoiseLite.new()
				nt.noise.frequency = 0.02
				var gr := Gradient.new()
				gr.set_color(0, Color("#2c2624"))
				gr.set_color(1, Color("#8f8272"))
				nt.color_ramp = gr
				_chitin.albedo_texture = nt
				_chitin.uv1_triplanar = true
				_chitin.uv1_scale = Vector3(1.6, 1.6, 1.6)
				_chitin.roughness = 0.85
				_chitin.metallic_specular = 0.2
				_chitin.rim_enabled = true
				_chitin.rim = 0.35
				_chitin.rim_tint = 0.6
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = _chitin
		"bone":
			# the usual painted hide, whitened by a coat of old wax and bone dust: thick on its back, thin below
			if _pale == null:
				_pale = ShaderMaterial.new()
				_pale.shader = load("res://assets/shaders/pale_coat.gdshader")
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_overlay = _pale
		"demon":
			# a big body with wings: melee reaches it from further out, and nothing walks inside it
			m.r = 1.6
		"dragon":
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


## Every floor's creatures are tougher than their level says (barrow.json level_info mob_hp and
## mob_dmg). The numbers are tuned for someone wearing the last section's armour set, so skipping
## the sets makes the next section very hard. Applied once to each creature.
func _floor_toughness(m) -> void:
	if m.kind != "mob" or m.ex.get("tough", false) or not wd.in_crypt(m.x, m.z):
		return
	m.ex["tough"] = true
	var ml: int = wd.crypt_level((m.x / wd.C) - wd.CT0)
	if ml < 1:
		return
	var li: Dictionary = wd.cr["level_info"][ml - 1]
	var fd := float(li.get("mob_dmg", 1.0)) * _few_dmg(m, li) * _trash_dmg(m)
	m.dmg *= fd
	m.ex["base_dmg"] = float(m.ex.get("base_dmg", m.dmg / fd)) * fd
	var part: float = m.hp / maxf(m.max_hp, 1.0)
	m.max_hp = roundf(m.max_hp * float(li.get("mob_hp", 1.0)))
	m.hp = m.max_hp * part


## Nick, Dec 24: ordinary creatures a bit harder, but still killed many at a time. So they hit harder
## (barrow.json "trash_dmg") and fall as fast as before. Not for bosses or what they call up.
func _trash_dmg(m) -> float:
	if m.ex.get("add", false) or bool(main.combat.ed["types"][m.mob_type].get("boss", false)):
		return 1.0
	return float(wd.cr.get("trash_dmg", 1.0))


## In the deep floors a creature that stands alone or with one or two others hits harder (barrow.json
## level_info few_dmg: alone, in a pair, in a three), so that every fight there costs something while
## the big groups stay as they are. Elites, bosses, called creatures and a cursed chest's guards
## have numbers of their own.
func _few_dmg(m, li: Dictionary) -> float:
	var few: Array = li.get("few_dmg", [])
	if few.is_empty() or m.rare or not m.elite.is_empty() or m.ex.get("add", false) or bool(main.combat.ed["types"][m.mob_type].get("boss", false)):
		return 1.0
	var n := 0
	for p in _homes(int(li["n"])):
		if (p as Vector2).distance_to(Vector2(m.hx, m.hz)) < main.combat.rf("link_range", 6):
			n += 1
	return float(few[maxi(n, 1) - 1]) if n <= few.size() else 1.0


var _home_spots := {}   # floor -> where its ordinary creatures stand


func _homes(fl: int) -> Array:
	if not _home_spots.has(fl):
		var out := []
		for t in wd.cr["spawns"]:
			var d: Dictionary = main.combat.ed["types"][t]
			if bool(d.get("boss", false)) or bool(d.get("rare", false)):
				continue
			for p in wd.cr["spawns"][t]:
				if wd.crypt_level(float(p[0])) == fl:
					var v: Vector3 = wd.tw(float(wd.CT0) + float(p[0]), float(wd.CZ0) + float(p[1]))
					out.append(Vector2(v.x, v.z))
		_home_spots[fl] = out
	return _home_spots[fl]


# ---------------- the light loop ----------------
## Deep-crypt thread, Dec 20 (Nick: "bringing light to the darkness"). Braziers start cold: light
## one (click it, or press the "interact" key beside it) and it burns for good. The more of a floor's braziers burn, the further its dark draws back;
## lighting them all lifts it for good and is worth some experience. Kept in the deep save.
## Nick, Dec 25: every floor has exactly five (ten before), none in its boss room (boss rooms are lit by hung fire
## bowls, crypt_builder.gd _hanging_lamp), and each one still cold when the boss is fought makes the
## boss stronger (boss_mult, used by boss_fights.gd).

## Whether a brazier has been lit. Once lit it burns for good: nothing puts it out (Nick, Dec 25).
func ever_lit(b: Dictionary) -> bool:
	return deep["lit"].has(str(b["id"])) or deep["lifted"].has(int(b["level"]))


## The ids of floor n's braziers, from barrow.json, whether or not the floor has been built yet.
func brazier_ids(n: int) -> Array:
	var out: Array = []
	for bp in wd.cr.get("braziers", []):
		if wd.crypt_level(float(bp[0])) == n:
			out.append(cb.brazier_id(float(bp[0]) + 0.5, float(bp[1]) + 0.5))
	return out


## How many of floor n's braziers have never been lit.
func cold_braziers(n: int) -> int:
	if deep["lifted"].has(n):
		return 0
	return brazier_ids(n).filter(func(id): return not deep["lit"].has(id)).size()


## How much stronger floor n's boss is in health, damage and armour for its cold braziers: 1.0 when
## all are lit, and light_loop "boss_per_cold" more for each one that isn't (30%: five cold ones weigh what ten at 15% did).
func boss_mult(n: int) -> float:
	return 1.0 + float(wd.cr.get("light_loop", {}).get("boss_per_cold", 0.0)) * cold_braziers(n)


const PER_FLOOR := 5   # braziers on every floor


## A deep save from when floors had "had" braziers: the same share of each floor stays lit, rounded up,
## and those are the braziers nearest to the ones that were lit. A floor lit all through is in "lifted".
func _fewer_braziers(had: int) -> void:
	if had <= PER_FLOOR:
		return
	var by := {}
	for id in deep["lit"]:
		var n: int = wd.crypt_level(float(str(id).trim_prefix("b").get_slice("_", 0)) * 0.5)
		if not by.has(n):
			by[n] = []
		if not by[n].has(id):
			by[n].append(id)
	var out: Array = []
	for n in by:
		deep["lit"] = by[n]
		_moved_braziers()
		out.append_array(deep["lit"].slice(0, ceili(float(by[n].size()) * PER_FLOOR / had)))
	deep["lit"] = out


## A deep save made before the braziers moved (Dec 24) lit braziers that are gone now. Each such one
## lights the nearest cold brazier on the same floor instead, so nobody loses what they lit.
func _moved_braziers() -> void:
	var known := {}
	for bp in wd.cr.get("braziers", []):
		known[cb.brazier_id(float(bp[0]) + 0.5, float(bp[1]) + 0.5)] = Vector2(float(bp[0]) + 0.5, float(bp[1]) + 0.5)
	var kept: Array = []
	var gone: Array = []
	for id0 in deep["lit"]:
		var id := str(id0)
		if known.has(id):
			if not kept.has(id):
				kept.append(id)
		else:
			gone.append(id)
	for id in gone:
		var parts: PackedStringArray = str(id).trim_prefix("b").split("_")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		var at := Vector2(float(parts[0]) * 0.5, float(parts[1]) * 0.5)
		var n: int = wd.crypt_level(at.x)
		var best := ""
		var bd := INF
		for k in known:
			if kept.has(k) or wd.crypt_level(known[k].x) != n:
				continue
			var d: float = at.distance_squared_to(known[k])
			if d < bd:
				bd = d
				best = k
		if best != "":
			kept.append(best)
	deep["lit"] = kept


const SPOT := 15.0   # metres from which a brazier is put on the maps


## Braziers the player has been near stay on the maps (hud.gd _draw_braziers), lit or cold.
func _spot_braziers() -> void:
	var new := false
	for b in cb.beacons:
		if int(b["level"]) == level and not deep["spotted"].has(str(b["id"])) and Vector2(b["pos"].x - main.P.x, b["pos"].z - main.P.z).length() < SPOT:
			deep["spotted"].append(str(b["id"]))
			new = true
	if new:
		_save_deep()


func _beacons() -> void:
	var total := 0
	var lit := 0
	for b in cb.beacons:
		var on := ever_lit(b)
		if b["lit"] != on or (b["ember"] as Node3D).visible == on:
			b["lit"] = on
			(b["flame"] as Node3D).visible = on
			(b["light"] as OmniLight3D).visible = on
			(b["ember"] as Node3D).visible = not on
		if int(b["level"]) == level:
			total += 1
			if on:
				lit += 1
	lit_frac = float(lit) / float(total) if total > 0 else 1.0
	if total > 0 and lit == total and level > 0 and not deep["lifted"].has(level):
		deep["lifted"].append(level)
		_save_deep()
		var li: Dictionary = wd.cr["level_info"][level - 1]
		main.hud.banner("The dark lifts", str(li.get("name", "")))
		main.sfx("wonder")
		var P = main.P
		var xp := roundi(float(wd.cr.get("light_loop", {}).get("floor_lit_xp", 0)) * level * main.combat.section_xp(P.x, P.z))
		if xp > 0 and P.lv < main.combat.max_level():
			P.xp += xp
			main.combat.float_text(P, "+" + str(xp) + " XP", Color("#c9a7ff"))
			main.hud.event("Every brazier on " + str(li.get("name", "this floor")) + " burns. +" + str(xp) + " experience.")
			main.combat.level_check()


func _light_beacon(b: Dictionary) -> void:
	if b["lit"]:
		return
	if not deep["lit"].has(str(b["id"])):
		deep["lit"].append(str(b["id"]))
		_save_deep()
	main.sfx("brazier")
	main.hud.chat("sys", "The brazier catches, and the dark draws back.")
	_beacons()


const LIGHT_REACH := 3.0


## Health and mana don't come back by themselves down here (classes.json "crypt_rest"), but a burning
## brazier warms whoever comes to it hurt or spent: once a trip each, outside a fight, and never
## when it would be wasted, so a fire passed in good health is still there to go back to.
func _warm() -> void:
	var cbt = main.combat
	var P = main.P
	var r: Dictionary = cbt.crypt_rest()
	if P.dead or r.is_empty() or cbt.in_fight() or not main.omens.fires_warm():
		return
	var warmth := float(r.get("brazier_health", 0.0))
	var mana := float(r.get("brazier_mana", 0.0))
	if P.hp > P.max_hp * (1.0 - warmth) and (cbt.res_kind() != "mana" or P.rage > cbt.rage_max() * (1.0 - mana)):
		return
	for b in cb.beacons:
		if int(b["level"]) != level or not b["lit"] or main.omens.trip["warmed"].has(str(b["id"])):
			continue
		if Vector2(b["pos"].x - P.x, b["pos"].z - P.z).length() < LIGHT_REACH:
			main.omens.trip["warmed"].append(str(b["id"]))
			main.omens._save()
			cbt.refresh(warmth, mana)
			cbt.fx(P, Color("#ffb060"), 1.4)
			main.sfx("brazier")
			main.hud.chat("sys", "The brazier's warmth gives you strength. It will not do so again on this trip.")
			return


## The nearest cold brazier the player could light from where they stand, or null.
func _cold_brazier():
	var P = main.P
	var nb = null
	var nd := LIGHT_REACH
	for b in cb.beacons:
		if int(b["level"]) != level or b["lit"]:
			continue
		var d := Vector2(b["pos"].x - P.x, b["pos"].z - P.z).length()
		if d < nd:
			nd = d
			nb = b
	return nb


## Opens the hidden wall, breaks the curse, uses the shrine, frees the prisoner or lights the cold
## brazier beside the player. False when there is none of them. For main.gd interact().
func use_beside() -> bool:
	if secrets.use() or surprises.use():
		return true
	var b = _cold_brazier()
	if b != null:
		_light_beacon(b)
	return b != null


## Reads the writing or breaks the urn within reach. False when there is neither.
func use_small() -> bool:
	var P = main.P
	for l in cb.lore:
		if int(l["level"]) == level and l["node"] != null and Vector2(l["pos"].x - P.x, l["pos"].z - P.z).length() < 3.0:
			read_lore(l)
			return true
	for u in cb.urns:
		if is_instance_valid(u["node"]) and u["node"].visible and Vector2(u["pos"].x - P.x, u["pos"].z - P.z).length() < 2.4:
			_break_urn(u)
			return true
	return false


## All of the crypt's own uses in one: set fire to oil a monster stands in, else what is beside the
## player, else the nearest oil. The checks in tests/ call it.
func light_key() -> void:
	if not surprises.use_oil(true) and not use_beside():
		surprises.use_oil(false)


## The line that says how much stronger floor n's boss is for its cold braziers, or "" when it isn't.
func boss_text(n: int) -> String:
	var k := boss_mult(n)
	if n < 1 or k <= 1.0001:
		return ""
	var nm := "The boss"
	for a in wd.cr.get("arenas", []):
		if int(a["level"]) == n:
			nm = str(main.combat.ed.get("types", {}).get(str(a["boss"]), {}).get("name", nm))
	return "%s: +%d%% health, damage and armour (%d%% for each brazier you haven't lit)" % [nm, roundi((k - 1.0) * 100.0),
		roundi(float(wd.cr["light_loop"]["boss_per_cold"]) * 100.0)]


## The type of floor n's boss, or "".
func boss_of(n: int) -> String:
	for a in wd.cr.get("arenas", []):
		if int(a["level"]) == n:
			return str(a["boss"])
	return ""


## Whether the boss of floor n, the one the player is on, lies dead or hasn't come back yet.
func boss_beaten(n: int) -> bool:
	var b := boss_of(n)
	return b != "" and n == level and not main.combat.any_to_come() \
		and not main.combat.mobs.any(func(m): return m.mob_type == b and not m.dead)


## What the hidden rooms and surprises have to say. A line about something a key does goes low in the
## middle of the screen, above the action bar; the standing ones stay at the top. How many braziers burn
## and the boss's strength are under the small map (floor_status.gd).
func _light_hud(show: bool) -> void:
	if wd.cr.get("light_loop", {}).is_empty():
		return
	if lit_label == null:
		if not show:
			return
		lit_label = _hud_line(22, 1.0, -228.0)
		lit_label.grow_vertical = Control.GROW_DIRECTION_BEGIN   # more lines push upward, off the bars
		status_label = _hud_line(17, 0.0, 64.0)
	lit_label.visible = show
	status_label.visible = show
	if not show:
		return
	var low: PackedStringArray = []
	var high: PackedStringArray = []
	if _cold_brazier() != null:
		low.append(main.keys.fill("[{interact}] Light the brazier"))
	for line: String in (secrets.hud_text() + surprises.hud_text() + main.bounties.hud_text()).split("\n", false):
		if line.begins_with("Hidden rooms found"):
			var i: int = line.find("    [")
			high.append(line if i < 0 else line.left(i))
			if i >= 0:
				low.append(line.substr(i).strip_edges())
		elif line.begins_with("Lead "):
			high.append(line)
		else:
			low.append(line)
	lit_label.text = "\n".join(low)
	status_label.text = "\n".join(high)


## A line of outlined text across the middle of the screen, y from the top (anchor 0) or bottom (1).
func _hud_line(size: int, anchor: float, y: float) -> Label:
	var l := Label.new()
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.anchor_top = anchor
	l.anchor_bottom = anchor
	l.offset_left = -340
	l.offset_right = 340
	l.offset_top = y
	l.offset_bottom = y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("#ffd9a0"))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parent: Node = main.hud.get("ui_root")
	if parent == null:
		parent = main.hud
	parent.add_child(l)
	return l
