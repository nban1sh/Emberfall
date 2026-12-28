extends RefCounted
## Sky, sun, moon, fog and ambient light through a full day.
## Time of day t runs 0..1: 0 is midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset.

const Weather = preload("res://scripts/weather.gd")

const SKY_SHADER := """
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.36, 0.6, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.82, 0.9);
uniform vec3 ground_color : source_color = vec3(0.25, 0.28, 0.22);
uniform vec3 disc_color : source_color = vec3(1.0, 0.92, 0.75);
uniform float star_strength = 0.0;
float hash13(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
void sky() {
	float y = EYEDIR.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(y, 0.0, 1.0), 0.6));
	col = mix(col, ground_color, smoothstep(0.0, -0.2, y));
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		col += disc_color * pow(d, 900.0) * 6.0;
		col += disc_color * pow(d, 10.0) * 0.18 * LIGHT0_ENERGY;
	}
	if (star_strength > 0.0 && y > 0.0) {
		vec3 cell = floor(EYEDIR * 260.0);
		float s = step(0.9975, hash13(cell));
		col += vec3(s) * star_strength * smoothstep(0.0, 0.3, y);
	}
	COLOR = col;
}
"""

var weather               # mist, rain and wind in the woods (weather.gd)
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var night := 0.0
var under := 0.0          # 1 inside the barrow: no sun, cold torch-lit dark
var indoors := {}         # in the player's house: {"color", "energy", "sun"} for its air (house.gd)
var _acc := 10.0

var day_top := Color(0.33, 0.57, 0.85)
var day_hor := Color(0.74, 0.84, 0.92)
var dusk_hor := Color(0.98, 0.62, 0.38)
var night_top := Color(0.04, 0.06, 0.14)
var night_hor := Color(0.12, 0.15, 0.27)


## Lighting values from data/lighting.json (update 11). Missing keys keep the old built-in values.
var cfg := {}


func _c(sec: String, key: String, def):
	var d: Dictionary = cfg.get(sec, {})
	if not d.has(key):
		return def
	var v = d[key]
	if def is Color:
		return Color(str(v))
	return float(v)


func setup(parent: Node3D) -> void:
	if FileAccess.file_exists("res://data/lighting.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://data/lighting.json"))
		if j is Dictionary:
			cfg = j
	var sh := Shader.new()
	sh.code = SKY_SHADER
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = sh
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.8)
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_density = 0.009
	env.fog_sky_affect = 0.2
	env.fog_aerial_perspective = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	# Cap how bright a pixel can be when it feeds the glow, so one hot specular spot can't
	# bloom into a big white flare (seen in the woods on High).
	env.glow_hdr_threshold = 1.1
	env.glow_hdr_luminance_cap = 2.0
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.5
	env.adjustment_enabled = true
	env.adjustment_saturation = _c("grade", "saturation", 1.18)
	env.adjustment_contrast = _c("grade", "contrast", 1.06)
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	# Tall trees stand further toward the sun than the default 20 m allows for, which cut the shade off
	# in a bright strip along the bottom of the screen.
	sun.directional_shadow_pancake_size = 80.0
	sun.shadow_bias = 0.05
	sun.shadow_blur = _c("sun_shadow", "blur", 2.0)
	sun.shadow_opacity = _c("sun_shadow", "opacity", 0.85)
	# Soft shadow edges that widen with distance from the caster (Forward+ only; ignored elsewhere).
	sun.light_angular_distance = _c("sun_shadow", "angular_distance", 0.0)
	parent.add_child(sun)
	weather = Weather.new()
	weather.main = parent
	parent.add_child(weather)


func update(t: float, dt: float, force: bool) -> void:
	var e := sin((t - 0.25) * TAU)          # -1 midnight .. 1 noon
	var dayf := smoothstep(-0.1, 0.18, e)
	night = 1.0 - dayf
	var dusk := clampf(1.0 - absf(e) / 0.3, 0.0, 1.0)
	# The sun moves in small steps and rests between them. A shadow map redrawn from a new angle every
	# frame puts its edges on different pixels each time, and every shadow in town shimmered.
	var turns := maxf(360.0 / maxf(_c("sun_shadow", "step_degrees", 1.0), 0.01), 1.0)
	var ts := roundf(t * turns) / turns
	var es := sin((ts - 0.25) * TAU)
	var az := ts * TAU + 0.6
	var dir: Vector3
	var col: Color
	var energy: float
	if e > -0.04:
		var el := maxf(asin(clampf(es, -1.0, 1.0)) * 0.85, 0.06)
		dir = Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
		col = _c("day", "sun_color", Color(1.0, 0.9, 0.74)).lerp(_c("dusk", "sun_color", Color(1.0, 0.58, 0.32)), dusk * 0.8)
		energy = _c("day", "sun_energy", 1.35) * smoothstep(-0.04, 0.12, e)
	else:
		var elm := maxf(asin(clampf(-es, -1.0, 1.0)) * 0.8, 0.08)
		dir = Vector3(cos(az + PI) * cos(elm), sin(elm), sin(az + PI) * cos(elm))
		col = Color(0.62, 0.72, 1.0)
		energy = 0.6 * smoothstep(0.04, 0.3, -e)
	sun.transform = Transform3D(Basis(), Vector3.ZERO).looking_at(-dir, Vector3.UP)
	sun.light_color = col
	sun.light_energy = energy

	var top := night_top.lerp(day_top, dayf)
	var hor := night_hor.lerp(day_hor, dayf).lerp(dusk_hor, dusk * 0.55)
	# Night stays readable, like a moonlit WoW zone: bluish ambient, a bright moon and
	# a little more exposure, so faces and walls never fall to black.
	env.ambient_light_color = _c("night", "ambient_color", Color(0.42, 0.5, 0.72)).lerp(_c("day", "ambient_color", Color(0.62, 0.7, 0.85)), dayf)
	env.ambient_light_energy = lerpf(_c("night", "ambient_energy", 1.05), _c("day", "ambient_energy", 1.0), dayf)
	env.tonemap_exposure = lerpf(_c("night", "exposure", 1.3), _c("day", "exposure", 0.95), dayf)
	env.fog_light_color = hor
	env.fog_aerial_perspective = _c("fog", "aerial_perspective", 0.35) * (1.0 - under)
	# Clear days, thicker air at night: the graphics preset's fog (env meta "fog_base") times a
	# day/night share. Inside the crypt crypt.gd sets the fog itself, so it is left alone there.
	if under <= 0.0 and env.has_meta("fog_base"):
		env.fog_density = float(env.get_meta("fog_base")) * lerpf(_c("fog", "night_scale", 1.0), _c("fog", "day_scale", 1.0), dayf)
	if under > 0.0:
		sun.light_energy = energy * (1.0 - under)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.5, 0.5, 0.58), under)
		env.ambient_light_energy = lerpf(env.ambient_light_energy, 0.95, under)
		env.fog_light_color = hor.lerp(Color(0.04, 0.04, 0.05), under)
	if not indoors.is_empty():
		sun.light_energy = energy * float(indoors["sun"])
		env.ambient_light_color = indoors["color"]
		env.ambient_light_energy = float(indoors["energy"]) * lerpf(0.8, 1.0, dayf)
		env.tonemap_exposure = 1.0
		env.fog_density = 0.0
	var air: Array = weather.air(self, dt, top, hor, dayf, under <= 0.0 and indoors.is_empty())
	top = air[0]
	hor = air[1]
	_acc += dt
	if force or _acc > 0.5:
		_acc = 0.0
		sky_mat.set_shader_parameter("top_color", top)
		sky_mat.set_shader_parameter("horizon_color", hor)
		sky_mat.set_shader_parameter("ground_color", hor.darkened(0.55))
		sky_mat.set_shader_parameter("star_strength", clampf(night * 1.4 - 0.3, 0.0, 1.0))
		sky_mat.set_shader_parameter("disc_color", (Color(1.0, 0.9, 0.7) if e > -0.04 else Color(0.85, 0.9, 1.0)) * weather.sun_disc())
