shader_type spatial;
render_mode cull_disabled;

#define DULL_CLOTH
#define STRANDS
#include "res://assets/shaders/char_look.gdshaderinc"

// Hair and beards from authoring/build_people.py. COLOR.r is the light and shade of each lock, UV.x runs across the strands and UV.y along them.
uniform vec3 hair_color = vec3(0.06, 0.02, 0.01);

void fragment() {
	float seen = clamp(1.4 - 2.0 * fwidth(UV.x * 7.0), 0.0, 1.0);   // the fine strands melt together far away
	float a = sin(UV.x * 17.0 + sin(UV.y * 2.0 + UV.x) * 1.2) * 0.5 + 0.5;
	float b = sin(UV.x * 43.0 + UV.y * 3.0) * 0.5 + 0.5;
	float strand = mix(0.94, 0.80 + 0.17 * a * (0.5 + 0.5 * sin(UV.x * 5.3)) + 0.12 * b, seen);
	float lock_tone = sin(UV.x * 2.6 + 1.3) * 0.5 + 0.5;   // whole locks differ a little, lighter towards their ends
	vec3 tint = hair_color * mix(vec3(0.80, 0.78, 0.80), vec3(1.30, 1.22, 1.10), lock_tone * 0.65 + 0.35 * a) + vec3(0.010, 0.007, 0.005);
	ALBEDO = tint * pow(max(COLOR.r, 0.0), 1.25) * strand;
	strand_shift = mix(0.45, b * 0.6 + a * 0.4, seen);
	ROUGHNESS = 0.7;
	EMISSION = half_light(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * below(INV_VIEW_MATRIX[3].y);
}
