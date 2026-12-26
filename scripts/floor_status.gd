extends Control
## Under the small map while the player is in the crypt: a flame for each of the floor's braziers, how many
## burn, and how much stronger the floor's boss is right now. Everything comes from crypt.gd (brazier_ids,
## cold_braziers, boss_mult), which is also what the fight itself uses.

const TALL := 42.0
const LIT := Color("#ff9a3a")
const COLD := Color("#4a4038")
const HARD := Color("#ff9a5a")
const FAIR := Color("#9fe08a")

var hud
var floor_n := 0
var total := 0
var lit := 0
var more := 0            # percent the boss is stronger by
var beaten := false
var has_boss := false
var _glow := 0.0         # 1 when a brazier has just been lit, fading to 0


func _init(hud_ref) -> void:
	hud = hud_ref
	custom_minimum_size = Vector2(176, TALL)
	mouse_filter = Control.MOUSE_FILTER_PASS   # for the tooltip
	visible = false


func _process(dt: float) -> void:
	if _glow > 0.0:
		_glow = maxf(0.0, _glow - dt / 1.2)
		queue_redraw()


## main.gd's ten times a second, with the small map (hud.refresh_minimap).
func refresh() -> void:
	var was := [floor_n, total, lit, more, beaten]
	var cr = hud.main.crypt
	floor_n = hud._floor()
	visible = floor_n > 0
	if not visible:
		return
	total = cr.brazier_ids(floor_n).size()
	lit = total - cr.cold_braziers(floor_n)
	more = roundi((cr.boss_mult(floor_n) - 1.0) * 100.0)
	has_boss = cr.boss_of(floor_n) != ""
	beaten = cr.boss_beaten(floor_n)
	if was == [floor_n, total, lit, more, beaten]:
		return
	if was[0] == floor_n and lit > int(was[2]):
		_glow = 1.0
	var why: String = cr.boss_text(floor_n)
	tooltip_text = "Braziers lit on this floor: %d of %d" % [lit, total]
	if beaten:
		tooltip_text += "\nYou have beaten this floor's boss."
	elif why != "":
		tooltip_text += "\n" + why
	elif has_boss:
		tooltip_text += "\nAll are lit, so the boss gets no extra strength."
	queue_redraw()


## The second line: [words, colour].
func boss_line() -> Array:
	if not has_boss:
		return ["", FAIR]
	if beaten:
		return ["Boss beaten", FAIR]
	return ["Boss +%d%% stronger" % more, HARD] if more > 0 else ["Boss: no extra strength", FAIR]


func _draw() -> void:
	var f: Font = ThemeDB.fallback_font
	for i in total:
		_flame(Vector2(11.0 + i * 19.0, 11.0), i < lit)
	draw_string(f, Vector2(0, 17), "%d/%d lit" % [lit, total], HORIZONTAL_ALIGNMENT_RIGHT, size.x - 2.0, 15, hud.INK.lerp(Color.WHITE, _glow))
	var b := boss_line()
	draw_string(f, Vector2(2, 37), b[0], HORIZONTAL_ALIGNMENT_LEFT, size.x - 4.0, 15, (b[1] as Color).lerp(Color.WHITE, _glow * 0.7))


func _flame(at: Vector2, on: bool) -> void:
	var pts := PackedVector2Array()
	for p in [[0, -9], [3, -4], [5.5, 1], [5, 5], [2.5, 8], [-2.5, 8], [-5, 5], [-5.5, 1], [-3.5, -2], [-2, -4]]:
		pts.append(at + Vector2(p[0], p[1]))
	if on:
		if _glow > 0.0:
			draw_circle(at, 10.0, Color(1.0, 0.7, 0.3, 0.35 * _glow))
		draw_colored_polygon(pts, LIT.lerp(Color.WHITE, _glow * 0.6))
		draw_circle(at + Vector2(0, 3.5), 2.8, Color("#ffe6a0"))
	else:
		draw_colored_polygon(pts, Color("#1c1713"))
	pts.append(pts[0])
	draw_polyline(pts, Color("#ffcf80") if on else COLD.lightened(0.25), 1.2, true)
