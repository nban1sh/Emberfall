extends Control
## Shows that the player's own character was hit: the health lost falls away beside them as a number, and
## a thin bar over their head shows what is left, the piece just lost still pale for a moment. The numbers
## for blows the player deals rise over the enemy (combat.float_text); these fall, and carry a minus, so
## the two are told apart without colour. Only looks. combat.took() tells it about each loss.

const Comfort = preload("res://scripts/comfort.gd")

const LIFE := 1.4           # seconds a number stays
const BAR_STAYS := 3.5      # seconds the bar stays after a loss
const LOW := 0.35           # under this share of health the bar stays up
const BAR := Vector2(96, 8)

var main
var _nums: Array = []       # {"text", "px", "at": where the player stood, "side", "t"}
var _side := 1.0
var _bar_t := 0.0
var _trail := 0.0           # share of health the pale piece still reaches
var _trail_wait := 0.0
var _who                    # whose losses these are; another character starts afresh
var _drawn := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The player just lost a health. tick: a bleed or burn, shown smaller.
func took(a: int, tick: bool = false) -> void:
	var P = main.P
	_follow(P)
	var share := clampf(a / maxf(1.0, P.max_hp), 0.0, 1.0)
	var px := 24 if tick else roundi(lerpf(32.0, 58.0, clampf(share / 0.25, 0.0, 1.0)))
	_side = -_side
	_nums.append({"text": "-" + str(a), "px": px, "side": _side, "t": 0.0})
	if _nums.size() > 8:
		_nums.pop_front()
	_trail = maxf(_trail, clampf((P.hp + a) / maxf(1.0, P.max_hp), 0.0, 1.0))
	_trail_wait = 0.45
	_bar_t = BAR_STAYS


func _follow(P) -> void:
	if P != _who:
		_who = P
		_nums.clear()
		_bar_t = 0.0
		_trail = 0.0


func _process(dt: float) -> void:
	var P = main.P
	if P == null:
		return
	_follow(P)
	for n in _nums:
		n["t"] += dt
	_nums = _nums.filter(func(n): return n["t"] < LIFE)
	_bar_t = maxf(0.0, _bar_t - dt)
	_trail_wait -= dt
	if _trail_wait <= 0.0:
		_trail = move_toward(_trail, share_left(), dt * 0.6)
	var busy: bool = not _nums.is_empty() or bar_shown()
	if busy or _drawn:
		queue_redraw()
	_drawn = busy


func share_left() -> float:
	return clampf(main.P.hp / maxf(1.0, main.P.max_hp), 0.0, 1.0)


func bar_shown() -> bool:
	return main.P != null and not main.P.dead and (_bar_t > 0.0 or share_left() < LOW)


## Where a point so high over the player's feet is on the screen; false if it is behind the camera.
func _on_screen(high: float) -> Array:
	var p := Vector3(main.P.x, main.P.y + high, main.P.z)
	if main.cam == null or main.cam.is_position_behind(p):
		return [false, Vector2.ZERO]
	return [true, get_global_transform_with_canvas().affine_inverse() * main.cam.unproject_position(p)]


func _draw() -> void:
	if main.P == null:
		return
	var col := Comfort.color("hurt")
	var head := _on_screen(1.98)
	if bar_shown() and head[0]:
		var fade := 1.0 if share_left() < LOW else clampf(_bar_t / 0.5, 0.0, 1.0)
		var r := Rect2((head[1] as Vector2) - Vector2(BAR.x * 0.5, BAR.y), BAR)
		draw_rect(r.grow(2), Color(0.05, 0.03, 0.02, 0.85 * fade))
		draw_rect(Rect2(r.position, Vector2(BAR.x * _trail, BAR.y)), Color(0.93, 0.86, 0.72, fade))
		draw_rect(Rect2(r.position, Vector2(BAR.x * share_left(), BAR.y)), Color(col.darkened(0.2), fade))
	var chest := _on_screen(1.25)
	if not chest[0]:
		return
	var f: Font = main.hud.serif
	for n in _nums:
		var t: float = n["t"]
		var k := t / LIFE
		var side: float = n["side"]
		# out to one side and down, the other way from the numbers over enemies
		var at: Vector2 = (chest[1] as Vector2) + Vector2(side * (62.0 + 26.0 * k), -18.0 + 70.0 * k * k)
		var px: int = n["px"]
		if t < 0.12:   # lands a little large
			px = roundi(px * lerpf(1.35, 1.0, t / 0.12))
		var w := f.get_string_size(n["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		at.x -= w * 0.5
		var a := 1.0 - clampf((k - 0.65) / 0.35, 0.0, 1.0)
		draw_string_outline(f, at, n["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, px, 9, Color(0.04, 0.0, 0.0, 0.92 * a))
		draw_string(f, at, n["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(col, a))
