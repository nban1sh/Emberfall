extends Control
## The picture behind the title screen: the crypt's door at dusk, with embers rising from it, and the
## game's name. The first scene (boot.gd) shows it too, while the game loads, so this uses nothing else
## of the game and does without a file that can't be loaded.

const DIR := "res://assets/ui/title/"
const PICTURE := Vector2(1920, 1080)
const DOOR := Vector2(960, 560)      # the middle of the doorway in the picture
const NAME_SHADER := "shader_type canvas_item;
varying float y;
void vertex() { y = VERTEX.y; }
void fragment() {
	float t = clamp((y - 45.0) / 95.0, 0.0, 1.0);
	vec3 c = mix(vec3(1.0, 0.93, 0.74), vec3(0.96, 0.68, 0.26), smoothstep(0.0, 0.55, t));
	c = mix(c, vec3(0.80, 0.24, 0.05), smoothstep(0.5, 1.0, t));
	COLOR = vec4(c, texture(TEXTURE, UV).a * COLOR.a);
}"

var game_name := "Chained Embers"
var _glow: TextureRect
var _embers: CPUParticles2D
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var back := ColorRect.new()
	back.color = Color("#120d14")
	_fill(back)
	var pic := TextureRect.new()
	pic.texture = _load("backdrop.jpg")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_fill(pic)

	var soft := GradientTexture2D.new()   # a soft round spot, for the glow and for each ember
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow = TextureRect.new()
	_glow.texture = soft
	_glow.material = add
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow)
	_embers = CPUParticles2D.new()
	_embers.texture = soft
	_embers.material = add
	_embers.amount = 90
	_embers.lifetime = 9.0
	_embers.preprocess = 9.0
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.direction = Vector2(0, -1)
	_embers.spread = 40.0
	_embers.gravity = Vector2(6, -9)
	_embers.initial_velocity_min = 15.0
	_embers.initial_velocity_max = 70.0
	_embers.tangential_accel_min = -9.0
	_embers.tangential_accel_max = 9.0
	_embers.scale_amount_min = 0.05
	_embers.scale_amount_max = 0.17
	_embers.color_ramp = Gradient.new()
	_embers.color_ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	_embers.color_ramp.colors = PackedColorArray([Color(1, 0.7, 0.3, 0), Color(1, 0.72, 0.32, 1), Color(1, 0.38, 0.1, 0.8), Color(0.7, 0.1, 0.02, 0)])
	add_child(_embers)

	# Twice the same words: a dark rim and an ember glow behind, the gold in front.
	var font: Font = _load("cinzel_extrabold.ttf")
	for front in [false, true]:
		var l := Label.new()
		l.text = game_name
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 48
		var ls := LabelSettings.new()
		if font != null:
			ls.font = font
		ls.font_size = 128
		if front:
			var m := ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = NAME_SHADER
			l.material = m
		else:
			ls.font_color = Color("#1a0c08")
			ls.outline_size = 16
			ls.outline_color = Color("#1a0c08")
			ls.shadow_size = 44
			ls.shadow_offset = Vector2.ZERO
			ls.shadow_color = Color(0.95, 0.32, 0.06, 0.16)
		l.label_settings = ls
		add_child(l)
	resized.connect(_fit)
	_fit()


func _fill(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)


func _load(file: String) -> Resource:
	return load(DIR + file) if ResourceLoader.exists(DIR + file) else null


## Keeps the glow and the embers on the doorway, whatever the shape of the window.
func _fit() -> void:
	var k := maxf(size.x / PICTURE.x, size.y / PICTURE.y)
	var door := size * 0.5 + (DOOR - PICTURE * 0.5) * k
	_glow.size = Vector2(900, 760) * k
	_glow.position = door - _glow.size * 0.5
	_embers.position = door + Vector2(0, 170) * k
	_embers.emission_rect_extents = Vector2(420, 90) * k


func _process(dt: float) -> void:
	_t += dt
	var f := 0.5 + 0.22 * sin(_t * 1.7) + 0.12 * sin(_t * 4.3 + 1.0) + 0.06 * sin(_t * 9.1)
	_glow.modulate = Color(1.0, 0.36, 0.09, 0.08 + 0.10 * f)
