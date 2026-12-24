extends MultiMeshInstance3D
## The sparkle on a dead creature that still holds loot, in the colour of the best thing it holds.
## Each spark is a small star that swells, drifts up and fades, moved by the graphics card alone, and
## a whole body of them is one draw. items.gd makes one for every body with loot (corpse["fx"]).

const SETTLE := 1.0   # seconds a body needs to fall; the sparks wait for it and then lie along it
const SHADER := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform vec3 tint : source_color = vec3(1.0);
uniform float size = 0.12;
void vertex() {
	float t = fract(TIME * (0.45 + 0.25 * INSTANCE_CUSTOM.y) + INSTANCE_CUSTOM.x);
	float s = sin(t * PI);
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + vec3(0.0, t * 0.22, 0.0), 1.0)).xyz;
	at -= normalize(at) * 0.3;   // in front of the body's own surface
	VERTEX = at + vec3(VERTEX.xy * s * s * s * size * (0.7 + 0.6 * INSTANCE_CUSTOM.z), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float r = length(p);
	float rays = max(0.0, 1.0 - p.x * 14.0) * (1.0 - p.y) + max(0.0, 1.0 - p.y * 14.0) * (1.0 - p.x);
	float core = pow(max(0.0, 1.0 - r * 2.2), 2.0);
	float halo = pow(max(0.0, 1.0 - r), 3.0) * 0.45;
	ALBEDO = mix(tint, vec3(1.0), clamp(core * 1.2, 0.0, 0.8)) * (rays * 0.9 + core * 1.6 + halo);
}
"

static var _quad: QuadMesh
static var _mats := {}   # colour and size -> material

var tag: Label3D        # the name over a rare find, if it has one
var tag_lift := 0.0     # how far the name is raised to stay clear of another one near it


## fine: a rare find or better, with more and larger sparks. The body is a model's root, or null.
func start(body: Node3D, col: Color, fine: bool) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(2, 2)
	var key := "%s %s" % [col.to_html(), fine]
	if not _mats.has(key):
		var sh := Shader.new()
		sh.code = SHADER
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tint", col)
		mat.set_shader_parameter("size", 0.2 if fine else 0.15)
		_mats[key] = mat
	material_override = _mats[key]
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = 45.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = 26 if fine else 18
	mm.visible_instance_count = 0
	for i in mm.instance_count:
		mm.set_instance_custom_data(i, Color(randf(), randf(), randf()))
	multimesh = mm
	if body == null:
		_lay(null)
		return
	var tw := create_tween()   # stops with the game, and goes when this does
	tw.tween_interval(SETTLE)
	tw.tween_callback(func(): _lay(body if is_instance_valid(body) else null))


## Puts the sparks along the body as it lies.
func _lay(body: Node3D) -> void:
	var mm := multimesh
	var spots := _joints(body) if body != null else PackedVector3Array()
	if spots.is_empty():   # a chest, or a body without a skeleton
		for i in mm.instance_count:
			spots.append(global_position + Vector3(randf_range(-0.5, 0.5), randf_range(0.1, 0.6), randf_range(-0.5, 0.5)))
	spots = _spread(spots, mm.instance_count)
	var top := 0.0
	for i in mm.instance_count:
		var at: Vector3 = spots[i % spots.size()] - global_position
		top = maxf(top, at.y)
		at += Vector3(randf_range(-0.14, 0.14), randf_range(0.0, 0.14), randf_range(-0.14, 0.14))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
	mm.visible_instance_count = -1
	if tag != null and body != null:
		tag.position.y = clampf(top + 0.55, 0.8, 2.4) + tag_lift


## Where the joints of a body are, without the stray ones some models keep far off it.
func _joints(body: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for sk: Skeleton3D in body.find_children("*", "Skeleton3D", true, false):
		if not sk.is_visible_in_tree():
			continue
		for b in range(1, sk.get_bone_count()):
			out.append(sk.global_transform * sk.get_bone_global_pose(b).origin)
	if out.is_empty():
		return out
	var mid := Vector3.ZERO
	for p in out:
		mid += p / out.size()
	var far: Array = Array(out).map(func(p): return p.distance_to(mid))
	far.sort()
	var lim: float = far[far.size() / 2] * 3.0 + 0.1
	return PackedVector3Array(Array(out).filter(func(p): return p.distance_to(mid) <= lim))


## Up to n of the spots, each as far as possible from those before it: a hand's many joints count once.
func _spread(spots: PackedVector3Array, n: int) -> PackedVector3Array:
	if spots.size() <= n:
		return spots
	var out := PackedVector3Array([spots[0]])
	var near: Array = Array(spots).map(func(p): return p.distance_squared_to(spots[0]))
	while out.size() < n:
		var k: int = near.find(near.max())
		out.append(spots[k])
		for i in spots.size():
			near[i] = minf(near[i], spots[i].distance_squared_to(spots[k]))
	return out
