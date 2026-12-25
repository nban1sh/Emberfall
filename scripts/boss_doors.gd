## The great arches over the ways into the boss rooms (Nick, Dec 25: a small hallway is no way in to a major
## boss). An arena in barrow.json with a "door" has one: the name of its model in throne_room.glb
## (art-src/throne-room/build_throne_room.py). It stands on the wall's outer face, below the gate, with a torch on
## either pier; Morcant's has his banners instead, and a second arch on the inside. art-src/crypt-routes/reroute.py writes
## "door" and digs the ground in front of it.
extends RefCounted

const ThroneRoom := preload("res://scripts/throne_room.gd")
const KING := "king_door"
const PIER := 5.6                  # metres from the middle to the middle of a pier


## Rows of the wall's outer and inner faces, from the gate's row. Morcant's wall is three tiles thick.
static func _faces(a: Dictionary) -> Array:
	return [2.5, -0.5] if a["door"] == KING else [0.5]


static func _middle(a: Dictionary) -> Array:
	return a["gate"][a["gate"].size() / 2]


## The crypt tiles its piers stand on.
static func blocked(arenas: Array) -> Array:
	var out: Array = []
	for a in arenas:
		if not a.has("door"):
			continue
		var g := _middle(a)
		for face: float in _faces(a):
			for s in [-3, 3]:
				out.append(Vector2i(int(g[0]) + s, int(g[1]) + int(face + signf(face) * 0.5)))
	return out


## What litter must keep clear of, for crypt_decor.gd: [tile, metres].
static func clear(arenas: Array) -> Array:
	var out: Array = []
	for a in arenas:
		if not a.has("door"):
			continue
		var g := _middle(a)
		for face: float in _faces(a):
			for x in [-2.7, 0.0, 2.7]:
				out.append([[float(g[0]) + x, float(g[1]) + face], 2.4])
	return out


static func build(cb) -> void:
	for a in cb.wd.cr.get("arenas", []):
		if int(a["level"]) != cb.lv or not a.has("door"):
			continue
		var g := _middle(a)
		for face: float in _faces(a):
			cb.decor.place(str(a["door"]), cb.wd.ct(float(g[0]), float(g[1]) + face), 0.0 if face > 0.0 else PI)
		if a["door"] == KING:
			continue
		for s: float in [-1.0, 1.0]:
			var at: Vector3 = cb.wd.ct(float(g[0]), float(g[1]) + 0.5) + Vector3(s * PIER, 0, 0.72)
			var h: MeshInstance3D = cb.decor.place("king_sconce", at + Vector3(0, 2.0, 0), 0.0)
			if h != null:
				h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ThroneRoom._fire(cb, at, h, Vector3(0, 0.26, 0.36), 0.75, at + Vector3(0, 2.4, 0.9), 9.0, 1.5)
