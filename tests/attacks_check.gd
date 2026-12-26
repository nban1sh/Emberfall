extends "res://tests/talents_check.gd"
## The looks of enemy area attacks (scripts/attack_fx.gd, data/attack_looks.json): every marked attack has
## one, nothing is drawn outside the mark it stands for, and everything clears itself away.
var step := 0
var before := 0


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		_table()
		_inside()
	if f == 40:   # let what the start of the game draws go first
		before = _drawn()
		_everything()
		_ok(_drawn() > before + 40, "the attacks draw something")
		step = Time.get_ticks_msec()
	if step > 0 and (_drawn() <= before or Time.get_ticks_msec() - step > 15000):
		_ok(_drawn() <= before, "%d pieces were left lying about" % (_drawn() - before))
		print("[attacks] %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
		quit(1 if fails > 0 else 0)
		step = 0
	return false


func _table() -> void:
	var at = main.combat.attacks
	for b in main.fights.data:
		var moves: Dictionary = main.fights.data[b]["moves"]
		for id in moves:
			for mk in moves[id].get("marks", []):
				var look: String = at.look_of(b, id, moves[id], mk)
				_ok(look == "none" or at.looks.has(look), "%s %s has no look called %s" % [b, id, look])
	for b in at.by_move:
		for id in at.by_move[b]:
			_ok(main.fights.data.get(b, {}).get("moves", {}).has(id), "attack_looks.json names %s %s, which is not in bosses.json" % [b, id])
	for p in main.elites.powers.values():
		_ok(not p.has("fuse") or at.looks.has(str(p.get("look", ""))), "an elite's circle has no look")
	for look in at.looks.values():
		_ok(not look.has("wave") or at.WAVES.has(look["wave"]), "unknown wave")
		_ok(not look.has("ground") or at.GROUNDS.has(look["ground"]), "unknown ground")
		_ok(not look.has("solid") or at.SOLIDS.has(look["solid"]), "unknown solid")


## Whatever is thrown up or set alight stands where the mark says it hurts.
func _inside() -> void:
	var at = main.combat.attacks
	for b in main.fights.data:
		for mv in main.fights.data[b]["moves"].values():
			for mk in mv.get("marks", []):
				if str(mk["shape"]) in ["rows", "safe"]:
					continue
				var s: Dictionary = at._shape(mk)
				s["at"] = Vector3(main.P.x, 0, main.P.z)
				s["face"] = 0.7
				var w := {"mk": mk, "x": main.P.x, "z": main.P.z, "face": 0.7}
				var out := 0
				for side in [-0.99, -0.5, 0.0, 0.5, 0.99]:
					for run in [0.01, 0.5, 0.99]:
						var p: Vector3 = at._point(s, side, run)
						if not main.fights.inside(w, p.x, p.z):
							out += 1
				for q in at._scatter(s, 40):
					if not main.fights.inside(w, main.P.x + q[0].x, main.P.z + q[0].z):
						out += 1
				_ok(out == 0, "%s: %d points outside the mark" % [mv["name"], out])


func _everything() -> void:
	var at = main.combat.attacks
	var here := Vector3(main.P.x, main.P.y, main.P.z)
	for look in at.looks:
		for mk in [{"radius": 5.0}, {"shape": "ring", "inner": 4.0, "radius": 8.0}, {"shape": "cone", "angle": 90.0, "length": 6.0}, {"shape": "line", "length": 12.0, "width": 2.0}]:
			at.land(look, mk, here, 0.3)
		at.coming(look, here, 3.0, 0.44, 0.05)
	at.pulse(here, Color.WHITE, 5.0)
	at.wake(main.P)
	at.flood([Vector2(here.x, here.z)], [Vector2(here.x + 2.0, here.z)], Color.RED, here)


func _drawn() -> int:
	return main.world_root.get_children().filter(func(n): return n is MeshInstance3D or n is MultiMeshInstance3D or n is CPUParticles3D).size()
