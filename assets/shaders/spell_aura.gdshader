shader_type spatial;
// A soft shell of light round somebody: clear in the middle, glowing toward its edge, with slow
// swirls. "hit" flares it when it soaks up a blow, "on" fades it in and out.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(0.35, 0.65, 1.0, 1.0);
uniform float on = 0.0;
uniform float hit = 0.0;
uniform float cover = 0.3;  // how much of what is behind it a haze hides
varying vec3 at;

void vertex() {
	at = VERTEX;
	VERTEX *= 1.0 + 0.012 * sin(TIME * 1.8);
}

void fragment() {
	float face = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float rim = 1.0 - face;
	// strongest a little inside the outline and nothing at the very edge, so it is a haze, not a bubble
	float soft = (0.12 + 0.88 * smoothstep(0.0, 0.6, rim)) * smoothstep(0.0, 1.0, face) * smoothstep(0.0, 0.7, face);
	// streams upward, and thins out toward the crown and the feet
	float ends = smoothstep(1.25, 0.55, abs(at.y));
	float swirl = noise3(vec3(at.x * 2.4, at.y * 1.3 - TIME * 0.9, at.z * 2.4)) * 0.65 + noise3(vec3(at.x * 5.0, at.y * 2.4 - TIME * 1.5, at.z * 5.0)) * 0.35;
	float wisps = smoothstep(0.32, 0.8, swirl);
	float a = soft * (0.4 + 0.8 * wisps) * mix(0.55, 1.0, ends);
	a += hit * (0.12 + soft * 0.35);
	a = clamp(a, 0.0, 0.9) * on * smoothstep(0.0, 0.65, face);
	vec3 c = mix(col.rgb, mix(col.rgb, vec3(1.0), 0.45), clamp(wisps * soft * 0.6 + hit * 0.4, 0.0, 1.0));
	ALPHA = a * cover;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a * 1.25;
}
