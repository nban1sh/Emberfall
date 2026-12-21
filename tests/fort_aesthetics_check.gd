extends SceneTree

var game: Node
var failed := false


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if game.wd == null:
		push_error("[fort] The game world did not initialize.")
		quit(1)
		return
	_check_fort_layout()
	if not failed:
		print("[fort] NPC, stable, smithy, well, and bench checks passed")
	quit(1 if failed else 0)


func _check_fort_layout() -> void:
	var well_tile: Array = game.wd.d["courtyard"]["well"]
	var well: Vector3 = game.wd.tw(float(well_tile[0]), float(well_tile[1]))
	_check(not game.wd.walkable(well.x, well.z, 0.25), "The well ring has no collision.")
	_check(game.wd.walkable(well.x + 2.0, well.z, 0.25), "The well still has a tile-sized invisible wall.")

	var bench: Array = []
	for extra in game.wd.d["courtyard"]["extras"]:
		if str(extra[0]).contains("public_bench") and int(extra[1]) == int(well_tile[0]) + 3:
			bench = extra
			break
	_check(not bench.is_empty(), "The right-hand courtyard bench is missing.")
	if not bench.is_empty():
		var bench_pos: Vector3 = game.wd.tw(float(bench[1]), float(bench[2]))
		_check(game.wd.is_soft(int(bench[1]), int(bench[2])), "The bench tile was not softened for fitted collision.")
		_check(game.wd.walkable(bench_pos.x - 0.8, bench_pos.z, 0.25), "The bench tile still blocks beyond the bench mesh.")

	var smithy: Dictionary = _building("smithy")
	var door: Dictionary = game.wd.door_of(smithy)
	_check(game.wd.walkable(float(door["x"]) - 0.8, float(door["z"]), 0.25), "The smithy entrance approach is blocked.")

	var stable: Dictionary = _building("stable")
	var stable_x: float = (float(stable["x"]) + float(stable["w"]) / 2.0) * game.wd.C
	var stable_front_z: float = float(stable["y"] + stable["h"]) * game.wd.C - 0.5
	_check(game.wd.walkable(stable_x, stable_front_z, 0.25), "The stable's open front is blocked.")
	var stable_horse := game.world_root.find_child("StableHorse_1", true, false) as Node3D
	_check(stable_horse != null, "The stable has no visible horse.")
	if stable_horse != null:
		var ground_y: float = game.wd.floor_y(stable_horse.global_position.x, stable_horse.global_position.z)
		_check(absf(stable_horse.global_position.y - ground_y) < 0.25, "A stable horse is floating above or buried in the floor.")

	for npc_name in ["Hob", "Pip"]:
		var carrier = _npc(npc_name)
		_check(carrier != null and carrier.m["root"].find_child("CarriedCargo", true, false) != null, npc_name + " has no visible cargo.")

	var hilde = _npc("Hilde Tanner")
	_check(hilde != null and hilde.m.get("set") == "arms_folded", "The blacksmith is still using a combat pose.")
	_check(hilde != null and not hilde.m["root"].has_meta("weapon_node"), "The blacksmith is still carrying a combat weapon.")

	for npc_name in ["Private Rusk", "Private Aldo", "Piers"]:
		var seated = _npc(npc_name)
		if seated == null:
			_check(false, npc_name + " is missing.")
			continue
		var player = game.new_ent()
		player.x = seated.x + 2.0
		player.z = seated.z
		game.P = player
		game._update_ent(seated, 0.2)
		_check(is_equal_approx(seated.face, seated.home_face), npc_name + " turned away from the seated pose.")


func _building(kind: String) -> Dictionary:
	for building in game.wd.d["buildings"]:
		if str(building["kind"]) == kind:
			return building
	return {}


func _npc(npc_name: String):
	for entity in game.ents:
		if entity.kind == "npc" and entity.name == npc_name:
			return entity
	return null


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[fort] " + message)
