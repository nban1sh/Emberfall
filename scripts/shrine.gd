extends RefCounted
## The Forgotten Shrine in the southeast woods: a small flame on the altar between the four arches (the
## stones are in world_builder.gd _landmarks). The last door of the crypt (last_door.gd) opens only to
## someone blessed here. The flame gives its blessing once Wenna has told the player about it
## (quests.json vault_shrine) or they have stood before the door, and after that it can send them down
## again, so nobody has to walk the crypt twice. What it has given is in the crypt's save: crypt.deep["blessed"].

const REACH := 3.4            # how close the player stands to use it
const SEEN := 70.0            # metres at which the flame stops being drawn
const FLAME_Y := 1.42         # the bottom of the bowl on the altar
const QUEST := "vault_shrine"
const PALE := Color("#ff9a4a")
const GOLD := Color("#ff8c22")
const VAULT := "vault"        # the waystone beside Wenna

var main
var root: Node3D
var moving: Array = []        # what must not be joined into the still scenery (static_merge.gd)
var light: OmniLight3D
var tag: Label3D
var shown := -1               # 0: a small flame, 1: blessed, a tall one
var pending := false          # walking over to use it after a click
var _flames: Array = []
var _leap: Tween


func build(main_ref) -> void:
	main = main_ref
	var sh: Dictionary = main.wd.d["shrine"]
	root = Node3D.new()
	root.name = "ShrineFlame"
	root.position = main.wd.tw(float(sh["x"]), float(sh["y"]))
	main.world_root.add_child(root)
	for i in 3:
		var q := QuadMesh.new()
		q.size = Vector2(0.62, 1.05)
		q.center_offset = Vector3(0, 0.52, 0)
		var m := ShaderMaterial.new()
		m.shader = preload("res://assets/shaders/ember_fire.gdshader")
		m.set_shader_parameter("seed", 1.3 + i * 4.1)
		var f := MeshInstance3D.new()
		f.mesh = q
		f.material_override = m
		f.position = Vector3([0.0, -0.12, 0.13][i], FLAME_Y, [0.0, 0.08, -0.06][i])
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visibility_range_end = SEEN
		root.add_child(f)
		_flames.append(f)
		moving.append(f)
	light = OmniLight3D.new()
	light.position = Vector3(0, FLAME_Y + 0.7, 0)
	light.distance_fade_enabled = true
	light.distance_fade_begin = SEEN * 0.6
	light.distance_fade_length = 12.0
	root.add_child(light)
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.0035
	tag.outline_size = 10
	tag.modulate = Color("#ffe6b8")
	tag.no_depth_test = true
	tag.position = Vector3(0, 2.75, 0)
	tag.visible = false
	root.add_child(tag)
	_show(0)


## The shrine stays standing between characters: main_ref is the game it is in now.
func adopt(main_ref) -> void:
	main = main_ref
	pending = false
	tag.visible = false
	_show(0)


func _show(n: int) -> void:
	shown = n
	if _leap != null:
		_leap.kill()
	var c := GOLD if n > 0 else PALE
	for i in _flames.size():
		var f: MeshInstance3D = _flames[i]
		f.scale = Vector3.ONE * _tall(i)
		f.material_override.set_shader_parameter("col", c)
		f.material_override.set_shader_parameter("strength", 0.7 if i == 0 else 0.4)
	light.light_color = c.lerp(Color.WHITE, 0.25)
	light.light_energy = _energy()
	light.omni_range = 9.0 if n > 0 else 6.0


func _tall(i: int) -> float:
	return (1.25 if shown > 0 else 0.7) * (1.0 if i == 0 else 0.62)


func _energy() -> float:
	return 1.8 if shown > 0 else 0.9


## The flame leaps up as it gives its blessing, and settles taller than it was.
func _flare(k: float) -> void:
	light.light_energy = _energy() * (1.0 + 2.5 * k)
	for i in _flames.size():
		_flames[i].scale = Vector3.ONE * _tall(i) * (1.0 + 1.1 * k)


# ---------------- what it has given ----------------
func blessed() -> bool:
	return main.crypt.deep["blessed"].has("shrine")


## Whether the player has a reason to ask for it: Wenna sent them, or the door turned them away.
func ready() -> bool:
	return main.qs.st(QUEST).get("s", "") != "" or main.crypt.deep["blessed"].has("door_seen")


func near(r := REACH) -> bool:
	return Vector2(root.position.x - main.P.x, root.position.z - main.P.z).length() < r


func tick() -> void:
	if (1 if blessed() else 0) != shown:
		_show(1 if blessed() else 0)
	var here: bool = near() and not main.P.dead
	tag.visible = here
	if here:
		tag.text = "Forgotten Shrine\n[F] " + ("Follow the flame back to the crypt" if blessed() else "Receive the blessing" if ready() else "Look at the flame")
		if pending:
			pending = false
			main.click_target = false
			use()
	elif pending and not main.click_target:
		pending = false   # they went somewhere else instead
	var panel = main.crypt.panel
	if panel != null and panel.visible and panel.get_meta("kind", "") == "flame" and not near(REACH + 1.0):
		panel.visible = false


## F or T beside the altar. True if the player is there.
func use() -> bool:
	if main.P.dead or not near():
		return false
	if main.combat.in_combat():
		main.hud.error("Not while you are fighting")
	elif blessed():
		_open_ways()
	elif ready():
		bless()
	else:
		main.hud.chat("sys", "A small flame burns in the bowl. There's no wood or oil under it, and nobody seems to look after it.")
	return true


## A click on the altar: use it, or walk over to it first.
func click(mp: Vector2, cam: Camera3D) -> bool:
	pending = false
	var p := root.position + Vector3(0, 1.3, 0)
	if cam.is_position_behind(p) or p.distance_to(cam.position) > 40.0 or cam.unproject_position(p).distance_to(mp) > 60.0:
		return false
	if not use():
		pending = true
		main.approach = null
		main.ctx = root.position.x
		main.ctz = root.position.z
		main.click_target = true
	return true


func bless() -> void:
	main.crypt.deep["blessed"].append("shrine")
	main.crypt._save_deep()
	_show(1)
	_leap = root.create_tween()
	_leap.tween_method(_flare, 1.0, 0.0, 2.2).set_ease(Tween.EASE_OUT)
	main.sfx("holy_strike")
	main.combat.fx(main.P, GOLD, 2.2)
	main.hud.banner("The shrine's blessing", "The last door of the crypt will open for you")
	main.hud.chat("sys", "You hold your hands over the flame. It climbs between your fingers, and it doesn't burn. The last door of the crypt, on floor 15, will open for you now.")
	main.qs._check_visit()
	_open_ways()


## The flame takes a blessed player back down: to the vault's waystone, or to the door that turned them away.
func _open_ways() -> void:
	var ways: Array = []
	if main.crypt.deep["attuned"].has(VAULT):
		ways.append([VAULT, "To the Ember Vault, where Wenna waits (floor 13)"])
	if main.crypt.deep["blessed"].has("door_seen"):
		ways.append([main.crypt.LAST_DOOR, "To the last door (floor 15)"])
	if ways.is_empty():
		return
	main.click_target = false
	var vb: VBoxContainer = main.crypt._clear_panel()
	main.crypt.panel.set_meta("kind", "flame")
	main.hud.window_head(vb, "Forgotten Shrine", func(): main.crypt.panel.visible = false)
	vb.add_child(main.hud._wrap("The flame leans toward the hill and the crypt under it. It can take you back down.", 16))
	for w in ways:
		var b := Button.new()
		b.text = w[1]
		b.custom_minimum_size = Vector2(390, 40)
		b.pressed.connect(main.crypt.set_out.bind(w[0]))
		vb.add_child(b)
	main.crypt.panel.visible = true
