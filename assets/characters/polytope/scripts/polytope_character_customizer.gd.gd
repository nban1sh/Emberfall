@tool
extends Node3D
class_name PolytopeCharacterCustomizer

## Modular Character & Shader Customizer for Polytope Lowpoly Armors (Godot 4)
## Attach to the root of PT_Lowpoly_Armors_Male_Moduar_Free.fbx or PT_Lowpoly_Armors_Female_Moduar_Free.fbx

enum Gender { MALE, FEMALE }
enum ArmorSet { NAKED, CLOTH_00, ARMOR_01_A, ARMOR_05_C }
enum FactionPalette {
	ROYAL_PALADIN,
	CRIMSON_GUARD,
	SHADOW_RANGER,
	FROST_WARDEN,
	PEASANT_TRAVELER
}

@export_group("Character Identity")
@export var gender: Gender = Gender.MALE:
	set(v):
		gender = v
		_rebuild_character()

@export var parts_directory: String = "res://polytope/parts"
@export var armor_shader_material: ShaderMaterial

@export_group("Modular Equipment Slots")
@export var head_set: ArmorSet = ArmorSet.ARMOR_01_A:
	set(v):
		head_set = v
		_rebuild_character()

@export var body_set: ArmorSet = ArmorSet.ARMOR_01_A:
	set(v):
		body_set = v
		_rebuild_character()

@export var legs_set: ArmorSet = ArmorSet.ARMOR_01_A:
	set(v):
		legs_set = v
		_rebuild_character()

@export var gauntlets_set: ArmorSet = ArmorSet.ARMOR_01_A:
	set(v):
		gauntlets_set = v
		_rebuild_character()

@export var boots_set: ArmorSet = ArmorSet.ARMOR_01_A:
	set(v):
		boots_set = v
		_rebuild_character()

@export var cape_set: ArmorSet = ArmorSet.ARMOR_01_A:
	set(v):
		cape_set = v
		_rebuild_character()

@export_group("Face, Hair & Beard")
@export_range(0, 1) var face_variant: int = 0: ## 0 = head_01, 1 = head_10
	set(v):
		face_variant = v
		_rebuild_character()

@export_range(0, 2) var hair_variant: int = 1: ## 0 = Bald/Hidden, 1 = hair_01, 2 = hair_20 (Male) / hair_30 (Female)
	set(v):
		hair_variant = v
		_rebuild_character()

@export_range(0, 2) var beard_variant: int = 1: ## Male only: 0 = Clean Shaven, 1 = beard_01, 2 = beard_20
	set(v):
		beard_variant = v
		_rebuild_character()

@export_group("Shader Color Customization")
@export var faction_preset: FactionPalette = FactionPalette.ROYAL_PALADIN:
	set(v):
		faction_preset = v
		_apply_faction_preset()

@export var skin_color: Color = Color(0.89, 0.71, 0.58):
	set(v):
		skin_color = v
		_update_shader_colors()

@export var hair_color: Color = Color(0.24, 0.15, 0.09):
	set(v):
		hair_color = v
		_update_shader_colors()

@export var eye_color: Color = Color(0.20, 0.45, 0.78):
	set(v):
		eye_color = v
		_update_shader_colors()

@export var metal_primary_color: Color = Color(0.76, 0.80, 0.85):
	set(v):
		metal_primary_color = v
		_update_shader_colors()

@export var metal_trim_color: Color = Color(0.88, 0.68, 0.24):
	set(v):
		metal_trim_color = v
		_update_shader_colors()

@export var cloth_primary_color: Color = Color(0.18, 0.30, 0.56):
	set(v):
		cloth_primary_color = v
		_update_shader_colors()

@export var leather_color: Color = Color(0.32, 0.19, 0.11):
	set(v):
		leather_color = v
		_update_shader_colors()

@export var gem_color: Color = Color(0.20, 0.78, 0.96):
	set(v):
		gem_color = v
		_update_shader_colors()

var _skeleton: Skeleton3D
var _active_part_nodes: Array[Node] = []
var _runtime_mat: ShaderMaterial

func _ready() -> void:
	_skeleton = find_child("Skeleton3D", true, false) as Skeleton3D
	_hide_baked_master_meshes()
	_rebuild_character()

func _hide_baked_master_meshes() -> void:
	# Hides all pre-merged meshes inside the master FBX so only active modular slots render
	if not _skeleton:
		return
	for child in _skeleton.get_children():
		if child is MeshInstance3D and not child.has_meta("modular_slot"):
			child.visible = false

func _rebuild_character() -> void:
	if not is_inside_tree():
		return
	if not _skeleton:
		_skeleton = find_child("Skeleton3D", true, false) as Skeleton3D
	if not _skeleton:
		push_warning("PolytopeCharacterCustomizer: No Skeleton3D found.")
		return

	_hide_baked_master_meshes()

	for node in _active_part_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_active_part_nodes.clear()

	var prefix := "PT_Male_Armor" if gender == Gender.MALE else "PT_Female_Armor"

	# 1. Head & Helmet (Hide hair if a full helmet is worn, or keep hair under open helms)
	var head_file := "%s_head_%s.fbx" % [prefix, "01" if face_variant == 0 else "10"]
	_attach_fbx_part(head_file)

	if head_set == ArmorSet.ARMOR_01_A or head_set == ArmorSet.ARMOR_05_C:
		var helm_tag := "01_A" if head_set == ArmorSet.ARMOR_01_A else "05_C"
		_attach_fbx_part("%s_%s_helmet.fbx" % [prefix, helm_tag])
	else:
		# Show hair only when unhelmeted
		if hair_variant > 0:
			var hair_code := "01"
			if hair_variant == 2:
				hair_code = "20" if gender == Gender.MALE else "30"
			_attach_fbx_part("%s_hair_%s.fbx" % [prefix, hair_code])

	# 2. Beard (Male only)
	if gender == Gender.MALE and beard_variant > 0:
		var beard_code := "01" if beard_variant == 1 else "20"
		_attach_fbx_part("%s_beard_%s.fbx" % [prefix, beard_code])

	# 3. Torso / Body
	_attach_fbx_part(_resolve_slot_filename(prefix, "body", body_set))

	# 4. Legs
	_attach_fbx_part(_resolve_slot_filename(prefix, "legs", legs_set))

	# 5. Gauntlets
	_attach_fbx_part(_resolve_slot_filename(prefix, "gauntlets", gauntlets_set))

	# 6. Boots
	_attach_fbx_part(_resolve_slot_filename(prefix, "boots", boots_set))

	# 7. Cape (Only 01_A and 05_C have cape meshes in the pack)
	if cape_set == ArmorSet.ARMOR_01_A or cape_set == ArmorSet.ARMOR_05_C:
		var cape_tag := "01_A" if cape_set == ArmorSet.ARMOR_01_A else "05_C"
		_attach_fbx_part("%s_%s_cape.fbx" % [prefix, cape_tag])

	_update_shader_colors()

func _resolve_slot_filename(prefix: String, slot: String, set_type: ArmorSet) -> String:
	match set_type:
		ArmorSet.NAKED:
			if slot == "gauntlets":
				return "%s_naked_gauntlets_S_01.fbx" % prefix
			return "%s_naked_%s_01.fbx" % [prefix, slot]
		ArmorSet.CLOTH_00:
			return "%s_cloth_00_%s.fbx" % [prefix, slot]
		ArmorSet.ARMOR_01_A:
			return "%s_01_A_%s.fbx" % [prefix, slot]
		ArmorSet.ARMOR_05_C:
			return "%s_05_C_%s.fbx" % [prefix, slot]
	return ""

func _attach_fbx_part(filename: String) -> void:
	if filename.is_empty():
		return
	var full_path := parts_directory.path_join(filename)
	if not ResourceLoader.exists(full_path):
		push_warning("Polytope part missing: " + full_path)
		return

	var packed := load(full_path) as PackedScene
	if not packed:
		return

	var inst := packed.instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		var cloned := MeshInstance3D.new()
		cloned.name = filename.get_basename()
		cloned.mesh = mesh_inst.mesh
		cloned.set_meta("modular_slot", true)
		_skeleton.add_child(cloned)
		cloned.skeleton = NodePath("..")
		if _runtime_mat:
			cloned.material_override = _runtime_mat
		_active_part_nodes.append(cloned)
	inst.queue_free()

func _apply_faction_preset() -> void:
	match faction_preset:
		FactionPalette.ROYAL_PALADIN:
			metal_primary_color = Color(0.76, 0.80, 0.86)
			metal_trim_color = Color(0.88, 0.68, 0.24)
			cloth_primary_color = Color(0.18, 0.30, 0.56)
			leather_color = Color(0.32, 0.19, 0.11)
			gem_color = Color(0.20, 0.78, 0.96)
		FactionPalette.CRIMSON_GUARD:
			metal_primary_color = Color(0.38, 0.40, 0.44)
			metal_trim_color = Color(0.78, 0.58, 0.22)
			cloth_primary_color = Color(0.55, 0.11, 0.13)
			leather_color = Color(0.20, 0.13, 0.10)
			gem_color = Color(0.92, 0.22, 0.20)
		FactionPalette.SHADOW_RANGER:
			metal_primary_color = Color(0.25, 0.27, 0.30)
			metal_trim_color = Color(0.48, 0.45, 0.38)
			cloth_primary_color = Color(0.16, 0.28, 0.20)
			leather_color = Color(0.22, 0.15, 0.10)
			gem_color = Color(0.25, 0.85, 0.45)
		FactionPalette.FROST_WARDEN:
			metal_primary_color = Color(0.82, 0.88, 0.95)
			metal_trim_color = Color(0.65, 0.78, 0.90)
			cloth_primary_color = Color(0.14, 0.34, 0.48)
			leather_color = Color(0.26, 0.28, 0.34)
			gem_color = Color(0.40, 0.90, 1.00)
		FactionPalette.PEASANT_TRAVELER:
			metal_primary_color = Color(0.52, 0.50, 0.48)
			metal_trim_color = Color(0.58, 0.46, 0.30)
			cloth_primary_color = Color(0.62, 0.52, 0.36)
			leather_color = Color(0.34, 0.21, 0.12)
			gem_color = Color(0.85, 0.65, 0.25)

func _update_shader_colors() -> void:
	if not armor_shader_material:
		return
	if not _runtime_mat:
		_runtime_mat = armor_shader_material.duplicate() as ShaderMaterial
		for node in _active_part_nodes:
			if node is MeshInstance3D:
				node.material_override = _runtime_mat

	# Maps directly to Polytope's pt_armor.gdshader uniform names
	# (Inspect your pt_armor.gdshader material in the Inspector if any uniform uses a custom prefix)
	_set_shader_param_safe(["Skin_Color", "skin_color"], skin_color)
	_set_shader_param_safe(["Hair_Color", "hair_color"], hair_color)
	_set_shader_param_safe(["Eyes_Color", "Eye_Color", "eye_color"], eye_color)
	_set_shader_param_safe(["Metal_Color", "Metal_Primary", "metal_color"], metal_primary_color)
	_set_shader_param_safe(["Metal_Secondary", "Gold_Color", "trim_color"], metal_trim_color)
	_set_shader_param_safe(["Cloth_Color", "Cloth_Primary", "cloth_color"], cloth_primary_color)
	_set_shader_param_safe(["Leather_Color", "Leather_Primary", "leather_color"], leather_color)
	_set_shader_param_safe(["Gems_Color", "Gem_Color", "gem_color"], gem_color)

func _set_shader_param_safe(candidates: Array[String], value: Variant) -> void:
	if not _runtime_mat or not _runtime_mat.shader:
		return
	for param_name in candidates:
		if _runtime_mat.get_shader_parameter(param_name) != null:
			_runtime_mat.set_shader_parameter(param_name, value)
			return
