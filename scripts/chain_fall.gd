extends Node3D
## Spiked weights on chains that hang in rows from a boss room's roof and drop when a "rows" mark with
## "fall": "chains" lands (data/bosses.json, Keeper Hollis's Lock Down). boss_fights.gd makes them when the
## floor is entered, so they are drawn, and their shader ready, well before the fight. It tells them how long
## is left until the blow; they touch the floor in the very tick the damage is dealt.
## Only looks: nothing here hurts or blocks anyone. Two draws in all, one for each half of the rows.

const REST := 5.35      # how far up the weights hang when nothing is happening: just under the roof
const READY := 3.9      # ... and once they have been let down a little, as a warning
const NOTICE := 1.3     # seconds before the blow that this begins
const FALL := 0.3       # seconds the drop itself takes
const LIE := 0.4        # how long they lie there before they are hauled up again
const HAUL := 0.75
const STEP := 2.2       # metres from one chain to the next along a row
const LONG := 9.4       # from the weight to where the chain is lost in the roof

const CODE := "shader_type spatial;
render_mode diffuse_burley;
#include \"res://assets/shaders/crypt_light.gdshaderinc\"
uniform float up = 5.35;
uniform float rattle = 0.0;
uniform float slack = 0.0;
uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(0.5, 1.0, 0.7);
void vertex() {
	float r = INSTANCE_CUSTOM.x;
	float y = VERTEX.y;
	// the lower a link hangs the wider it shakes; one that has struck goes loose and whips to a stop
	VERTEX.x += rattle * 0.035 * sin(TIME * 41.0 + r * 40.0) * clamp(1.0 - y / 9.0, 0.0, 1.0);
	VERTEX.z += rattle * 0.03 * sin(TIME * 33.0 + r * 70.0) * clamp(1.0 - y / 9.0, 0.0, 1.0);
	VERTEX.x += slack * 0.3 * sin(y * 1.7 - TIME * 16.0 + r * 6.3) * smoothstep(0.6, 1.8, y) * smoothstep(9.0, 3.0, y);
	VERTEX.y += up * (1.0 + 0.16 * (r - 0.5));
}
void fragment() {
	// nothing hangs in front of the camera's nose; further off a chain is too thin to hide anyone
	if (-VERTEX.z < 4.0 + 1.5 * fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584))))) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.5;
	SPECULAR = 0.6;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = half_light(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) + ALBEDO * (0.08 + 0.4 * edge) + glow_color * COLOR.a * (0.12 + glow);
}"

static var _mesh: ArrayMesh
static var _shader: Shader

var level := 0
var rows: Array = [[], []]        # for each half: where its weights come down
var mats: Array = []
var since: Array = [-1.0, -1.0]   # seconds since that half struck, or -1
var left: Array = [-1.0, -1.0]    # seconds until it strikes, or -1
var up: Array = [REST, REST]


## spots: for each half of the rows, the floor points under its chains.
func setup(spots: Array, y: float, col: Color) -> void:
	rows = spots
	position.y = y
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
		_mesh = _chain_mesh()
	for half in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _mesh
		mm.instance_count = rows[half].size()
		for i in rows[half].size():
			var p: Vector2 = rows[half][i]
			var r := fposmod(sin(p.x * 12.9 + p.y * 78.2) * 43758.5, 1.0)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r * TAU), Vector3(p.x, 0, p.y)))
			mm.set_instance_custom_data(i, Color(r, 0, 0, 0))
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter("glow_color", col)
		mats.append(mat)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = REST + 1.0      # the shader lifts them
		add_child(mi)


## The blow of this half lands in secs.
func warn(half: int, secs: float) -> void:
	left[half] = secs


## The blow lands now.
func strike(half: int) -> void:
	left[half] = -1.0
	since[half] = 0.0
	up[half] = 0.0


## The fight is over, or the blow will not come: whatever hangs ready goes back up.
func rest() -> void:
	for half in 2:
		if left[half] >= 0.0:
			left[half] = -1.0
			since[half] = LIE + HAUL * (1.0 - clampf(up[half] / REST, 0.0, 1.0))


## Runs on the fight's own clock, after the marks.
func step(dt: float) -> void:
	for half in 2:
		var rattle := 0.0
		var slack := 0.0
		var glow := 0.0
		if left[half] >= 0.0 and left[half] <= NOTICE:
			var l: float = left[half]
			if l > FALL:
				var k := smoothstep(0.0, 0.4, NOTICE - l)
				up[half] = lerpf(REST, READY, k)
				rattle = k
				glow = k * 0.6
			else:
				up[half] = READY * (1.0 - pow(1.0 - l / FALL, 2.0))
				glow = 1.0
		elif since[half] >= 0.0:
			var s: float = since[half]
			since[half] = s + dt
			slack = exp(-s * 5.0)
			glow = exp(-s * 6.0) * 1.5
			up[half] = REST * smoothstep(0.0, 1.0, (s - LIE) / HAUL)
			if s >= LIE + HAUL:
				since[half] = -1.0
		else:
			up[half] = REST
		var m: ShaderMaterial = mats[half]
		m.set_shader_parameter("up", up[half])
		m.set_shader_parameter("rattle", rattle)
		m.set_shader_parameter("slack", slack)
		m.set_shader_parameter("glow", glow)


## The n weights of this half that came down nearest to a point.
func nearest(half: int, p: Vector2, n: int) -> Array:
	var all: Array = rows[half].duplicate()
	all.sort_custom(func(a, b): return a.distance_squared_to(p) < b.distance_squared_to(p))
	return all.slice(0, n)


# ---------------- the model ----------------
## One chain with its weight, the weight's underside at 0. Built here, so there is no file to import.
static func _chain_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)      # chunky, flat sides, like the crypt's own stonework
	var iron := Color(0.115, 0.108, 0.11, 0.0)
	var c := Vector3(0, 0.36, 0)
	# the weight: a faceted ball with a studded band that takes the light of Hollis's lantern
	var prof := [[-0.34, 0.08], [-0.24, 0.24], [-0.07, 0.335], [0.07, 0.335], [0.24, 0.24], [0.34, 0.08]]
	for i in prof.size() - 1:
		var band := i == 2
		for j in 10:
			var q: Array = []
			for o in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var a: float = TAU * o[1] / 10.0
				q.append(c + Vector3(cos(a) * prof[o[0]][1], prof[o[0]][0], sin(a) * prof[o[0]][1]))
			_quad(s, q, Color(0.08, 0.2, 0.14, 0.7) if band else iron * (1.25 if i > 2 else 0.8))
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 1, 1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(-1, 1, 1)]:
		var n: Vector3 = d.normalized()
		var u := n.cross(Vector3(0.3, 1, 0.2)).normalized() * 0.085
		var w := n.cross(u)
		for k in 4:
			var a0 := TAU * k / 4.0
			var a1 := TAU * (k + 1) / 4.0
			var tri := [c + n * 0.29 + u * cos(a0) + w * sin(a0), c + n * 0.29 + u * cos(a1) + w * sin(a1), c + n * 0.58]
			_tri(s, tri, [Color(0.12, 0.115, 0.118, 0), Color(0.12, 0.115, 0.118, 0), Color(0.42, 0.4, 0.38, 0)], c + n * 0.3)
	# links, each turned a quarter from the last
	var half := 0.255
	var y := 0.86
	var i := 0
	while y < LONG:
		_link(s, Vector3(0, y, 0), half, 0.125, 0.047, i % 2 == 1, Color(0.15, 0.138, 0.132, 0) * (0.9 + 0.2 * fposmod(i * 0.618, 1.0)))
		y += half * 2.0 - 0.094
		i += 1
	s.generate_normals()
	return s.commit()


static func _link(s: SurfaceTool, c: Vector3, tall: float, wide: float, r: float, turned: bool, col: Color) -> void:
	var ring: Array = []
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		ring.append(Vector3(clampf(cos(a) * 1.25, -1, 1) * wide, sin(a) * tall / 0.924, 0))
	var pts: Array = []
	for k in 8:
		var t: Vector3 = (ring[(k + 1) % 8] - ring[(k + 7) % 8]).normalized()
		var o := t.cross(Vector3(0, 0, 1))
		var sec: Array = []
		for j in 4:
			var b := TAU * (j + 0.5) / 4.0
			var p: Vector3 = ring[k] + (o * cos(b) + Vector3(0, 0, 1) * sin(b)) * r * 1.2
			sec.append(c + (Vector3(p.z, p.y, p.x) if turned else p))
		pts.append(sec)
	for k in 8:
		var n: int = (k + 1) % 8
		var inside: Vector3 = c + ((Vector3(0, ring[k].y + ring[n].y, ring[k].x + ring[n].x) if turned else ring[k] + ring[n]) as Vector3) * 0.5
		for j in 4:
			var q := [pts[k][j], pts[n][j], pts[n][(j + 1) % 4], pts[k][(j + 1) % 4]]
			_tri(s, [q[0], q[1], q[2]], [col, col, col], inside)
			_tri(s, [q[0], q[2], q[3]], [col, col, col], inside)


static func _quad(s: SurfaceTool, q: Array, col: Color) -> void:
	_tri(s, [q[0], q[1], q[2]], [col, col, col], Vector3(0, 0.36, 0))
	_tri(s, [q[0], q[2], q[3]], [col, col, col], Vector3(0, 0.36, 0))


## A triangle that faces away from the point inside.
static func _tri(s: SurfaceTool, p: Array, col: Array, inside: Vector3) -> void:
	var n: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	var order := [0, 1, 2] if n.dot((p[0] + p[1] + p[2]) / 3.0 - inside) > 0.0 else [0, 2, 1]
	for k in order:
		s.set_color(col[k])
		s.add_vertex(p[k])
