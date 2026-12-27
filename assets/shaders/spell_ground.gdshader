shader_type spatial;
// A wave running out over the ground: UV.x is the distance from the middle (0..1), UV.y the angle.
// style 0 frost creeping behind a bright edge, 1 embers and scorched cracks, 2 soft light,
// 3 cracks that run outward with light in them, 4 broken paving with heat dying down in the gaps.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0);
uniform vec4 edge : source_color = vec4(1.0);
uniform int style = 0;
uniform float front = 0.0;  // how far the wave has come
uniform float fade = 0.0;   // 0 fresh, 1 gone
uniform float size = 7.0;   // radius in metres, to keep the pattern the same size
varying vec3 at;

void vertex() {
	at = vec3(sin(UV.y * TAU) * UV.x * size, 0.0, cos(UV.y * TAU) * UV.x * size);
}

// Broken plates: x is how far p is from the nearest gap, y a random number for the plate it is on.
vec2 plates(vec2 p) {
	vec2 cell = floor(p);
	float near = 9.0;
	float next = 9.0;
	float id = 0.0;
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 c = cell + vec2(float(i), float(j));
			vec2 q = c + vec2(hash3(vec3(c, 1.0)), hash3(vec3(c, 2.0))) - p;
			float d = dot(q, q);
			if (d < near) {
				next = near;
				near = d;
				id = hash3(vec3(c, 5.0));
			} else {
				next = min(next, d);
			}
		}
	}
	return vec2(sqrt(next) - sqrt(near), id);
}

void fragment() {
	float r = UV.x;
	float n = noise3(at * 1.4) * 0.6 + noise3(at * 4.1 + 5.0) * 0.4;
	float rr = r + (n - 0.5) * 0.12;
	float behind = 1.0 - smoothstep(front - 0.03, front, rr);
	float band = behind * smoothstep(front - 0.28, front, rr) * (1.0 - smoothstep(0.85, 1.0, front) * 0.6);
	float rim = 1.0 - smoothstep(0.86, 1.0, r);
	float a = 0.0;
	vec3 c = col.rgb;
	float glow = 0.0;
	if (style == 0) {
		float fine = noise3(at * 9.0 + 11.0);
		float vein = 1.0 - smoothstep(0.0, 0.05, abs(n - 0.5));
		float rime = smoothstep(0.3, 0.8, n * 0.6 + fine * 0.4);
		a = behind * (0.3 + 0.45 * rime + vein * 0.12);
		c = mix(col.rgb * (0.75 + 0.3 * fine), edge.rgb, clamp(rime * 0.75 + vein * 0.25 + band, 0.0, 1.0));
		glow = 0.25;
	} else if (style == 1) {
		float crack = 1.0 - smoothstep(0.0, 0.1, abs(n - 0.48));
		float beat = 0.7 + 0.3 * sin(TIME * 6.0 + n * 20.0);
		a = behind * (0.55 - 0.3 * r);
		c = mix(vec3(0.05, 0.02, 0.01), col.rgb, clamp(crack * beat + band, 0.0, 1.0));
		glow = 0.5 * crack + band;
	} else if (style == 3) {
		// jagged spokes, some of them short, that narrow as they run out
		float along = r * size * 1.9;
		float bend = abs(fract(along) - 0.5) * (noise3(vec3(floor(along), 2.0, 7.0)) - 0.2) * 1.3;
		float turn = UV.y * 11.0 + bend / (0.6 + along * 0.5) + (noise3(vec3(along * 0.4, floor(UV.y * 11.0) * 3.1, 2.0)) - 0.5) * 0.7;
		float spoke = abs(fract(turn) - 0.5) * 2.0;
		float len = 0.55 + 0.45 * noise3(vec3(floor(turn) * 5.3, 1.0, 4.0));
		float arc = max(spoke * r * size * 0.285, 0.0);
		float wide = 0.11 * (1.0 - smoothstep(0.1, len, r)) * smoothstep(0.0, 0.03, r) * step(UV.y, 1.0);
		float gap = (1.0 - smoothstep(wide * 0.7, wide + 0.02, arc)) * step(0.004, wide) * behind;
		float core = (1.0 - smoothstep(0.0, wide * 0.45 + 0.004, arc)) * step(0.004, wide) * behind;
		band *= 0.45;
		a = max(gap * 0.95, behind * 0.12 * (1.0 - r));
		c = mix(vec3(0.03, 0.02, 0.015), mix(col.rgb, edge.rgb, core * core * 0.5) * 1.2, core * (1.0 - fade));
		glow = core;
	} else if (style == 4) {
		vec2 g = plates(at.xz * 1.15 + (n - 0.5) * 0.5 + 20.0);
		float reach = 1.0 - smoothstep(0.45, 0.95, r + (g.y - 0.5) * 0.5);
		float wide = (0.05 + 0.16 * (1.0 - r)) * reach;
		float gap = (1.0 - smoothstep(wide * 0.7, wide + 0.03, g.x)) * step(0.01, wide) * behind;
		float core = (1.0 - smoothstep(0.0, wide * 0.55 + 0.005, g.x)) * step(0.01, wide) * behind;
		// the heat goes first, from the outside in; the cracks stay a little longer
		float heat = core * clamp(1.25 - r * 0.7 - fade * 2.4 + (n - 0.5) * 0.6, 0.0, 1.0);
		band *= 0.35;
		a = max(gap * 0.95, behind * reach * (0.12 + 0.3 * g.y * g.y));
		c = mix(vec3(0.02, 0.015, 0.015), col.rgb, smoothstep(0.05, 0.5, heat));
		c = mix(c, edge.rgb, smoothstep(0.65, 1.1, heat));
		glow = heat;
	} else {
		a = behind * 0.16 * (0.6 + 0.8 * n);
		glow = 0.7;
	}
	a = clamp(a + band * 0.75, 0.0, 0.92) * rim * (1.0 - fade);
	c = mix(c, edge.rgb, band * 0.8);
	ALPHA = a * (1.0 - 0.6 * glow * band);
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a;
}
