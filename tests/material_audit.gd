extends SceneTree
## Lists every drawn surface whose material can give black pixels or white flares on some graphics
## cards: a normal map on a mesh with no tangents, near-mirror or metal surfaces outdoors, strong
## emission, near-white unshaded surfaces, and custom shaders. Run headless or with a window:
##   godot --path . --script res://tests/material_audit.gd
## Prints [mat] lines grouped by problem, with how many nodes share each material.

var game: Node
var found := {}


func _initialize() -> void:
	_run()


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.start_new("Test", game.p_skin, game.p_hair)
	for i in 30:
		await process_frame
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		_check(n)
	var keys := found.keys()
	keys.sort()
	for k in keys:
		print("[mat] ", k, "  x", found[k])
	print("[mat] done, ", keys.size(), " findings")
	quit(0)


func _note(kind: String, what: String) -> void:
	var k := kind + " | " + what
	found[k] = int(found.get(k, 0)) + 1


func _label(n: Node) -> String:
	var p := str(n.get_path())
	var bits := p.split("/")
	return "/".join(bits.slice(maxi(0, bits.size() - 3)))


func _check(n: GeometryInstance3D) -> void:
	if not n.is_visible_in_tree():
		return
	var mesh: Mesh = null
	if n is MeshInstance3D:
		mesh = (n as MeshInstance3D).mesh
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
		mesh = (n as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return
	for s in mesh.get_surface_count():
		var mat: Material = n.material_override
		if mat == null and n is MeshInstance3D:
			mat = (n as MeshInstance3D).get_surface_override_material(s)
		if mat == null:
			mat = mesh.surface_get_material(s)
		if mat == null:
			continue
		var src := mesh.resource_path if mesh.resource_path != "" else _label(n)
		var has_tan := true
		if mesh is ArrayMesh:
			has_tan = ((mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_TANGENT) != 0
		if mat is BaseMaterial3D:
			var b := mat as BaseMaterial3D
			if b.normal_enabled and b.normal_texture != null and not has_tan:
				_note("normal map, no tangents", src)
			if b.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				var c := b.albedo_color
				if c.r > 0.75 and c.g > 0.75 and c.b > 0.75:
					_note("near-white unshaded", "%s %s" % [src, c.to_html(false)])
			else:
				if b.roughness < 0.12 and b.roughness_texture == null:
					_note("near-mirror roughness %.2f metal %.2f" % [b.roughness, b.metallic], src)
				if b.metallic > 0.6 and b.roughness < 0.3:
					_note("shiny metal r %.2f m %.2f" % [b.roughness, b.metallic], src)
			if b.emission_enabled and b.emission_energy_multiplier >= 1.5:
				_note("emission x%.1f %s" % [b.emission_energy_multiplier, b.emission.to_html(false)], src)
		elif mat is ShaderMaterial:
			var sh: Shader = (mat as ShaderMaterial).shader
			var sp := sh.resource_path if sh != null and sh.resource_path != "" else "inline shader"
			if sh != null and sh.code.contains("NORMAL_MAP") and not has_tan:
				_note("shader normal map, no tangents (%s)" % sp, src)
