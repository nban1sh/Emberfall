extends SceneTree
## The crypt's entrance in the Forgotten Sanctuary (loads the game scene):
##   godot --headless --path . --script res://tests/crypt_door_check.gd
## Checks that nothing stands in the open gateway, that walking up to it takes the player down and the way
## out brings them back facing free ground, that its walls stop the player, and that the piece of ground
## left out for the stair is covered by stone everywhere, so nobody sees through the world. Exit 0 = pass.

const DT := 1.0 / 60.0
const R := 0.35            # main.gd PLAYER_R
var game: Node
var fails := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.start_new("Test", game.p_skin, game.p_hair)
	var wd = game.wd
	var e: Dictionary = wd.cr["entrance"]
	var d: Vector3 = wd.tw(float(e["door_tile"][0]), float(e["door_tile"][1]))
	var out: Vector3 = wd.tw(float(e["outside_tile"][0]), float(e["outside_tile"][1]))
	_expect(wd.walkable(out.x, out.z, R), "the player comes out of the crypt into something solid")

	# Straight in, and a little to either side.
	for off: float in [-0.8, 0.0, 0.8]:
		var z: float = out.z + 3.0
		while z > d.z + 1.0 and wd.walkable(d.x + off, z, R) and not wd.hit_obstacle(d.x + off, z, R):
			z -= 0.05
		_expect(z <= d.z + 1.0, "the way in is blocked %.1f m before the door, %.1f m off its middle" % [z - d.z, off])
	# The front wall stops them everywhere else.
	for x in range(-8, 9):
		if absi(x) >= 2:
			_expect(not wd.walkable(d.x + x, d.z + 1.6, R), "the wall can be walked through %d m from the door" % x)

	game.P.x = d.x
	game.P.z = d.z + 1.2
	game.door_cd = 0.0
	game._crypt_doors(DT)
	_expect(wd.in_crypt(game.P.x, game.P.z), "walking into the gateway doesn't lead down")
	var ex: Vector3 = wd.ct(float(e["exit_tile"][0]), float(e["exit_tile"][1]))
	game.P.x = ex.x
	game.P.z = ex.z
	game.door_cd = 0.0
	game._crypt_doors(DT)
	_expect(not wd.in_crypt(game.P.x, game.P.z), "the way out doesn't lead back up")

	var model: Node3D = game.world_root.find_child("CryptEntrance", true, false)
	_expect(model != null, "the entrance isn't there")
	for old in ["Gate iron*", "Wrought iron*", "Stairwell*", "Crypt descent*", "Crypt darkness*"]:
		_expect(game.world_root.find_children(old, "MeshInstance3D", true, false).is_empty(), "a piece of the old gate is left: " + old)
	if model != null:
		var hole: Rect2i = wd.stair_hole
		var stone: Array = []
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			stone.append([mi.global_transform.affine_inverse(), mi.mesh.generate_triangle_mesh()])
		var open := 0
		var x: float = hole.position.x * wd.C + 0.05
		while x < hole.end.x * wd.C:
			var z: float = hole.position.y * wd.C + 0.05
			while z < hole.end.y * wd.C:
				var hit := false
				for s in stone:
					if not (s[1] as TriangleMesh).intersect_segment(s[0] * Vector3(x, d.y + 9.0, z), s[0] * Vector3(x, d.y - 0.6, z)).is_empty():
						hit = true
				if not hit:
					open += 1
					if open < 6:
						print("  open at %.2f, %.2f from the door" % [x - d.x, z - d.z])
				z += 0.11
			x += 0.11
		_expect(open == 0, "%d places where the ground is left out show no stone" % open)
	print("[door] %s" % ("all good" if fails == 0 else "%d FAILED" % fails))
	game.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("[door] FAILED: ", what)
