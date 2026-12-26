extends SubViewportContainer
## The player's own character in some gear, turning slowly in a small picture of its own. Drag to turn it.
## It is drawn only while it can be seen.

const TURN := 0.35        # radians a second when left alone
var main
var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _model: Dictionary = {}
var _shown := []          # what is on it now, so the same gear is not built twice
var _held := false
var _t := 0.0


func _init(main_ref) -> void:
	main = main_ref
	stretch = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG


func _ready() -> void:
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.positional_shadow_atlas_size = 0
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a9b4cc")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	_cam.environment = env
	_cam.fov = 26.0
	_vp.add_child(_cam)
	# warm from the upper left, cold from behind, as in the target's portrait
	for l in [[Color("#ffe2b8"), 1.5, Vector3(-35, -35, 0)], [Color("#8fb4ff"), 1.0, Vector3(-25, 150, 0)]]:
		var sun := DirectionalLight3D.new()
		sun.light_color = l[0]
		sun.light_energy = l[1]
		sun.rotation_degrees = l[2]
		_vp.add_child(sun)
	_cam.position = Vector3(0, 1.03, 4.8)
	_cam.current = true


## Dresses it as a class in equip (slot -> item id).
func wear(equip: Dictionary, cls: String) -> void:
	var now := [equip, cls]
	if now == _shown:
		return
	_shown = now
	if not _model.is_empty():
		_model["root"].queue_free()
	var look: Dictionary = main.look_in(equip, cls)
	look["_set"] = "guard"   # standing at ease
	look.erase("sheathe")
	_model = main.models.make_human(look)
	_vp.add_child(_model["root"])


func _process(dt: float) -> void:
	if _model.is_empty() or not is_visible_in_tree():
		return
	_t += dt
	main.models.animate(_model, _t * 2.0, false, 1.0, dt)
	if not _held:
		_model["root"].rotation.y += dt * TURN


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_held = ev.pressed
		accept_event()
	elif ev is InputEventMouseMotion and _held and not _model.is_empty():
		_model["root"].rotation.y += ev.relative.x * 0.012
		accept_event()
