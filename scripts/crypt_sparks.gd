extends MultiMeshInstance3D
## Little sparks in the crypt's air, over the embers in its ground. Elisabeth, Dec 27: like the glowing cracks they begin
## on floor 9 and grow in number until 15 (crypt_builder.gd LOOKS, "sparks").
## They are one drawing, moved by its shader alone, so they cost next to nothing.

const REACH := 15.0


func setup(floor_y: float, most: int) -> void:
	name = "Sparks"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/crypt_sparks.gdshader")
	m.set_shader_parameter("floor_y", floor_y)
	m.set_shader_parameter("reach", REACH)
	q.material = m
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = q
	multimesh.instance_count = most
	for i in most:
		multimesh.set_instance_transform(i, Transform3D())
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-REACH, -8.0, -REACH), Vector3(REACH * 2.0, 16.0, REACH * 2.0))
	amount(0)


## How many of them drift round the player.
func amount(n: int) -> void:
	multimesh.visible_instance_count = mini(n, multimesh.instance_count)
	visible = n > 0
