extends SceneTree
## Checks that the sanctuary stays inside the forest boundary and keeps the shifted crypt approach.
## Run with: godot --headless --path . --script res://tests/sanctuary_layout_check.gd

const WorldData = preload("res://scripts/world_data.gd")


func _initialize() -> void:
	var world_data = WorldData.new()
	world_data.load_crypt("res://data/barrow.json")
	world_data.load_zone("res://data/thornwatch_woods.json")

	var entrance: Dictionary = world_data.cr["entrance"]
	var door: Array = entrance["door_tile"]
	var outside: Array = entrance["outside_tile"]
	var passed := true
	# JSON gives floats (96.0), so compare the numbers, not the arrays.
	var ring: Dictionary = world_data.d["stone_ring"]
	var cx := int(ring["x"])
	if not (is_equal_approx(float(door[0]), float(ring["x"])) and is_equal_approx(float(door[1]), float(ring["y"])) \
			and is_equal_approx(float(outside[0]), float(ring["x"])) and is_equal_approx(float(outside[1]), float(ring["y"]) + 2.5)):
		_fail("The Barrow approach was not shifted to the sanctuary site.")
		passed = false
	for y in range(world_data.TOP, world_data.TOP + 3):   # the north edge of the map
		if world_data.gt(cx, y) != WorldData.TR:
			_fail("The forest boundary at tile %d,%d was cleared." % [cx, y])
			passed = false
	if world_data.gt(cx, int(door[1])) != WorldData.CY:
		_fail("The crypt doorway is not on the cleared sanctuary courtyard.")
		passed = false
	var gate_ground: Vector3 = world_data.tw(float(door[0]), float(door[1]))
	var site_ground: Vector3 = world_data.tw(float(door[0]), float(door[1]) + 4.0)
	if absf(gate_ground.y - site_ground.y) > 0.2:
		_fail("The gate and central courtyard are not on the same settled terrace.")
		passed = false
	if passed:
		print("[sanctuary] shifted entrance, level court and intact forest boundary")
	quit(0 if passed else 1)


func _fail(message: String) -> void:
	push_error("[sanctuary] " + message)
