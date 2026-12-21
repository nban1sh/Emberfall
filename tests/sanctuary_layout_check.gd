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
	if door != [96, 18] or outside != [96, 20.5]:
		_fail("The Barrow approach was not shifted to the sanctuary site.")
		passed = false
	for y in range(3):
		if world_data.gt(96, y) != WorldData.TR:
			_fail("The forest boundary at tile 96,%d was cleared." % y)
			passed = false
	if world_data.gt(96, int(door[1])) != WorldData.CY:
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
