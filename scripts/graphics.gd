extends RefCounted
## Graphics presets (Low, Medium, High) read from data/graphics_presets.json.

const WD = preload("res://scripts/world_data.gd")
const FarTrees = preload("res://scripts/far_trees.gd")
const SMALL_KINDS := ["grass", "flower", "reed", "lily", "fern", "mushroom", "pebble", "pathrock", "clover"]
## Specks on the ground that every preset shows, but only as far as they can be made out. They used to
## be drawn out to the full view distance, about 500 extra draws for things under a pixel wide.
const TINY_KINDS := ["petal", "twig", "litter"]
const TINY_MIN_DIST := 45.0
const SMALL_ROCK_DIST := 100.0

var presets: Dictionary = {}
var order: Array = ["Low", "Medium", "High"]
var default_name := "Medium"
var current := "Medium"
var view_distance := 160.0


func load_presets(path: String) -> void:
	var d := WD.load_json(path)
	presets = d.get("presets", {})
	order = d.get("order", order)
	default_name = str(d.get("default", "Medium"))
	current = default_name


func cycle() -> void:
	var i := order.find(current)
	current = str(order[(i + 1) % order.size()])


func apply(vp: Viewport, env: Environment, sun: DirectionalLight3D, cam: Camera3D, veg_nodes: Array) -> void:
	if not presets.has(current):
		current = default_name
	var p: Dictionary = presets[current]
	view_distance = float(p["view_distance"])
	vp.scaling_3d_scale = float(p["render_scale"])
	var ms := int(p["msaa"])
	if ms >= 4:
		vp.msaa_3d = Viewport.MSAA_4X
	elif ms >= 2:
		vp.msaa_3d = Viewport.MSAA_2X
	else:
		vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(p["fxaa"]) else Viewport.SCREEN_SPACE_AA_DISABLED
	sun.shadow_enabled = bool(p["shadows"])
	sun.directional_shadow_max_distance = float(p["shadow_distance"])
	RenderingServer.directional_shadow_atlas_set_size(int(p["shadow_size"]), true)
	env.ssao_enabled = bool(p["ssao"])
	# fewer samples than Godot's own setting: the same picture side by side, for less of the graphics card
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	env.glow_enabled = bool(p["glow"])
	env.fog_density = float(p["fog_density"])
	env.set_meta("fog_base", float(p["fog_density"]))
	cam.far = view_distance + 80.0
	var grass_on := bool(p["grass"])
	var grass_dist := float(p["grass_distance"])
	for v in veg_nodes:
		var n: GeometryInstance3D = v["node"]
		if SMALL_KINDS.has(str(v["kind"]).rstrip("0123456789")):
			n.visible = grass_on
			n.visibility_range_end = grass_dist + 12.0
			if n.material_override is ShaderMaterial and (n.material_override as ShaderMaterial).shader.code.contains("fade_far"):
				(n.material_override as ShaderMaterial).set_shader_parameter("fade_far", grass_dist)
		elif TINY_KINDS.has(str(v["kind"]).rstrip("0123456789")):
			n.visibility_range_end = maxf(grass_dist, TINY_MIN_DIST) + 12.0
		elif str(v["kind"]).begins_with("smallrock"):
			n.visibility_range_end = minf(view_distance, SMALL_ROCK_DIST) + 12.0
		elif str(v["kind"]) == "fartree":
			n.visible = view_distance + 30.0 > FarTrees.FROM
			n.visibility_range_begin = FarTrees.FROM
			n.visibility_range_end = view_distance + 30.0
		else:
			n.visibility_range_end = minf(view_distance + 30.0, FarTrees.FROM) if n.has_meta("far") else view_distance + 30.0
