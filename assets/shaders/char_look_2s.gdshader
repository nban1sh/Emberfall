// Two-sided copy of char_look.gdshader, for capes, hair cards and leaves on creatures.
// scripts/char_style.gd copies each material's textures and colours into this shader.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://assets/shaders/char_look.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool use_vertex_color = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform float normal_depth = 0.5;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, hint_default_black;
uniform vec3 emission_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform bool use_emission_tex = false;
uniform bool use_alpha_cut = false;
uniform float alpha_cut = 0.5;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
// Softens fine photographic detail (fur, pores) into broader painted shapes: 0 off, 3 strong.
uniform float detail_blur : hint_range(0.0, 5.0) = 0.0;
uniform float saturation = 1.08;
// Brightens dark paint far more than pale paint, keeping its colour: 1 off, lower is lighter.
uniform float lift : hint_range(0.3, 1.0) = 1.0;
uniform vec3 tint = vec3(1.03, 1.0, 0.96);
uniform float rough_min = 0.7;
uniform float base_rough = 1.0;

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV, detail_blur) * albedo_color;
	if (use_vertex_color) {
		a *= COLOR;
	}
	if (use_alpha_cut && a.a < alpha_cut) {
		discard;
	}
	float l = dot(a.rgb, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = crypt_tone(clamp(mix(vec3(l), a.rgb, saturation) * tint * pow(max(l, 0.002), lift - 1.0), 0.0, 1.0), INV_VIEW_MATRIX[3].y);
	ROUGHNESS = max(base_rough, rough_min);
	METALLIC = 0.0;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	vec3 e = emission_color * emission_energy;
	if (use_emission_tex) {
		e *= texture(emission_tex, UV).rgb;
	}
	EMISSION = e + half_light(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * below(INV_VIEW_MATRIX[3].y);
}
