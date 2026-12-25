extends Node3D
## The chains a boss throws and swings: a hook that flies out on a chain, catches someone and drags them
## in, and a storm of weighted chains whirled round it (Brannoc the Gaoler, "lash" in data/bosses.json).
## boss_fights.gd makes it when the floor is entered and says every tick what to show: circle(), shot() or
## storm(). Whatever isn't asked for again by the next step() is put away. Only looks: nothing here hurts
## or moves anyone. Three draws at most: the links, the hook, the weights.

const ChainFall = preload("res://scripts/chain_fall.gd")
const PITCH := 0.36        # metres from one link to the next
const ARMS := 4            # chains in the storm
const MOST := 200          # links there are
const OVER := 3.1          # how high the storm passes over someone who stands in close, metres
const CLOSE := 4.0         # ... and how far out "close" reaches

const CODE := "shader_type spatial;
render_mode diffuse_burley;
#include \"res://assets/shaders/crypt_light.gdshaderinc\"
uniform vec3 glow_color : source_color = vec3(0.5, 1.0, 0.7);
uniform float glow = 0.0;
void fragment() {
	// nothing swings through the camera's nose
	if (-VERTEX.z < 2.0 + 1.5 * fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584))))) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.5;
	SPECULAR = 0.6;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = half_light(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) + ALBEDO * (0.1 + 0.4 * edge) + glow_color * (COLOR.a * (0.3 + glow) + glow * edge * 0.25);
}"

static var _shader: Shader
static var _link_mesh: ArrayMesh
static var _hook_mesh: ArrayMesh
static var _ball_mesh: ArrayMesh

var level := 0
var hook: MeshInstance3D
var links: MultiMesh
var balls: MultiMesh
var mat: ShaderMaterial
var held: Node3D            # the hook in the boss's hand, hidden while it is out on the chain
var _asked := false
var _t := 0.0


func setup(col: Color) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
		_link_mesh = _make_link()
		_hook_mesh = _make_hook()
		_ball_mesh = _make_ball()
	mat = ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("glow_color", col)
	links = _many(_link_mesh, MOST)
	balls = _many(_ball_mesh, ARMS)
	hook = MeshInstance3D.new()
	hook.mesh = _hook_mesh
	hook.material_override = mat
	hook.visible = false
	add_child(hook)


func _many(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-45, -2, -45), Vector3(90, 12, 90))   # links move every frame; this saves working it out
	add_child(mi)
	return mm


## Runs once a tick, after the fight: puts away what nobody asked for.
func step(dt: float) -> void:
	_t += dt
	if not _asked:
		links.visible_instance_count = 0
		balls.visible_instance_count = 0
		hook.visible = false
		_hold_out(null)
	_asked = false


func _hold_out(w) -> void:
	if held != null and is_instance_valid(held):
		held.visible = true
	held = w
	if held != null:
		held.visible = false


## The hook swung round on a short chain over the boss's head before the throw. k: 0 to 1, how far wound up.
func circle(hand: Vector3, mid: Vector3, k: float, weapon) -> void:
	_begin(mid, 0.5 * k)
	_hold_out(weapon)
	var a := 5.0 * k + 13.0 * k * k     # faster and faster, a good two and a half turns
	var r := lerpf(0.7, 2.1, k)
	var at := mid + Vector3(sin(a) * r, 0.35 * sin(a * 0.5), cos(a) * r)
	_lay_chain([hand, hand.lerp(at, 0.5) + Vector3(0, 0.12, 0), at], 0)
	_hook_at(at, Vector3(cos(a), 0, -sin(a)) + (at - hand).normalized() * 0.8)


## The hook out on its chain, from the boss's hand to where it is now. slack: 0 pulled tight, 1 loose.
func shot(hand: Vector3, at: Vector3, slack: float, weapon) -> void:
	_begin(hand.lerp(at, 0.5), 0.7 if slack < 0.1 else 0.3)
	_hold_out(weapon)
	var far := hand.distance_to(at)
	var side := (at - hand).cross(Vector3.UP).normalized()
	var pts: Array = []
	var n := maxi(2, int(far / 0.8))
	for i in n + 1:
		var k := float(i) / n
		var p := hand.lerp(at, k)
		p += side * sin(k * far * 1.1 - _t * 30.0) * 0.28 * slack * sin(k * PI)
		p.y -= sin(k * PI) * minf(far * 0.05, 0.7) * slack
		pts.append(p)
	_lay_chain(pts, 0)
	_hook_at(at, at - hand)


## The storm: chains with weights whirled round mid, out to reach metres. Close in they pass overhead,
## beyond that at the height of a chest. turn: radians they have gone round.
func storm(mid: Vector3, turn: float, reach: float, heat: float, weapon) -> void:
	_begin(mid, heat)
	_hold_out(weapon)
	var n := 0
	for arm in ARMS:
		var pts: Array = []
		var r := 0.35
		while true:
			var a := turn + TAU * arm / ARMS - r * 0.085      # the far end trails behind
			var y := lerpf(OVER, 1.0 + 0.25 * sin(r * 1.3 + arm * 2.0 + turn), smoothstep(CLOSE - 1.0, CLOSE + 2.6, r))
			pts.append(Vector3(mid.x + sin(a) * r, mid.y + y, mid.z + cos(a) * r))
			if r >= reach:
				break
			r = minf(r + 0.7, reach)
		n = _lay_chain(pts, n)
		balls.set_instance_transform(arm, Transform3D(Basis(Vector3.UP, turn * 2.0), pts[-1] - position))
	balls.visible_instance_count = ARMS
	hook.visible = false


func _begin(mid: Vector3, glow: float) -> void:
	_asked = true
	balls.visible_instance_count = 0
	mat.set_shader_parameter("glow", glow)
	position = mid


## Links along the points, from link n on. Returns how many are laid by then.
func _lay_chain(pts: Array, n: int) -> int:
	var due := 0.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var d: Vector3 = pts[i + 1] - a
		var ln := d.length()
		if ln < 0.001:
			continue
		d /= ln
		var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		var b := Basis(side, d, side.cross(d))
		while due <= ln and n < MOST:
			links.set_instance_transform(n, Transform3D(b if n % 2 == 0 else Basis(b.z, d, -b.x), a + d * due - position))
			n += 1
			due += PITCH
		due -= ln
	links.visible_instance_count = n
	return n


func _hook_at(at: Vector3, dir: Vector3) -> void:
	hook.visible = true
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	hook.transform = Transform3D(Basis(side, d, side.cross(d)), at - position)


# ---------------- the models, built here so there is no file to import ----------------
static func _start() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)      # chunky, flat sides, like the crypt's own stonework
	return s


static func _done(s: SurfaceTool) -> ArrayMesh:
	s.generate_normals()
	return s.commit()


static func _make_link() -> ArrayMesh:
	var s := _start()
	ChainFall._link(s, Vector3.ZERO, 0.23, 0.12, 0.043, false, Color(0.13, 0.12, 0.115, 0.0))
	return _done(s)


## A square bar through the points, thinning from r0 to r1.
static func _bar(s: SurfaceTool, pts: Array, r0: float, r1: float, col: Color, tip: Color) -> void:
	var rings: Array = []
	var n := pts.size() - 1
	for i in n + 1:
		var t: Vector3 = (pts[mini(i + 1, n)] - pts[maxi(i - 1, 0)]).normalized()
		var u := t.cross(Vector3(0.31, 0.17, 0.93)).normalized()
		var v := t.cross(u)
		var r := lerpf(r0, r1, pow(float(i) / n, 1.6))
		var ring: Array = []
		for k in 6:
			ring.append(pts[i] + (u * cos(TAU * k / 6.0) + v * sin(TAU * k / 6.0)) * r)
		rings.append(ring)
	for i in n:
		var c0 := col.lerp(tip, float(i) / n)
		var c1 := col.lerp(tip, float(i + 1) / n)
		var inside: Vector3 = (pts[i] + pts[i + 1]) * 0.5
		for k in 6:
			var l := (k + 1) % 6
			ChainFall._tri(s, [rings[i][k], rings[i + 1][k], rings[i + 1][l]], [c0, c1, c1], inside)
			ChainFall._tri(s, [rings[i][k], rings[i + 1][l], rings[i][l]], [c0, c1, c0], inside)


## A grapnel as long as an arm: a shank with an eye for the chain and three barbed hooks that curl back.
## It points along +y, the points of its hooks look back down the chain.
static func _make_hook() -> ArrayMesh:
	var s := _start()
	var iron := Color(0.12, 0.113, 0.11, 0.0)
	var bright := Color(0.4, 0.385, 0.36, 0.12)
	_bar(s, [Vector3(0, -0.15, 0), Vector3(0, 0.25, 0), Vector3(0, 0.72, 0)], 0.07, 0.1, iron, iron)
	_bar(s, [Vector3(0, 0.6, 0), Vector3(0, 0.78, 0), Vector3(0, 0.96, 0)], 0.13, 0.02, iron, bright)
	for k in 3:
		var o := Vector3(sin(TAU * k / 3.0), 0, cos(TAU * k / 3.0))
		var pts: Array = []
		for p in [[0.04, 0.6], [0.2, 0.76], [0.4, 0.72], [0.52, 0.52], [0.52, 0.28], [0.44, 0.08]]:
			pts.append(o * p[0] + Vector3(0, p[1], 0))
		_bar(s, pts, 0.09, 0.012, iron, bright)
		_bar(s, [o * 0.51 + Vector3(0, 0.34, 0), o * 0.4 + Vector3(0, 0.38, 0), o * 0.3 + Vector3(0, 0.46, 0)], 0.05, 0.01, iron, bright)
	return _done(s)


static func _make_ball() -> ArrayMesh:
	var s := _start()
	var iron := Color(0.12, 0.113, 0.11, 0.0)
	var prof := [[-0.3, 0.05], [-0.2, 0.22], [0.0, 0.31], [0.2, 0.22], [0.3, 0.05]]
	for i in prof.size() - 1:
		for j in 8:
			var q: Array = []
			for o in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var a: float = TAU * o[1] / 8.0
				q.append(Vector3(cos(a) * prof[o[0]][1], prof[o[0]][0], sin(a) * prof[o[0]][1]))
			var c := iron * (1.2 if i > 1 else 0.85)
			ChainFall._tri(s, [q[0], q[1], q[2]], [c, c, c], Vector3.ZERO)
			ChainFall._tri(s, [q[0], q[2], q[3]], [c, c, c], Vector3.ZERO)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(1, 1, 1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(-1, 1, 1)]:
		var n: Vector3 = d.normalized()
		_bar(s, [n * 0.2, n * 0.38, n * 0.56], 0.09, 0.008, iron, Color(0.4, 0.385, 0.36, 0.2))
	return _done(s)
