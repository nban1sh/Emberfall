shader_type spatial;
// Two crossed blades that stand before a guarded fighter: ground steel, light on one side of the ridge and dark on
// the other, with a hot edge. UV.x is which side of the ridge, UV2.x is 1 at the edge.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform float on = 0.0;
uniform float hit = 0.0;
varying float mid;

void vertex() {
	mid = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
}

void fragment() {
	float n = noise3(vec3(UV.x * 30.0, UV.y * 3.0, 2.0));
	float sheen = smoothstep(0.12, 0.0, abs(fract(UV.y * 0.4 - TIME * 0.35) - 0.5));
	vec3 steel = mix(vec3(0.05, 0.055, 0.075), vec3(0.36, 0.38, 0.45), step(0.0, UV.x) * 0.75 + n * 0.25);
	steel += vec3(0.5, 0.48, 0.42) * sheen * 0.7;
	float fresh = 1.0 - smoothstep(0.0, 1.0, on);
	float edge = smoothstep(0.82, 0.9, UV2.x);
	vec3 c = mix(steel, mix(col.rgb, vec3(1.0, 0.95, 0.82), 0.35 + hit * 0.5), clamp(edge * 0.9 + hit * 0.5 + fresh * 0.6, 0.0, 1.0));
	float a = 0.9 * on * mix(1.0, 0.45, smoothstep(0.1, 0.7, VERTEX.z - mid));
	ALPHA = a;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a;
}
