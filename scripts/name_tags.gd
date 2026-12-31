extends RefCounted
## The names over creatures, townspeople and adventurers. From NEAR metres inward a name keeps its size on
## the screen instead of growing, right by the camera it fades away, and names that would cover each other are
## stacked, the nearest one lowest. The stack holds still: names only change places once one is clearly nearer,
## and slide to a new height instead of jumping. The speech and the quest mark over someone's head keep to their name.

const NEAR := 9.0            # metres from the camera at which a name is as big as it gets
const FADE := [1.1, 2.4]     # gone at the first distance, whole from the second
const SWAP := 0.8            # how much nearer someone has to be to go below a name that was under theirs
const CLEAR := 0.35          # share of a name's height that has to come free under it before it moves down again
const SLIDE := 9.0           # how fast a name moves to its new height

static var _order: Array = []    # instance ids of the last frame's names, the lowest first


static func place(main) -> void:
	var cam: Camera3D = main.get_viewport().get_camera_3d()
	if cam == null:
		return
	var shown: Array = []
	for e in main.awake_ents():   # a sleeper is over 100 m off, and its name stays as it was
		var l: Label3D = e.label
		if l == null or e.dead or not l.is_visible_in_tree():
			continue
		if not l.has_meta("base_y"):
			l.set_meta("base_y", l.position.y)
		# from where the name belongs, not from where it is stacked, or its place would change its own size and turn
		var w := l.global_position - (e.m["root"] as Node3D).global_transform.basis.y * (l.position.y - float(l.get_meta("base_y")))
		if not cam.is_position_behind(w):
			shown.append([cam.global_position.distance_to(w), e])
	shown = _in_order(shown)
	var taken: Array = []
	var share := 1.0 - exp(-SLIDE * main.get_process_delta_time())
	var before := {}
	for id in _order:
		before[id] = true
	_order.clear()
	for it in shown:
		var id: int = it[1].get_instance_id()
		_put(cam, it[1], it[0], taken, share if before.has(id) else 1.0)
		_order.append(id)


## The names from the nearest to the farthest, but in last frame's order where two are about as near.
static func _in_order(shown: Array) -> Array:
	var rank := {}
	for i in _order.size():
		rank[_order[i]] = i
	shown.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array = []
	for it in shown:
		var at := out.size()
		var mine: int = rank.get(it[1].get_instance_id(), -1)
		while mine >= 0 and at > 0 and it[0] - out[at - 1][0] < SWAP and mine < int(rank.get(out[at - 1][1].get_instance_id(), -1)):
			at -= 1
		out.insert(at, it)
	return out


static func _put(cam: Camera3D, e, away: float, taken: Array, share: float) -> void:
	var l: Label3D = e.label
	var base: float = l.get_meta("base_y")
	var root: Node3D = e.m["root"]
	var sc: float = maxf(root.global_transform.basis.get_scale().y, 0.01)
	var k := size_at(away)
	var a := smoothstep(FADE[0], FADE[1], away)
	l.scale = Vector3.ONE * k
	l.modulate.a = a
	l.outline_modulate.a = 0.85 * a
	var stood: float = l.get_meta("lift", 0.0)      # how far up the stack it was drawn last
	var held: float = l.get_meta("lift_to", 0.0)
	l.position.y = base
	var lines := l.text.split("\n")
	var longest := 0
	for part in lines:
		longest = maxi(longest, part.length())
	var one: float = l.font_size * l.pixel_size * sc * k      # the height of a line, in metres
	var size_w := Vector2(longest * one * 0.55, lines.size() * one * 1.15)
	for _i in 6:
		var r := _box(cam, l.global_position, size_w)
		# a name that stands higher comes down only when there is room to spare
		var room := r.grow(r.size.y * CLEAR) if l.position.y - base < held - 0.01 else r
		if not taken.any(func(o): return room.intersects(o)):
			if a > 0.1:
				# the quest mark over a name keeps its place as well
				taken.append(r.grow_side(SIDE_TOP, r.size.y * 0.9) if e.mark != null and e.mark.visible else r)
			break
		l.position.y += size_w.y / sc
	var lift := l.position.y - base
	l.set_meta("lift_to", lift)
	lift = lerpf(stood, lift, share)
	l.set_meta("lift", lift)
	l.position.y = base + lift
	for over in [e.bubble, e.mark]:
		if over == null:
			continue
		if not over.has_meta("over_name"):
			over.set_meta("over_name", over.position.y - base)
		over.scale = Vector3.ONE * k
		over.position.y = l.position.y + float(over.get_meta("over_name")) * k


## The same for the name of a thing, such as a waystone: it doesn't grow over everything as the camera passes it.
static func steady(l: Label3D) -> void:
	var cam := l.get_viewport().get_camera_3d() if l.is_inside_tree() else null
	if cam == null:
		return
	var away := cam.global_position.distance_to(l.global_position)
	var a := smoothstep(FADE[0], FADE[1], away)
	l.scale = Vector3.ONE * size_at(away)
	l.modulate.a = a
	l.outline_modulate.a = a


## How big a name is drawn at this distance, as a share of its full size.
static func size_at(away: float) -> float:
	return clampf(away / NEAR, 0.05, 1.0)


## Where on the screen something of this size (metres) at w is drawn.
static func _box(cam: Camera3D, w: Vector3, size_w: Vector2) -> Rect2:
	var c := cam.unproject_position(w)
	var up := cam.unproject_position(w + Vector3(0, size_w.y, 0))
	var s := size_w * maxf(absf(c.y - up.y) / maxf(size_w.y, 0.001), 0.001)
	return Rect2(c - s * 0.5, s)
