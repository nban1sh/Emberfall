shader_type spatial;
// Shields that stand round a guarding warrior. style 0: plates of dark iron with a hot rim. 1: a tall shield
// with the flame in its ring of chain. UV runs -1 to 1 over a shield, UV2.x is 1 at its rim.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.42, 0.1, 1.0);
uniform int style = 0;
uniform float on = 0.0;
uniform float hit = 0.0;
varying float mid;

void vertex() {
	mid = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
}

float leaf(vec2 p, float w, float h) {   // a flame's outline: round at the foot, drawn to a point
	float y = clamp(p.y / h, 0.0, 1.0);
	float half_ = w * sqrt(max(y, 0.0)) * pow(1.0 - y, 0.8) * 1.9;
	return (abs(p.x) - half_) * (p.y < 0.0 || p.y > h ? 0.0 : 1.0) + (p.y < 0.0 || p.y > h ? 1.0 : 0.0);
}

void fragment() {
	float e = UV2.x;
	float n = noise3(vec3(UV * vec2(5.0, 7.0), 3.0)) * 0.6 + noise3(vec3(UV * vec2(14.0, 20.0), 9.0)) * 0.4;
	float rim = smoothstep(0.76, 0.8, e);
	float groove = smoothstep(0.7, 0.74, e) * (1.0 - smoothstep(0.76, 0.8, e));
	float lip = smoothstep(0.93, 0.99, e);
	float light = 0.5 + 0.28 * UV.y - 0.2 * UV.x;
	vec3 iron = mix(vec3(0.018, 0.018, 0.026), vec3(0.085, 0.085, 0.11), clamp(light * (0.45 + 0.8 * n), 0.0, 1.0));
	iron = mix(iron, vec3(0.17, 0.165, 0.185) * (0.4 + 0.8 * n) * (0.45 + light * 0.8), rim * 0.8);
	iron *= 1.0 - groove * 0.75;
	float fresh = 1.0 - smoothstep(0.0, 1.0, on);
	float heat = clamp(lip * (0.55 + 0.45 * sin(TIME * 2.2 + UV.y * 3.0) * n) + groove * (0.8 + hit), 0.0, 1.0) + (hit * 0.4 + fresh * 0.4) * n;
	float a = 0.92;
	if (style == 0) {
		float ridge = 1.0 - smoothstep(0.0, 0.07, abs(UV.x));
		iron = mix(iron, vec3(0.16, 0.16, 0.185) * (0.6 + 0.6 * n), ridge * (1.0 - rim) * 0.7);
	} else {
		vec2 p = vec2(UV.x * 0.72, UV.y * 0.875 - 0.12);
		float r = length(p);
		float links = abs(fract(atan(p.x, p.y) / TAU * 12.0) - 0.5);
		float chain = (1.0 - smoothstep(0.028, 0.04, abs(r - 0.4))) * smoothstep(0.06, 0.1, links) + (1.0 - smoothstep(0.01, 0.02, abs(r - 0.4)));
		vec2 f = p + vec2(sin(p.y * 9.0 + TIME * 3.0) * 0.025 * smoothstep(-0.1, 0.4, p.y), 0.24);
		float flame = 1.0 - smoothstep(-0.015, 0.015, leaf(f, 0.17, 0.56));
		float inner = 1.0 - smoothstep(-0.015, 0.015, leaf(f - vec2(0.0, 0.02), 0.08, 0.3));
		heat = max(heat, max(min(chain, 1.0) * 0.75, flame * 0.9 + inner * 0.5));
		a = mix(0.62, 0.94, clamp(rim + groove + flame + chain, 0.0, 1.0));
	}
	vec3 c = mix(iron, col.rgb, clamp(heat, 0.0, 1.0));
	c = mix(c, vec3(1.0, 0.88, 0.62), clamp(heat - 1.0, 0.0, 1.0));
	// what stands between the viewer and the warrior lets the warrior be seen
	a *= mix(1.0, 0.3, smoothstep(0.1, 0.7, VERTEX.z - mid)) * on;
	ALPHA = a;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a;
}
