extends RefCounted
## The Homeward Candle: a used-up candle that opens a door of embers, ringed with chain, beside the player.
## It leads to Fort Aldmere's square, and the door it opens there leads back to the same spot, once. Its
## numbers and the place of the door in the fort are in items.json "candle".
##
## A door is open in one of two ways: waiting where it was lit (through is false), or behind a player who
## has gone home by it (through is true) and then only the fort's end can be used. While someone who came
## from the crypt is home, their crypt trip goes on (omens.gd tick), so the floor stays as they left it, and
## the crypt's rules on healing go with them (combat.gd crypt_rest), so the way home is no free heal.
## A trip that ends, or going into the crypt by another way, closes the door.

const REACH := 2.8
const SEEN := 60.0
const EMBER := Color("#ff8a35")
const KIND := "candle"        # crypt.gd's panel, while it shows this door's choices
const LINKS := 26             # chain links round the door
const DOOR := Vector2(0.78, 1.25)   # half its width and height, in metres
const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec4 col : source_color = vec4(1.0, 0.54, 0.2, 1.0);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = 0.5 + 0.5 * sin(a * 3.0 + r * 9.0 - TIME * 2.2);
	float fine = 0.5 + 0.5 * sin(a * 7.0 - r * 15.0 + TIME * 3.1 + 2.0 * sin(r * 6.0 - TIME));
	float inside = 1.0 - smoothstep(0.9, 1.0, r);
	float rim = smoothstep(0.55, 0.97, r);
	float glow = clamp(0.15 + 0.45 * swirl * fine + 0.6 * rim + 0.45 * (1.0 - smoothstep(0.0, 0.4, r)), 0.0, 1.0);
	// dark coals where it is dim, so that it shows in daylight too
	ALBEDO = mix(vec3(0.16, 0.02, 0.01), col.rgb * 1.3, glow) + vec3(0.5, 0.4, 0.2) * rim * fine;
	ALPHA = inside * 0.92;
}"

var main
var cfg := {}
var way := {}            # the open door, or {}: x, z, face (where the player stood), dx, dz (the door), lv (0 outdoors)
var through := false     # the player has gone home by it
var lighting := -1.0     # seconds the candle has been held to, or -1
var node: Node3D         # the end that can be used now
var tag: Label3D
var pending := false     # walking over to use it after a click
static var _mesh := {}   # kept, so that their shaders are made ready only once


func setup(main_ref) -> void:
	main = main_ref
	cfg = main.items.data["candle"]


func item_id() -> String:
	return str(cfg["item"])


# ---------------- saving ----------------
func reset() -> void:
	way = {}
	through = false
	lighting = -1.0
	_clear()


func to_save() -> Dictionary:
	return {} if way.is_empty() else {"way": way, "through": through}


func from_save(sv) -> void:
	reset()
	if sv is Dictionary and sv.get("way") is Dictionary and ["x", "z", "face", "dx", "dz", "lv"].all(func(k): return sv["way"].has(k)):
		way = sv["way"]
		way["lv"] = int(way["lv"])
		through = bool(sv.get("through", false))


# ---------------- what others ask ----------------
## Whether the player is home from the crypt with the way back still open.
func holds() -> bool:
	return through and int(way.get("lv", 0)) > 0


## Where the end that can be used now stands, or null.
func door():
	if way.is_empty():
		return null
	var at: Vector3 = _fort("at") if through else Vector3(float(way["dx"]), 0, float(way["dz"]))
	at.y = main.wd.floor_y(at.x, at.z)
	return at


## crypt.gd _place(): where going back sets the player down.
func place() -> Dictionary:
	if way.is_empty():
		return {}
	return {"level": int(way["lv"]), "to": Vector3(float(way["x"]), 0, float(way["z"])), "text": "You step back to where you lit the candle, and the door burns out behind you."}


## Whether this creature, just killed, leaves a candle. Its own chance, so other loot is as it was.
func dropped_by(t) -> bool:
	if not main.wd.in_crypt(t.x, t.z) or t.ex.get("add", false):
		return false
	return randf() < float(cfg["elite_drop" if not t.elite.is_empty() else "drop"])


func _fort(k: String) -> Vector3:
	return main.wd.tw(float(cfg[k][0]), float(cfg[k][1]))


# ---------------- lighting it ----------------
## Why a candle can't be lit here and now, or "".
func refusal() -> String:
	var P = main.P
	var su = main.crypt.surprises
	if through:
		return "The door in the fort is still open for you"
	if main.combat.in_fight() or main.fights.busy():
		return "Not while you are fighting"
	if main._music_place() == "fort":
		return "You are already at the fort"
	if P.up or P.air:
		return "Not up here"
	if main.crypt.going != "" or P.cast != null:
		return "You are busy"
	if main.crypt.level > 0:
		if _boss_near():
			return "The candle won't light in this room while its master lives"
		if su.escort.get("state", "") == "led":
			return "%s can't come through. Lead them out first" % su.escort["e"].name
	return ""


func _boss_near() -> bool:
	var P = main.P
	var fl: int = main.combat._boss_room(P.x, P.z)
	return fl > 0 and main.combat.mobs.any(func(m):
		var a: Dictionary = main.fights.arenas.get(m.mob_type, {})
		return not m.dead and not a.is_empty() and int(a["level"]) == fl)


## A click on the candle in the bags.
func light() -> void:
	if main.P.dead or lighting >= 0.0:
		return
	if main.items.count(item_id()) <= 0:
		main.hud.error("You have no Homeward Candles. Marta and Rikket sell them.")
		return
	var why := refusal()
	if why == "" and _spot() == null:
		why = "There is no room for a door here"
	if why != "":
		main.hud.error(why)
		return
	lighting = 0.0
	main.sfx("brazier")


## Open floor beside the player for the door, ahead of them if there is any.
func _spot():
	var P = main.P
	for r in [2.0, 1.5]:
		for k in [0, 1, -1, 2, -2, 3, -3, 4]:
			var a: float = P.face + k * PI / 4.0
			var d := Vector3(sin(a), 0, cos(a))
			if [0.5, 1.0].all(func(s): return main.wd.walkable(P.x + d.x * r * s, P.z + d.z * r * s, 0.5)):
				return Vector3(P.x, 0, P.z) + d * r
	return null


func _open() -> void:
	var P = main.P
	var at = _spot()
	if at == null or main.items.count(item_id()) <= 0:
		return
	main.items.remove(item_id(), 1)
	main.items._changed()
	_clear()
	way = {"x": P.x, "z": P.z, "face": P.face, "dx": at.x, "dz": at.z, "lv": main.crypt.level}
	main.sfx("holy_strike")
	main.hud.chat("sys", main.keys.fill("The candle burns down at once, and a door of embers opens. Press {interact} beside it to go to Fort Aldmere."))
	main._save()


## Closes the door for good, with a word about it if there is one to say.
func close(txt := "") -> void:
	if way.is_empty():
		return
	reset()
	if txt != "":
		main.hud.chat("sys", txt)
	main._save()


## omens.gd: the crypt trip is over.
func trip_over() -> void:
	if int(way.get("lv", 0)) > 0:
		close("The door your candle opened in the crypt has burned out.")


# ---------------- going through ----------------
## The use key beside the door. True if the player is there.
func use() -> bool:
	var at = door()
	if at == null or main.P.dead or _flat(at) > REACH:
		return false
	if main.combat.in_fight():
		main.hud.error("Not while you are fighting")
	elif through:
		_ask()
	elif main.crypt.surprises.escort.get("state", "") == "led":
		main.hud.error("%s can't come through. Lead them out first" % main.crypt.surprises.escort["e"].name)
	else:
		_go_home()
	return true


func _go_home() -> void:
	through = true
	_clear()
	var to := _fort("to")
	var at := _fort("at")
	main.teleport(to, atan2(to.x - at.x, to.z - at.z))
	main.hud.chat("sys", "You step out into Fort Aldmere. The door stays open behind you, and takes you back once.")
	if holds():
		main.hud.chat("sys", "The crypt waits as you left it, and its chill comes with you: nothing heals by itself until you go back or let the door burn out.")
	main._save()


func _where() -> String:
	return "floor %d of the crypt" % int(way["lv"]) if int(way["lv"]) > 0 else "the woods"


func _ask() -> void:
	var cr = main.crypt
	var vb: VBoxContainer = cr._clear_panel()
	cr.panel.set_meta("kind", KIND)
	main.hud.window_head(vb, "Ember Door", func(): cr.panel.visible = false)
	var back := Button.new()
	back.text = "Go back to " + _where()
	back.pressed.connect(go_back)
	vb.add_child(back)
	var out := Button.new()
	out.text = "Let it burn out" + (" (ends your crypt trip)" if holds() else "")
	out.pressed.connect(func():
		cr.panel.visible = false
		close("The door burns out."))
	vb.add_child(out)
	cr.panel.visible = true


func go_back() -> void:
	if through and not main.P.dead and not main.combat.in_fight():
		main.crypt.set_out(main.crypt.CANDLE)   # waits for the floor if it has to be made first


## crypt.gd travel(): the player stands where they lit it.
func came_back() -> void:
	main.P.face = float(way["face"])
	main.yaw = main.P.face + PI
	close()


# ---------------- every frame ----------------
func tick(dt: float) -> void:
	var P = main.P
	if lighting >= 0.0:
		_burn(dt)
	if through and main.wd.in_crypt(P.x, P.z):
		close("The door your candle opened burns out, now that you have come down another way.")
	var at = door()
	if at == null:
		return
	if node == null:
		_build(at)
	var d := _flat(at)
	node.visible = d < SEEN
	var here: bool = d < REACH and not P.dead
	tag.visible = here
	if here:
		tag.text = main.keys.fill("[{interact}] ") + ("Go back to " + _where() if through else "Go to Fort Aldmere")
		if pending:
			pending = false
			main.click_target = false
			use()
	elif pending and not main.click_target:
		pending = false   # they went somewhere else instead
	var panel = main.crypt.panel
	if panel != null and panel.visible and panel.get_meta("kind", "") == KIND and d > REACH + 1.0:
		panel.visible = false


func _burn(dt: float) -> void:
	var P = main.P
	lighting += dt
	var why := "Interrupted" if P.moving or P.dead or P.air else refusal()
	var full := float(cfg["seconds"])
	if why != "" or lighting >= full:
		lighting = -1.0
		main.hud.set_cast(-1.0, "")
		if why != "":
			main.hud.error(why)
		else:
			_open()
		return
	main.hud.set_cast(lighting / full, "Lighting the candle")


## A click on the door: use it, or walk over to it first.
func click(mp: Vector2, cam: Camera3D) -> bool:
	pending = false
	var at = door()
	if at == null:
		return false
	var p: Vector3 = at + Vector3(0, 1.3, 0)
	if cam.is_position_behind(p) or p.distance_to(cam.position) > 40.0 or cam.unproject_position(p).distance_to(mp) > 60.0:
		return false
	if not use():
		pending = true
		main.approach = null
		main.ctx = at.x
		main.ctz = at.z
		main.click_target = true
	return true


func _flat(at: Vector3) -> float:
	return Vector2(at.x - main.P.x, at.z - main.P.z).length()


# ---------------- the look ----------------
func _clear() -> void:
	pending = false
	if is_instance_valid(node):
		node.queue_free()
	node = null
	tag = null


func _build(at: Vector3) -> void:
	if _mesh.is_empty():
		_make_meshes()
	node = Node3D.new()
	node.name = "EmberDoor"
	node.position = at
	var from: Vector3 = _fort("to") if through else Vector3(float(way["x"]), 0, float(way["z"]))
	node.rotation.y = atan2(from.x - at.x, from.z - at.z)
	main.world_root.add_child(node)
	var veil := MeshInstance3D.new()
	veil.mesh = _mesh["veil"]
	veil.position.y = DOOR.y + 0.15
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(veil)
	var chain := MultiMeshInstance3D.new()
	chain.multimesh = _mesh["chain"]
	chain.position = veil.position
	chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(chain)
	var light := OmniLight3D.new()
	light.light_color = EMBER
	light.light_energy = 1.6
	light.omni_range = 6.0
	light.position = Vector3(0, 1.4, 0.6)
	light.distance_fade_enabled = true
	light.distance_fade_begin = SEEN * 0.6
	light.distance_fade_length = 10.0
	node.add_child(light)
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.0035
	tag.outline_size = 10
	tag.modulate = Color("#ffe6b8")
	tag.no_depth_test = true
	tag.position = Vector3(0, 3.0, 0)
	tag.visible = false
	node.add_child(tag)


## The burning sheet, and the links of the chain round it, every other one turned on its side.
static func _make_meshes() -> void:
	var sh := Shader.new()
	sh.code = CODE
	var fire := ShaderMaterial.new()
	fire.shader = sh
	fire.set_shader_parameter("col", EMBER)
	var q := QuadMesh.new()
	q.size = DOOR * 2.0
	q.material = fire
	_mesh["veil"] = q
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#2c2624")
	iron.metallic = 0.6
	iron.roughness = 0.5
	iron.emission_enabled = true
	iron.emission = Color("#c23c08")
	iron.emission_energy_multiplier = 0.15
	var link := TorusMesh.new()
	link.inner_radius = 0.055
	link.outer_radius = 0.11
	link.rings = 12
	link.ring_segments = 6
	link.material = iron
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = link
	mm.instance_count = LINKS
	for i in LINKS:
		var a := i / float(LINKS) * TAU
		var along := Vector3(-DOOR.x * sin(a), DOOR.y * cos(a), 0).normalized()
		var side := Vector3(0, 0, 1) if i % 2 == 0 else along.cross(Vector3(0, 0, 1))
		# a torus lies flat round its y axis; it is drawn out along the chain
		var b := Basis(along * 1.5, side, along.cross(side))
		mm.set_instance_transform(i, Transform3D(b, Vector3(DOOR.x * cos(a), DOOR.y * sin(a), 0)))
	_mesh["chain"] = mm
