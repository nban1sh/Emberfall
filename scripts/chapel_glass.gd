extends Node
## Turns the chapel's windows with the hour: by day the sun colours the room, by night its candles light the glass
## from inside. chapel_builder.gd makes it and hands it the three materials.

var inner: ShaderMaterial     # the panes as seen from the room
var outer: ShaderMaterial     # and from the courtyard
var beams: ShaderMaterial     # the light on the floor
var _main: Node
var _wait := 0.0


func _ready() -> void:
	_main = get_parent()
	while _main != null and not ("sky" in _main):
		_main = _main.get_parent()
	set_night(0.0)


func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0 or _main == null or _main.sky == null:
		return
	_wait = 0.25
	set_night(_main.sky.night)


func set_night(n: float) -> void:
	inner.set_shader_parameter("glow", lerpf(0.95, 0.22, n))
	outer.set_shader_parameter("glow", lerpf(0.22, 1.1, n))
	beams.set_shader_parameter("glow", 1.0 - n)
