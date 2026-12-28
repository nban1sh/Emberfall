shader_type spatial;
// Ground that is about to be hit, or (good = 1) that is safe to stand on: a painted edge, a light wash
// inside it, and a glowing front that reaches the far edge as the blow lands.
// On the red floors at the bottom of the crypt (deep = 1) a warning puts out some of the glow under it
// and takes a black rim.
// UV.x: 0 where the blow starts to 1 where it ends. UV.y: 0 at the middle to 1 at the side.
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.3, 0.15, 1.0);
uniform float k = 0.0;           // how much of the warning is over
uniform float good = 0.0;
uniform float deep = 0.0;
uniform float at_once = 0.0;     // 1: the whole strip brightens evenly, for what falls on all of it together
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float n = noise3(vec3(at * 1.7, TIME * 0.35));
	float fine = noise3(vec3(at * 6.0, 4.0));
	float rag = (n - 0.5) * 0.09 + (fine - 0.5) * 0.04;
	float side = max(UV.x, UV.y);
	// the edge itself never wavers: it is what the player goes by
	float edge = smoothstep(0.925, 0.945, side);
	float ink = smoothstep(0.885, 0.92, side + rag * 0.35) * (1.0 - edge);
	float lick = smoothstep(0.72, 0.95, side + rag * 1.6) * (1.0 - edge);
	float run = UV.x + rag;
	float sweep = step(0.001, k) * (1.0 - good) * (1.0 - at_once);
	float fill = mix((1.0 - smoothstep(k - 0.02, k + 0.01, run)) * sweep, k * k * 1.3, at_once);
	float lead = smoothstep(k - 0.16, k - 0.01, run) * (1.0 - smoothstep(k - 0.01, k + 0.015, run)) * sweep;
	float wash = 0.12 + 0.05 * n + fill * (0.13 + 0.16 * n);
	float ember = smoothstep(0.62, 0.8, fine) * fill * 0.35;
	float light = clamp(edge * 0.85 + lick * 0.3 + lead * lead * 0.7 + ember, 0.0, 1.0);
	vec3 c = mix(col.rgb, vec3(1.0), 0.3 * edge + 0.45 * lead * lead);
	float a = clamp(max(wash, light), 0.0, 0.92);
	c = mix(c, col.rgb * 0.12, ink * 0.75);
	a = max(a, ink * 0.55);
	vec3 lit = c * a;
	if (deep > 0.5 && good < 0.5) {
		float rim = smoothstep(0.895, 0.915, side);
		float black = smoothstep(0.83, 0.87, side) * (1.0 - rim);
		float inner = 1.0 - max(rim, black);
		float w = 0.17 + 0.05 * n + fill * (0.2 + 0.12 * n);
		w = clamp(w + lead * lead * 0.5 + ember, 0.0, 0.9);
		a = inner * (1.0 - 0.62 * (1.0 - w)) + black * 0.9 + rim * 0.96;
		lit = inner * mix(col.rgb, vec3(1.0), 0.4 * lead * lead) * w + rim * mix(col.rgb, vec3(1.0), 0.35) * 0.96;
	}
	ALPHA = a * col.a;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = lit * col.a;
}
