extends Control
## The shine on a slot in the bags whose gear fits the figure that is open (mannequin_ui.gd): a warm, breathing
## frame and a few small stars that come and go. It goes out by itself when lit says no.

const GOLD := Color("#ffd873")
const STARS := [[0.18, 0.2, 0.0], [0.84, 0.3, 0.37], [0.3, 0.84, 0.62], [0.76, 0.78, 0.18]]   # x, y, when

var lit: Callable       # () -> bool
var _t := 0.0


func _init(is_lit: Callable) -> void:
	lit = is_lit
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_dt: float) -> void:
	visible = lit.call()
	if visible:
		_t = Time.get_ticks_msec() / 1000.0   # so that all of them breathe together
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size).grow(-3.0)
	var k := 0.65 + 0.35 * sin(_t * 3.0)
	draw_rect(r.grow(-2.0), Color(GOLD, 0.04 + 0.06 * k))
	for i in 4:
		draw_rect(r.grow(1.5 - i * 1.5), Color(GOLD, k * [0.5, 1.0, 0.7, 0.3][i]), false, 1.5)
	for s in STARS:
		var a := sin(fposmod(_t * 0.55 + float(s[2]), 1.0) * PI)
		a = a * a * a
		var at := Vector2(size.x * float(s[0]), size.y * float(s[1]))
		for d in [Vector2.RIGHT, Vector2.DOWN]:
			var side: Vector2 = d.orthogonal() * 2.0 * a
			var tip: Vector2 = d * 10.0 * a
			if a > 0.08:
				draw_colored_polygon(PackedVector2Array([at - tip, at + side, at + tip, at - side]), Color(1.0, 0.97, 0.82, a))
