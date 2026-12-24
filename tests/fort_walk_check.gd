extends "res://tests/collision_audit.gd"
## Walking about Fort Aldmere (collision_audit.gd leaves the fort out):
##   godot --headless --path . --script res://tests/fort_walk_check.gd
## 1. The way into every building is clear: from 3 m outside each door to 1.2 m inside, nothing is
##    drawn at body height, nothing blocks and nobody stands.
## 2. What stands in the fort (props, fences, horses, furniture) can't be walked through.
## 3. The stable's stalls can be jumped into and out of, so nobody is shut in.

const OUT := 3.0
const IN := 1.2
const DOORS_ELSEWHERE := 6.0
var strips: Array = []  # {"kind", "at": door middle, "out": direction outwards}
var bad := 0


func _outdoor(x: float, z: float) -> bool:
	return wd.poly_dist(Vector2(x, z) / wd.C - Vector2(0.5, 0.5), wd.fort_yard) < 0.0 \
			or strips.any(func(s): return Vector2(x, z).distance_to(s["at"]) < DOORS_ELSEWHERE)


func _audit() -> void:
	wd = m.wd
	gw = int(wd.W * wd.C / RES)
	gh = int(wd.H * wd.C / RES)
	vis.resize(gw * gh)
	vis.fill(0)
	for r in wd.interiors:
		var d: Dictionary = r["door"]
		var out: Vector2 = {"e": Vector2(1, 0), "w": Vector2(-1, 0), "n": Vector2(0, -1)}.get(d["side"], Vector2(0, 1))
		strips.append({"kind": r["kind"], "at": Vector2(float(d["x"]), float(d["z"])), "out": out})
	_check(strips.size() >= 5, "Only %d buildings with a door were found." % strips.size())
	var stack: Array = [m.world_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n in m.wb.stalled:
			_check(not wd.walkable(n.global_position.x, n.global_position.z, 0.01), "A stable horse can be walked through.")
			continue
		stack.append_array(n.get_children())
		if not n is MeshInstance3D or n.mesh == null or n.get_parent() is Skeleton3D:
			continue
		# (furniture is hidden until the player is near, so hidden pieces count too; shadow-only ones don't)
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var ab: AABB = n.global_transform * n.mesh.get_aabb()
		if ab.size.x > 60.0 or ab.size.z > 60.0 or not _near(ab):
			continue
		_paint(n.mesh.get_faces(), n.global_transform, String(n.name))
	for s in strips:
		_strip(s)
	_through()
	_stalls()
	if bad == 0:
		print("[walk] all %d doorways are clear, and everything in the fort blocks" % strips.size())
	quit(0 if bad == 0 else 1)


func _near(ab: AABB) -> bool:
	var foot := Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z)
	return foot.intersects(Rect2(wd.F0 * wd.C, wd.G0 * wd.C, (wd.F1 - wd.F0) * wd.C, (wd.G1 - wd.G0 + 4) * wd.C)) \
			or strips.any(func(s): return foot.intersects(Rect2(s["at"], Vector2.ZERO).grow(DOORS_ELSEWHERE)))


func _strip(s: Dictionary) -> void:
	var out: Vector2 = s["out"]
	var side := Vector2(-out.y, out.x)
	var seen := []
	var shut := []
	var t := -0.7 if s["kind"] == "stable" else -IN     # (the stalls' rails stand just inside its open front)
	while t <= OUT:
		var c: Vector2 = s["at"] + out * t
		if not wd.walkable(c.x, c.y, PR):
			shut.append(snappedf(t, 0.01))
		# (narrower than the player: an open door leaf stands at the side of some doorways)
		for u in [-0.2, 0.0, 0.2]:
			var p: Vector2 = c + side * u
			if vis[int(p.y / RES) * gw + int(p.x / RES)] != 0 and not seen.has(snappedf(t, 0.01)):
				seen.append(snappedf(t, 0.01))
		t += RES
	_check(seen.is_empty(), "%s: something stands in the way %s m out from the door." % [s["kind"], seen])
	_check(shut.is_empty(), "%s: the way is blocked %s m out from the door." % [s["kind"], shut])
	for e in m.ents:
		if e.kind != "npc" or e.patrol:
			continue
		var v: Vector2 = Vector2(e.x, e.z) - s["at"]
		_check(absf(v.dot(side)) > 0.8 or v.dot(out) > OUT or v.dot(out) < -IN, "%s: %s stands in the doorway." % [s["kind"], e.name])


func _through() -> void:
	var thru := PackedByteArray()
	thru.resize(gw * gh)
	for j in range(int((wd.G0 - 2) * wd.C / RES), int((wd.G1 + 5) * wd.C / RES)):
		for i in range(int((wd.F0 - 2) * wd.C / RES), int((wd.F1 + 3) * wd.C / RES)):
			var x := (i + 0.5) * RES
			var z := (j + 0.5) * RES
			if vis[j * gw + i] > 0 and _outdoor(x, z) and wd.walkable(x, z, PR) and _deep(i, j):
				thru[j * gw + i] = 1
	_check(_report(thru, "walk-through", true) == 0, "Things in the fort can be walked through (listed above).")


## Each stall is closed on foot, and open to someone whose feet are up at the top of the rails.
func _stalls() -> void:
	for r in wd.interiors:
		if r["kind"] != "stable":
			continue
		var rc: Rect2 = r["rect"]
		var z: float = rc.end.y - 1.65
		for x in [rc.get_center().x - 1.2, rc.get_center().x + 1.2]:
			_check(wd.walkable(x, z - 1.0, PR) and wd.walkable(x, z + 0.8, PR), "There is no room to stand on both sides of a stall's rails.")
			_check(not wd.walkable(x, z, PR), "A stall's rails can be walked through.")
			_check(_jump(x, z - 2.0, 1.0) > z + PR, "A player can't jump out of a stall.")
			_check(_jump(x, z + 1.6, -1.0) < z - PR, "A player can't jump into a stall.")
		var gap := 0
		var gx := rc.position.x + 0.4
		while gx < rc.end.x - 0.4:
			gap += int(wd.walkable(gx, z, 0.05))
			gx += 0.05
		_check(gap == 0, "There is a gap in the stall rails.")


## Runs at the rails from (x, z) and jumps, with the game's own sliding and landing; returns the z reached.
func _jump(x: float, z: float, dir: float) -> float:
	var dt := 1.0 / 60.0
	var y: float = wd.stand_y(x, z, PR, wd.floor_y(x, z))
	var vy := 0.0
	var up := false
	var from := z
	for i in 60:
		if not up and i == 6:
			up = true
			vy = float(m.game.get("jump_speed", 6.4))
		var q: Vector3 = wd.slide(x, z, 0.0, dir * 5.0 * dt, PR, 1.0, false, y)
		x = q.x
		z = q.y
		if up:
			vy -= float(m.game.get("gravity", 18.0)) * dt
			y += vy * dt
		var st: float = wd.stand_y(x, z, PR, y)
		if vy <= 0.0 and y <= st:
			up = false
			vy = 0.0
			y = st
		elif not up and y > st:
			up = true
		if absf(z - from) > 3.4:
			break
	return z


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		push_error("[walk] " + what)
		print("[walk] FAIL ", what)
