shader_type spatial;
// A low wall of light that runs outward: an open tube with a torn, rayed upper edge.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.8, 0.36, 1.0);
uniform float size = 8.0;   // radius in metres when it has run out
uniform float fade = 0.0;

void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 d = vec3(sin(UV.x * TAU), 0.0, cos(UV.x * TAU)) * size;
	float n = noise3(d * 2.6 + vec3(0.0, TIME * 1.5, 0.0)) * 0.6 + noise3(d * 7.0) * 0.4;
	float top = (0.1 + 0.95 * n * n * 1.5) * (1.0 - fade);
	float a = 1.0 - smoothstep(top * 0.25, top + 0.02, up);
	float foot = 1.0 - smoothstep(0.0, 0.1, up);
	a = clamp(a * 0.6 + foot * (0.5 + 0.5 * n), 0.0, 1.0) * (1.0 - fade);
	ALPHA = a * 0.5;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(col.rgb, vec3(1.0, 0.97, 0.88), foot * 0.6) * a * 1.1;
}
