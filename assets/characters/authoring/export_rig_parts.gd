extends SceneTree
## Writes the Polytope body parts that fit_militia.py measures against as .glb files.
## Run: godot --headless --path . --script res://assets/characters/authoring/export_rig_parts.gd -- <out dir>

const PARTS := ["cloth_00_body", "cloth_00_legs", "cloth_00_boots", "cloth_00_gauntlets", "head_01"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("Give an output folder after --")
		quit(1)
		return
	for sex in ["Male", "Female"]:
		for part in PARTS:
			var scene: Node = load("res://assets/characters/polytope/parts/PT_%s_Armor_%s.fbx" % [sex, part]).instantiate()
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			doc.append_from_scene(scene, state)
			var err := doc.write_to_filesystem(state, "%s/%s_%s.glb" % [args[0], sex, part])
			print("%s %s: %s" % [sex, part, error_string(err)])
			scene.free()
	quit()
