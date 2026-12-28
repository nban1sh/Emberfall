shader_type spatial;
// The Cleric's light on one standing card. style 0: shafts that come down on somebody, around one hot lance.
// 1: strands that wind up round somebody. UV.y runs from 0 at the top to 1 at the foot.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"
#include "res://assets/shaders/spell_card.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.8, 0.36, 1.0);
uniform int style = 0;
uniform float go = 0.0;     // 0 to 1: the shafts come down, or the strands climb
uniform float fade = 0.0;   // 0 fresh, 1 gone
uniform float seed = 0.0;
uniform float tall = 3.0;   // height in metres

void vertex() {
	VERTEX = stand(VERTEX, MODEL_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float a = 0.0;
	float hot = 0.0;
	if (style == 0) {
		for (int i = 0; i < 7; i++) {
			float r1 = hash3(vec3(float(i) + 1.0, seed, 1.0));
			float r2 = hash3(vec3(float(i) + 1.0, seed, 2.0));
			float at = ((float(i) + r1) / 7.0 - 0.5) * 1.5 * (0.5 + 0.5 * up);
			float w = mix(0.025, 0.1, r2) * (0.6 + 0.6 * up);
			float stay = smoothstep(fade * 1.4 - 0.35, fade * 1.4, r1);
			float d = abs(x - at) / w;
			float ray = exp(-d * d) * (0.25 + 0.4 * r2) * stay;
			a += ray * (0.6 + 0.5 * noise3(vec3(up * 3.0 + TIME * 3.0, float(i) * 7.0, seed))) * smoothstep(0.0, 0.1 + 0.2 * r1, up);
		}
		float n = noise3(vec3(up * tall * 1.6 + TIME * 7.0, seed, 3.0));
		float w = 0.13 * (0.75 + 0.5 * n) * smoothstep(-0.02, 0.16, up) * (1.0 - fade);
		float lance = 1.0 - smoothstep(w * 0.55, w + 0.015, abs(x));
		a += exp(-abs(x) * 5.5) * 0.4 * (1.0 - fade);
		a = max(a, lance);
		hot = lance * (1.0 - smoothstep(0.0, w * 0.9 + 0.001, abs(x)) * 0.7);
		a *= (1.0 - smoothstep(0.45, 1.0, up)) * smoothstep(1.0 - go - 0.05, 1.0 - go + 0.02, up);
	} else {
		float head = go * 1.75;
		for (int i = 0; i < 4; i++) {
			float r1 = hash3(vec3(float(i) + 1.0, seed, 1.0));
			float ang = up * tall * 1.5 + TIME * 1.4 + float(i) * TAU / 4.0 + seed;
			float at = sin(ang) * (0.8 - 0.4 * up) + (noise3(vec3(up * 4.0 - TIME, float(i) * 5.0, seed)) - 0.5) * 0.22;
			float near = 0.5 + 0.5 * cos(ang);
			float since = head - up - r1 * 0.3;
			float on = smoothstep(0.0, 0.06, since) * (1.0 - smoothstep(0.35, 0.95, since));
			float w = (0.025 + 0.06 * near) * on * (1.0 - fade * 0.7) * (1.0 - up * 0.5);
			float d = abs(x - at);
			float strand = (1.0 - smoothstep(w * 0.4, w + 0.012, d)) * step(0.002, w);
			float shine = strand * (0.35 + 0.65 * near);
			a = max(a, shine);
			a += exp(-d * 11.0) * 0.16 * on * near;
			hot = max(hot, shine * (1.0 - smoothstep(0.0, w * 0.6 + 0.001, d)) * smoothstep(0.5, 0.0, since) * near);
		}
		a *= smoothstep(0.0, 0.05, up) * (1.0 - smoothstep(0.8, 1.0, up)) * (1.0 - fade);
	}
	a = clamp(a, 0.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, abs(x)));
	ALPHA = a * 0.65;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(col.rgb, vec3(1.0, 0.97, 0.88), clamp(hot, 0.0, 1.0) * 0.85) * a * 1.15;
}
