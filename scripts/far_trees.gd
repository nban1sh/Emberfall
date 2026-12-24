extends RefCounted
## Trees and bushes far away. Past FROM metres each one is a single upright picture of its model, taken
## beforehand from eight sides (art-src/far-trees/bake_far_trees.gd), instead of a few hundred
## triangles. All the trees of a patch of ground are then one draw, whatever their kind. The pictures
## also hold which way each surface faces, so sun and moon light them like the real trees.
## Without the picture files every tree stays a full model at any distance.

const KINDS := ["pine", "oak", "birch", "deadtree", "bush"]
const FROM := 100.0
const VIEWS := 8               # sides each model is photographed from
const CELL := 192              # pixels of one photograph
const DIR := "res://assets/nature-extra/far-trees/"

const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, shadows_disabled;
uniform sampler2D color_tex : source_color, filter_linear_mipmap;
uniform sampler2D facing_tex : source_color, filter_linear_mipmap;
uniform float rows = 1.0;
const float VIEWS = %d.0;
varying flat vec2 corner;
varying flat mat3 turn;
void vertex() {
	// INSTANCE_CUSTOM: the model's row in the pictures, its reach from the middle, its lowest and highest point
	vec3 at = MODEL_MATRIX[3].xyz;
	vec2 to_cam = normalize(CAMERA_POSITION_WORLD.xz - at.xz + vec2(0.0001));
	vec3 wide = MODEL_MATRIX[0].xyz;
	vec3 deep = MODEL_MATRIX[2].xyz;
	float grow = length(wide);
	float side = atan(dot(to_cam, wide.xz), dot(to_cam, deep.xz)) / TAU;
	corner = vec2(mod(round(side * VIEWS), VIEWS), round(INSTANCE_CUSTOM.x));
	turn = mat3(normalize(wide), normalize(MODEL_MATRIX[1].xyz), normalize(deep));
	vec3 wp = at + vec3(to_cam.y, 0.0, -to_cam.x) * VERTEX.x * INSTANCE_CUSTOM.y * grow
		+ vec3(0.0, 1.0, 0.0) * mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, VERTEX.y) * length(MODEL_MATRIX[1].xyz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec2 uv = (corner + clamp(UV, vec2(0.005), vec2(0.995))) / vec2(VIEWS, rows);
	vec4 c = texture(color_tex, uv);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (turn * (texture(facing_tex, uv).rgb * 2.0 - 1.0)));
	ROUGHNESS = 1.0;
	SPECULAR = 0.3;
}
"""

var models: Dictionary = {}    # kind with number -> {"row", "radius", "low", "high"}
var _mat: ShaderMaterial
var _quad: ArrayMesh
var _cells: Dictionary = {}    # patch -> {"xf", "data", "box", "nodes"}


func _init() -> void:
	if not (ResourceLoader.exists(DIR + "color.png") and FileAccess.file_exists(DIR + "models.json")):
		return
	models = JSON.parse_string(FileAccess.get_file_as_string(DIR + "models.json"))
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = SHADER % VIEWS
	_mat.set_shader_parameter("color_tex", load(DIR + "color.png"))
	_mat.set_shader_parameter("facing_tex", load(DIR + "facing.png"))
	_mat.set_shader_parameter("rows", float(models.size()))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_quad = ArrayMesh.new()
	_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_quad.surface_set_material(0, _mat)


## Takes note of one group of trees (all of one model, in one patch). xf: where each stands, in the world.
func add(node: MultiMeshInstance3D, kind: String, xf: Array, patch: Vector2i) -> void:
	if not models.has(kind):
		return
	var m: Dictionary = models[kind]
	if not _cells.has(patch):
		_cells[patch] = {"xf": [], "data": [], "box": null, "nodes": []}
	var c: Dictionary = _cells[patch]
	var reach := AABB(Vector3(-m["radius"], m["low"], -m["radius"]), Vector3(2.0 * m["radius"], m["high"] - m["low"], 2.0 * m["radius"]))
	for t in xf:
		c["xf"].append(t)
		c["data"].append(Color(m["row"], m["radius"], m["low"], m["high"]))
		var b: AABB = (t as Transform3D) * reach
		c["box"] = b if c["box"] == null else (c["box"] as AABB).merge(b)
	c["nodes"].append(node)


## Makes the pictures' nodes and returns them. A patch's models and its pictures get the same box, so
## that they change places at the same moment.
func build(root: Node3D) -> Array:
	var out: Array = []
	for patch in _cells:
		var c: Dictionary = _cells[patch]
		var box: AABB = c["box"]
		var mid := box.get_center()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _quad
		mm.instance_count = c["xf"].size()
		for i in mm.instance_count:
			var t: Transform3D = c["xf"][i]
			mm.set_instance_transform(i, Transform3D(t.basis, t.origin - mid))
			mm.set_instance_custom_data(i, c["data"][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = mid
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(box.position - mid, box.size)
		root.add_child(node)
		out.append(node)
		for n in c["nodes"]:
			n.custom_aabb = AABB(box.position - n.position, box.size)
			n.set_meta("far", true)
	_cells.clear()
	return out
