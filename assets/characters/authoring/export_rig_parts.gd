extends SceneTree
## Writes every Polytope body and armour part as .glb, for refine_parts.py and build_militia.py.
## Run: godot --headless --path . --script res://assets/characters/authoring/export_rig_parts.gd -- <out dir>

const PARTS := "res://assets/characters/polytope/parts/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("Give an output folder after --")
		quit(1)
		return
	var names := {}
	for f in DirAccess.get_files_at(PARTS):
		names[f.trim_suffix(".import").trim_suffix(".remap")] = true
	for f in names:
		if not str(f).ends_with(".fbx"):
			continue
		var scene: Node = load(PARTS + str(f)).instantiate()
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_scene(scene, state)
		var out := str(f).trim_prefix("PT_").replace("_Armor_", "_").replace(".fbx", ".glb")
		print("%s: %s" % [out, error_string(doc.write_to_filesystem(state, args[0].path_join(out)))])
		scene.free()
	quit()
