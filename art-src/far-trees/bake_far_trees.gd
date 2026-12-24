extends SceneTree
## Takes the pictures that stand in for trees and bushes far away (scripts/far_trees.gd).
## Each model is photographed from VIEWS sides, once for its colours and once for the way its surfaces
## face, so the sun can still light it. Run it again after changing a tree model, its size or its
## colours, with a window:
##   xvfb-run -a godot --path . --script res://art-src/far-trees/bake_far_trees.gd
## It writes assets/nature-extra/far-trees/: color.png, facing.png and models.json.

const FarTrees = preload("res://scripts/far_trees.gd")
const SHARP := 4               # drawn this much larger, then averaged down
const OUT := "res://assets/nature-extra/far-trees/"

const FACING := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D bump : hint_normal, filter_linear_mipmap;
uniform bool cut = false;
varying vec3 n_obj;
void vertex() { n_obj = NORMAL; }
void fragment() {
	if (cut && texture(tex, UV).a < 0.5) { discard; }
	vec3 n = normalize(n_obj) * (FRONT_FACING ? 1.0 : -1.0);
	ALBEDO = n * 0.5 + 0.5;
}
"""


func _initialize() -> void:
	_run()


func _run() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var meshes: Dictionary = {}
	for kind in game.wb.veg_meshes:
		if FarTrees.KINDS.has(str(kind).rstrip("0123456789")) and game.wb.veg_meshes[kind] is ArrayMesh:
			meshes[kind] = game.wb.veg_meshes[kind]
	game.queue_free()
	await process_frame
	var cell: int = FarTrees.CELL
	var vp := SubViewport.new()
	vp.size = Vector2i(cell, cell) * SHARP
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.1
	cam.far = 200.0
	vp.add_child(cam)
	cam.current = true
	var mi := MeshInstance3D.new()
	mi.lod_bias = 100.0
	vp.add_child(mi)
	var names: Array = meshes.keys()
	names.sort()
	var color := Image.create(cell * FarTrees.VIEWS, cell * names.size(), false, Image.FORMAT_RGBA8)
	var facing := Image.create(cell * FarTrees.VIEWS, cell * names.size(), false, Image.FORMAT_RGBA8)
	var models := {}
	for row in names.size():
		var mesh: Mesh = meshes[names[row]]
		var box := _bounds(mesh)
		models[names[row]] = {"row": row, "radius": box[0], "low": box[1], "high": box[2]}
		mi.mesh = mesh
		var tall: float = box[2] - box[1]
		# The picture is square and holds the whole width and height; far_trees.gd stretches it back.
		cam.size = 1.0
		mi.transform = Transform3D(Basis.IDENTITY, Vector3(0, -(box[1] + box[2]) * 0.5, 0))
		for pass_n in 2:
			for si in mesh.get_surface_count():
				mi.set_surface_override_material(si, _plain(mesh.surface_get_material(si), pass_n == 1))
			for view in FarTrees.VIEWS:
				var a := TAU * view / FarTrees.VIEWS
				# squeeze the world so that 2 x radius by height fills a square of 1 x 1
				var turn := Basis(Vector3.UP, -a)
				var squeeze := Basis.from_scale(Vector3(0.5 / box[0], 1.0 / tall, 0.5 / box[0]))
				mi.transform = Transform3D(squeeze * turn, squeeze * Vector3(0, -(box[1] + box[2]) * 0.5, 0))
				cam.position = Vector3(0, 0, 50)
				await process_frame
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var img := vp.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				(facing if pass_n == 1 else color).blit_rect(_shrink(img, cell), Rect2i(0, 0, cell, cell), Vector2i(view, row) * cell)
		print("[far] ", names[row], " ", models[names[row]])
	DirAccess.make_dir_recursive_absolute(OUT)
	color.save_png(OUT + "color.png")
	facing.save_png(OUT + "facing.png")
	var f := FileAccess.open(OUT + "models.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(models, "\t") + "\n")
	f.close()
	print("[far] done")
	quit()


## [widest reach from the middle, lowest, highest], of the full model only: the arrays also hold the
## enlarged leaves of its lighter versions.
func _bounds(mesh: Mesh) -> Array:
	var r := 0.0
	var lo := INF
	var hi := -INF
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		for i in arr[Mesh.ARRAY_INDEX]:
			var p: Vector3 = arr[Mesh.ARRAY_VERTEX][i]
			r = maxf(r, Vector2(p.x, p.z).length())
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
	return [r * 1.01, lo, hi]


func _plain(m: Material, face: bool) -> Material:
	var b := m as BaseMaterial3D
	if not face:
		var c := b.duplicate() as BaseMaterial3D
		c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		c.disable_fog = true
		return c
	var s := ShaderMaterial.new()
	s.shader = Shader.new()
	s.shader.code = FACING
	s.set_shader_parameter("tex", b.albedo_texture)
	s.set_shader_parameter("cut", b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
	return s


## Averages SHARP x SHARP pixels into one. The see-through ones count for the outline, not the colour,
## and the colour runs on past the outline so that no dark rim shows from afar.
func _shrink(img: Image, cell: int) -> Image:
	var src := img.get_data()
	var w := cell * SHARP
	var out := PackedByteArray()
	out.resize(cell * cell * 4)
	for y in cell:
		for x in cell:
			var sum := Vector3.ZERO
			var a := 0.0
			for j in SHARP:
				for i in SHARP:
					var k := ((y * SHARP + j) * w + x * SHARP + i) * 4
					var al := src[k + 3] / 255.0
					sum += Vector3(src[k], src[k + 1], src[k + 2]) * al
					a += al
			var o := (y * cell + x) * 4
			if a > 0.0:
				sum /= a
				out[o] = roundi(sum.x)
				out[o + 1] = roundi(sum.y)
				out[o + 2] = roundi(sum.z)
			out[o + 3] = roundi(a / (SHARP * SHARP) * 255.0)
	var small := Image.create_from_data(cell, cell, false, Image.FORMAT_RGBA8, out)
	small.fix_alpha_edges()
	return small
