extends RefCounted
## The names over creatures, townspeople and adventurers. From NEAR metres inward a name keeps its size on
## the screen instead of growing, right by the camera it fades away, and names that would cover each other are
## stacked, the nearest one lowest. The speech and the quest mark over someone's head keep to their name.

const NEAR := 9.0            # metres from the camera at which a name is as big as it gets
const FADE := [1.1, 2.4]     # gone at the first distance, whole from the second


static func place(main) -> void:
	var cam: Camera3D = main.get_viewport().get_camera_3d()
	if cam == null:
		return
	var shown: Array = []
	for e in main.ents:
		var l: Label3D = e.label
		if l == null or e.dead or not l.is_visible_in_tree():
			continue
		if not l.has_meta("base_y"):
			l.set_meta("base_y", l.position.y)
		var w := l.global_position
		if not cam.is_position_behind(w):
			shown.append([cam.global_position.distance_to(w), e])
	shown.sort_custom(func(a, b): return a[0] < b[0])
	var taken: Array = []
	for it in shown:
		_put(cam, it[1], it[0], taken)


static func _put(cam: Camera3D, e, away: float, taken: Array) -> void:
	var l: Label3D = e.label
	var base: float = l.get_meta("base_y")
	var root: Node3D = e.m["root"]
	var sc: float = maxf(root.global_transform.basis.get_scale().y, 0.01)
	var k := size_at(away)
	var a := smoothstep(FADE[0], FADE[1], away)
	l.scale = Vector3.ONE * k
	l.modulate.a = a
	l.outline_modulate.a = 0.85 * a
	l.position.y = base
	var lines := l.text.split("\n")
	var longest := 0
	for part in lines:
		longest = maxi(longest, part.length())
	var one: float = l.font_size * l.pixel_size * sc * k      # the height of a line, in metres
	var size_w := Vector2(longest * one * 0.55, lines.size() * one * 1.15)
	for _i in 6:
		var r := _box(cam, l.global_position, size_w)
		if not taken.any(func(o): return r.intersects(o)):
			if a > 0.1:
				# the quest mark over a name keeps its place as well
				taken.append(r.grow_side(SIDE_TOP, r.size.y * 0.9) if e.mark != null and e.mark.visible else r)
			break
		l.position.y += size_w.y / sc
	for over in [e.bubble, e.mark]:
		if over == null:
			continue
		if not over.has_meta("over_name"):
			over.set_meta("over_name", over.position.y - base)
		over.scale = Vector3.ONE * k
		over.position.y = l.position.y + float(over.get_meta("over_name")) * k


## How big a name is drawn at this distance, as a share of its full size.
static func size_at(away: float) -> float:
	return clampf(away / NEAR, 0.05, 1.0)


## Where on the screen something of this size (metres) at w is drawn.
static func _box(cam: Camera3D, w: Vector3, size_w: Vector2) -> Rect2:
	var c := cam.unproject_position(w)
	var up := cam.unproject_position(w + Vector3(0, size_w.y, 0))
	var s := size_w * maxf(absf(c.y - up.y) / maxf(size_w.y, 0.001), 0.001)
	return Rect2(c - s * 0.5, s)
