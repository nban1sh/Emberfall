## Morcant's throne room on floor 3: the dais and throne, two rows of columns with their banners, stone
## guards, fire bowls, chandeliers and a carpet, and the forecourt outside its door (the door is in boss_doors.gd). The models are assets/crypt/decor/throne_room.glb
## (art-src/throne-room/build_throne_room.py). Everything is placed from the throne's tile (barrow.json
## "throne"), so the room can be moved by moving that.
extends RefCounted

const FILE := "res://assets/crypt/decor/throne_room.glb"
const TOP := 1.26                  # the dais's height, metres
const DAIS := [3, -1, 2]           # tiles either side, first and last row: too steep for anyone but a king
const COLUMNS := [[-6, 5], [6, 5], [-6, 10], [6, 10], [-6, 15], [6, 15],       # tiles from the throne
	[-5, 27], [5, 27], [-5, 31], [5, 31]]     # and in the forecourt
const BOWLS := [[-3, 3], [3, 3]]
const GUARDS := [[-4, 1, 0.0], [4, 1, 0.0], [-4, 19, 90.0], [4, 19, -90.0], [-4, 24, 0.0], [4, 24, 0.0]]    # and which way they face
const CHANDELIERS := [7.5, 12.5]   # rows down the hall
const FIRE := Color("#ff9040")


## The crypt tiles nobody can walk on.
static func blocked(throne: Array) -> Array:
	var out: Array = []
	var at := Vector2i(int(throne[0]), int(throne[1]))
	for y in range(int(DAIS[1]), int(DAIS[2]) + 1):
		for x in range(-int(DAIS[0]), int(DAIS[0]) + 1):
			out.append(at + Vector2i(x, y))
	for q in COLUMNS + BOWLS + GUARDS:
		out.append(at + Vector2i(int(q[0]), int(q[1])))
	return out


## What litter must keep clear of, for crypt_decor.gd: [tile, metres].
static func clear(throne: Array) -> Array:
	var out: Array = [[throne, 8.0]]
	for q in COLUMNS + BOWLS + GUARDS:
		out.append([[float(throne[0]) + float(q[0]), float(throne[1]) + float(q[1])], 1.6])
	for i in 10:                   # the carpet
		out.append([[float(throne[0]), float(throne[1]) + 3.0 + i * 1.9], 2.2])
	for i in 7:                    # the forecourt's carpet
		out.append([[float(throne[0]), float(throne[1]) + 24.5 + i * 1.2], 2.2])
	return out


static func build(cb) -> void:
	var throne: Array = cb.wd.cr["throne"]
	var at := func(x: float, y: float) -> Vector3:
		return cb.wd.ct(float(throne[0]) + x, float(throne[1]) + y)
	var p: Vector3 = at.call(0.0, 0.0)
	_put(cb, "king_dais", p, 0.0, false)
	_put(cb, "king_throne", p + Vector3(0, TOP, -0.6), 0.0)
	_put(cb, "king_carpet_a", p + Vector3(0, 0, 5.0), 0.0, false)
	_put(cb, "king_carpet_b", p + Vector3(0.12, 0, 21.0), 0.0, false)
	_put(cb, "king_carpet_b", at.call(0.05, 27.6), PI, false)
	for g in GUARDS:
		_put(cb, "king_guard", at.call(float(g[0]), float(g[1])), deg_to_rad(float(g[2])))
	for q in COLUMNS:
		var c: Vector3 = at.call(float(q[0]), float(q[1]))
		_put(cb, "king_column", c, 0.0)
		var ry := PI * 0.5 if float(q[0]) < 0.0 else -PI * 0.5      # its torch looks into the hall
		var out := Vector3(sin(ry), 0, cos(ry))
		var h := _put(cb, "king_sconce", c + out * 0.7 + Vector3(0, 2.75, 0), ry, false)
		if h != null:
			_fire(cb, c, h, Vector3(0, 0.26, 0.36), 0.75, c + out * 1.5 + Vector3(0, 3.0, 0), 9.0, 1.5)
	for q in BOWLS:
		var c: Vector3 = at.call(float(q[0]), float(q[1]))
		var h := _put(cb, "king_bowl", c, 0.0)
		if h != null:
			_fire(cb, c, h, Vector3(0, 2.1, 0), 1.7, c + Vector3(0, 3.2, 0.3), 12.0, 2.2)
	for y in CHANDELIERS:
		var c: Vector3 = at.call(0.0, float(y)) + Vector3(0, 6.0, 0)
		var h := _put(cb, "king_chandelier", c, 0.4, false)
		var f := _put(cb, "king_candles", c, 0.4, false)
		if h != null and f != null:
			_light(cb, c, f, c + Vector3(0, -0.6, 0), 15.0, 1.5, Color("#ffb267"))
	# cold light from behind the throne, so the swords and the king stand out against it
	for l in [[Vector3(0, 6.2, 0.9), Color("#8f86ff"), 12.0, 2.6], [Vector3(0, 3.5, 5.0), Color("#7f8cff"), 16.0, 1.4]]:
		var o := OmniLight3D.new()
		o.position = p + l[0]
		o.light_color = l[1]
		o.omni_range = l[2]
		o.light_energy = l[3]
		cb.root.add_child(o)


static func _put(cb, name: String, pos: Vector3, ry: float, shade := true) -> MeshInstance3D:
	var mi: MeshInstance3D = cb.decor.place(name, pos, ry)
	if mi != null and not shade:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _fire(cb, tile: Vector3, on: Node3D, pos: Vector3, size: float, lamp: Vector3, reach: float, energy: float) -> void:
	_light(cb, tile, cb._add_flame(on, pos, size), lamp, reach, energy, FIRE)


## A light that flickers with the crypt's others and goes out with them when a fight calls for the dark.
static func _light(cb, tile: Vector3, flame: Node3D, pos: Vector3, reach: float, energy: float, col: Color) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = reach
	l.light_energy = energy
	l.set_meta("base_energy", energy)
	l.omni_attenuation = 1.2
	l.position = pos
	cb.root.add_child(l)
	cb.wb.crypt_lights.append(l)
	cb.lamps.append({"level": cb.lv, "pos": Vector3(tile.x, cb.y0, tile.z), "flame": flame, "light": l})
