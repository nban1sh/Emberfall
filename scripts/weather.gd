extends Node3D
## Weather in the woods: mist, light rain and wind, in the look of a painted storybook. Clear days are the most common.
## A spell comes and goes by itself (data/weather.json), fades out toward Fort Aldmere, and never reaches the crypt or
## the player's house. day_night.gd owns it: it sets the air for the time of day, then air() here changes that.
## The drops, the leaves and the banks of mist are one mesh each, moved by their shaders, so a spell costs one more
## draw. Tests and pictures call force("rain") to have a kind at once.

const WD := preload("res://scripts/world_data.gd")
const BANKS := 36              # banks of mist, as many as the shader's list holds
const FIELD := 70.0            # metres across the square round the camera that they stand in
const DROPS := 1050
const LEAVES_N := 320

const RAIN := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform vec3 vel = vec3(1.0, -14.0, 0.5);
uniform vec3 box = vec3(26.0, 14.0, 26.0);
uniform vec2 size = vec2(0.012, 0.5);
uniform vec4 col : source_color = vec4(0.8, 0.88, 1.0, 0.35);
uniform float amount = 0.0;   // share of the drops that fall
uniform float light = 1.0;
varying float a;
void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 c = CUSTOM0.xyz * box + vel * TIME * (0.85 + 0.3 * CUSTOM0.w);
	c = mod(c - cam, box) - box * 0.5 + cam;
	vec3 dir = normalize(vel);
	vec3 side = normalize(cross(dir, c - cam));
	float d = distance(c, cam);
	float on = step(fract(CUSTOM0.w * 17.31), amount);
	vec3 wp = c + (side * (UV.x - 0.5) * size.x * (1.0 + d * 0.12) + dir * (UV.y - 0.5) * size.y * (0.7 + 0.6 * CUSTOM0.w)) * on;
	a = smoothstep(2.0, 4.5, d) * (1.0 - smoothstep(box.x * 0.36, box.x * 0.5, d));
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	ALBEDO = col.rgb * light;
	ALPHA = col.a * a * smoothstep(0.0, 0.5, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y)) * (1.0 - abs(UV.x - 0.5) * 2.0);
}
"""

const LEAVES := """
shader_type spatial;
render_mode diffuse_lambert_wrap, cull_disabled, shadows_disabled, specular_disabled, skip_vertex_transform;
uniform vec3 vel = vec3(5.0, -0.7, 2.5);
uniform vec3 box = vec3(30.0, 9.0, 30.0);
uniform float size = 0.12;
uniform float amount = 0.0;   // share of the leaves in the air
uniform vec3 col_a : source_color = vec3(0.45, 0.6, 0.2);
uniform vec3 col_b : source_color = vec3(0.85, 0.65, 0.22);
varying vec3 tone;
void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	float r = CUSTOM0.w;
	vec3 c = CUSTOM0.xyz * box + vel * TIME * (0.7 + 0.6 * r);
	c += vec3(sin(TIME * 1.7 + r * 40.0), sin(TIME * 2.3 + r * 70.0) * 0.6, cos(TIME * 1.3 + r * 55.0)) * 0.5;
	c = mod(c - cam, box) - box * 0.5 + cam;
	float t = TIME * (3.0 + 4.0 * r) + r * 60.0;
	vec3 u = normalize(vec3(cos(t), sin(t * 0.7), sin(t)));
	vec3 v = normalize(cross(u, vec3(sin(t * 0.6), 1.0, cos(t * 0.8))));
	float d = distance(c, cam);
	float s = size * (0.7 + 0.6 * fract(r * 7.0));
	// None right in front of the camera, and none that pop out at the edge.
	s *= smoothstep(4.5, 7.5, d) * (1.0 - smoothstep(box.x * 0.4, box.x * 0.5, d));
	s *= smoothstep(0.0, 0.05, amount - fract(r * 17.31) * 0.95);
	// The quad's corners pulled into a pointed leaf.
	vec2 k = UV.x < 0.5 ? (UV.y < 0.5 ? vec2(-0.5, 0.0) : vec2(-0.08, 0.27)) : (UV.y < 0.5 ? vec2(-0.08, -0.27) : vec2(0.6, 0.0));
	vec3 wp = c + (u * k.x + v * k.y) * s;
	tone = mix(col_a, col_b, fract(r * 13.0));
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(cross(u, v), 0.0)).xyz);
}
void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 1.0;
	BACKLIGHT = tone * 0.25;
}
"""

const MIST := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float field = 70.0;
uniform vec2 size = vec2(17.0, 3.4);
uniform vec4 at[36];          // where each bank stands, set by _drift
uniform vec4 col : source_color = vec4(0.85, 0.9, 0.95, 0.3);
uniform float amount = 0.0;
uniform float light = 1.0;
varying float a;
varying float r;
void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	r = CUSTOM0.w;
	vec3 c = at[int(CUSTOM0.x + 0.5)].xyz;
	vec3 f = normalize(vec3(c.x - cam.x, 0.0, c.z - cam.z) + vec3(0.0001));
	vec3 side = vec3(-f.z, 0.0, f.x);
	float d = distance(c.xz, cam.xz);
	vec3 wp = c + (side * (UV.x - 0.5) * size.x + vec3(0.0, (0.5 - UV.y) * size.y, 0.0)) * (0.7 + 0.6 * r);
	a = smoothstep(5.0, 13.0, d) * (1.0 - smoothstep(field * 0.38, field * 0.5, d));
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 e = UV * 2.0 - 1.0;
	float shape = max(0.0, 1.0 - dot(e, e));
	// Thinned out toward its foot, so the ground doesn't cut it off in a line.
	shape *= shape * smoothstep(1.0, 0.35, UV.y);
	float n = texture(noise, UV * vec2(0.22, 0.07) + vec2(r * 7.3 + TIME * 0.004, r * 3.1)).g;
	ALBEDO = col.rgb * light;
	ALPHA = col.a * amount * a * shape * smoothstep(0.15, 0.6, n);
}
"""

var main
var data := {}
var kind := ""                 # the spell going on: mist, rain or wind, or "" for a clear day
var strength := 0.0            # 0..1, how far that spell has come in
var here := 0.0                # 0..1, how much of it reaches the place the player is
var rain: MeshInstance3D
var leaves: MeshInstance3D
var mist: MeshInstance3D
var _left := 0.0               # seconds until the sky changes its mind
var _t := 0.0
var _sway := -1.0              # how far trees bend on a clear day (world_builder.gd), once looked up
var _bent := 1.0
var _spots: Array = []         # where each bank stands before it drifts
var _at := PackedVector4Array()
var _turn := 0


func _ready() -> void:
	data = WD.load_json("res://data/weather.json")
	_left = _span("first_clear")
	rain = _swarm(DROPS, RAIN)
	leaves = _swarm(LEAVES_N, LEAVES)
	mist = _swarm(BANKS, MIST, true)
	_at.resize(BANKS)
	var k: Dictionary = data["kinds"]
	_give(rain, "size", Vector2(k["rain"]["size"][0], k["rain"]["size"][1]))
	_give(rain, "col", Color(Color(str(k["rain"]["color"])), float(k["rain"]["alpha"])))
	_give(rain, "vel", _vec(k["rain"]["velocity"]))
	_give(leaves, "size", float(k["wind"]["leaf"]))
	_give(leaves, "col_a", Color(str(k["wind"]["leaf_a"])))
	_give(leaves, "col_b", Color(str(k["wind"]["leaf_b"])))
	_give(leaves, "vel", _vec(k["wind"]["velocity"]))
	_give(mist, "col", Color(Color(str(k["mist"]["color"])), float(k["mist"]["alpha"])))
	_give(mist, "noise", load("res://assets/textures/ground_noise.png"))
	_give(mist, "field", FIELD)


func _give(mi: MeshInstance3D, key: String, v) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter(key, v)


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## n small quads in one mesh. CUSTOM0 holds each one's place in its box (0..1) and a random number of its own; for the
## banks of mist its x is the bank's number instead.
func _swarm(n: int, code: String, numbered := false) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var cu := PackedFloat32Array()
	var ix := PackedInt32Array()
	var side := int(sqrt(float(n)))
	for i in n:
		var c := [rng.randf(), rng.randf(), rng.randf(), rng.randf()]
		if numbered:
			_spots.append(Vector2(i % side + c[0], i / side + c[2]) * FIELD / side)
			c[0] = float(i)
		for q in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(Vector3.ZERO)
			uv.append(q)
			cu.append_array(c)
		for k in [0, 1, 2, 0, 2, 3]:
			ix.append(i * 4 + k)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_CUSTOM0] = cu
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.custom_aabb = AABB(Vector3(-2000, -500, -2000), Vector3(4000, 1000, 4000))   # it follows the camera
	var s := Shader.new()
	s.code = code
	var mat := ShaderMaterial.new()
	mat.shader = s
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


# ---------------- what the weather is ----------------
func _span(key: String) -> float:
	var s: Array = data[key]
	return randf_range(float(s[0]), float(s[1]))


## One kind at once and for good, or clear with "" (tests and pictures).
func force(k: String) -> void:
	kind = k
	strength = 0.0 if k == "" else 1.0
	_left = INF


func _tick(dt: float, night: float) -> void:
	_t += dt
	_left -= dt
	var fade := dt / float(data["fade"])
	if _left > 0.0:
		strength = move_toward(strength, 0.0 if kind == "" else 1.0, fade)
	elif kind == "":
		kind = _next(night)
		_left = _span("spell")
	else:
		strength = move_toward(strength, 0.0, fade)
		if strength <= 0.0:
			kind = ""
			_left = _span("clear")


## Mist is for the night and the early and late hours, seldom for noon.
func _next(night: float) -> String:
	var low := maxf(night, 1.0 - smoothstep(0.2, 0.6, sin((float(main.time_of_day) - 0.25) * TAU)))
	var sum := 0.0
	var odds := {}
	for k in data["kinds"]:
		var c: Array = data["kinds"][k]["chance"]   # [at noon, at dawn, dusk and night]
		odds[k] = lerpf(float(c[0]), float(c[1]), low)
		sum += odds[k]
	var roll := randf() * sum
	for k in odds:
		roll -= odds[k]
		if roll <= 0.0:
			return k
	return "rain"


## 0 in and near the fort, in the crypt and in the player's house; 1 out in the woods.
func reach(x: float, z: float) -> float:
	var wd = main.wd
	if x < wd.HOUSE_X or wd.in_crypt(x, z):
		return 0.0
	var f: Dictionary = wd.d["fort"]
	var tx: float = x / wd.C
	var tz: float = z / wd.C
	var dx := maxf(maxf(float(f["x0"]) - tx, tx - float(f["x1"])), 0.0)
	var dz := maxf(maxf(float(f["y0"]) - tz, tz - float(f["y1"])), 0.0)
	var from: Array = data["fort_fade"]
	return smoothstep(float(from[0]), float(from[1]), Vector2(dx, dz).length())


## Under a roof that is part of the woods (a building you can walk into, the watchtower's lookout) nothing falls.
func roofed() -> bool:
	var P = main.P
	for it in main.wd.interiors:
		if (it["rect"] as Rect2).has_point(Vector2(P.x, P.z)):
			return true
	return P.up and main.wd.tower != null and main.wd.tower.on_deck(P.x, P.z)


# ---------------- what it looks like ----------------
## Called by day_night.gd each frame, after it has set the air for the time of day. Gives back the sky's two colours.
## outside is false in the crypt and in the player's house, which set their own air.
func air(sky, dt: float, top: Color, hor: Color, dayf: float, outside: bool) -> Array:
	var env: Environment = sky.env
	var playing: bool = main != null and main.get("started") == true and main.P != null
	if playing:
		_tick(dt, 1.0 - dayf)
	here = reach(main.P.x, main.P.z) if playing and outside else 0.0
	var k := strength * here
	var falls := k > 0.0 and not roofed()
	rain.visible = falls and kind == "rain"
	leaves.visible = falls and kind == "wind"
	mist.visible = falls and kind == "mist"
	_bend(k)
	env.fog_height_density = 0.0
	if k <= 0.0:
		return [top, hor]
	var w: Dictionary = data["kinds"][kind]
	var o := float(w["overcast"])
	var dim := lerpf(0.28, 1.0, dayf)
	var tint := Color(str(w["tint"])) * dim
	tint.a = 1.0
	hor = hor.lerp(tint, clampf(0.35 + o * 0.6, 0.0, 1.0) * k)
	top = top.lerp(tint.darkened(0.12), o * k)
	sky.sun.light_energy *= 1.0 - 0.8 * o * k
	sky.sun.light_color = sky.sun.light_color.lerp(Color(0.86, 0.9, 1.0), o * k)
	env.ambient_light_energy *= 1.0 + 0.55 * o * k
	env.fog_light_color = hor
	env.fog_density *= lerpf(1.0, float(w["fog"]), k)
	env.fog_height = main.wd.floor_y(main.P.x, main.P.z) + 1.6
	env.fog_height_density = float(w["low_fog"]) * k
	var on: MeshInstance3D = {"rain": rain, "wind": leaves, "mist": mist}[kind]
	_give(on, "amount", k)
	if kind != "wind":   # the sun lights the leaves, these two make do with this
		_give(on, "light", dim)
	if mist.visible:
		_drift()
	return [top, hor]


## How much of the sun's disc and glare is left.
func sun_disc() -> float:
	var k := strength * here
	return 1.0 if k <= 0.0 else 1.0 - float(data["kinds"][kind]["overcast"]) * k


## The trees bend further in the wind.
func _bend(k: float) -> void:
	var want := lerpf(1.0, float(data["kinds"][kind]["sway"]), k) if k > 0.0 else 1.0
	if want == _bent or main.get("wb") == null or main.wb.foliage_mat == null:
		return
	if _sway < 0.0:
		_sway = float(main.wb.foliage_mat.get_shader_parameter("sway"))
	_bent = want
	main.wb.foliage_mat.set_shader_parameter("sway", _sway * want)


## Moves the banks of mist along. A bank that leaves the square on one side comes in on the other, where it can't be
## seen yet. The ground under them is looked up for six banks a frame, and at once for one that has just come round.
func _drift() -> void:
	var cam: Vector3 = main.cam.global_position
	var half := FIELD * 0.5
	for i in BANKS:
		var b: Vector2 = _spots[i]
		var x := cam.x + fposmod(b.x + _t * 0.35 - cam.x, FIELD) - half
		var z := cam.z + fposmod(b.y + _t * 0.2 - cam.z, FIELD) - half
		var y := _at[i].y
		if i % 6 == _turn or absf(x - _at[i].x) > half or absf(z - _at[i].z) > half:
			y = main.wd.floor_y(x, z) + 1.5
		_at[i] = Vector4(x, y, z, 0.0)
	_turn = (_turn + 1) % 6
	_give(mist, "at", _at)
