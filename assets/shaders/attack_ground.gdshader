shader_type spatial;
// What an enemy's attack does to the floor it covers, one layer, inside the marked area only.
// style 0 broken stone with light in the cracks, 1 burnt ground that glows and cools, 2 veins of light,
// 3 a splash, 4 a web, 5 grooves cut by a swing, 6 a soft ripple, 7 the sweep of a swing (hung in the air).
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/attack_shape.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform int style = 0;
varying vec2 at;

void vertex() {
	vec3 p = shape_at(UV.y * 2.0 - 1.0, mix(r0, r1, UV.x));
	at = p.xz;
	VERTEX.x = p.x;
	VERTEX.z = p.z;
}

void fragment() {
	float run = UV.x;
	float side = shape_side(UV.y * 2.0 - 1.0);
	float n = texture(smoke, at * 0.09 + seed).r;
	float come = 1.0 - smoothstep(front - 0.05, front, run);
	float lead = come * smoothstep(front - 0.3, front, run) * (1.0 - smoothstep(0.85, 1.1, front));
	float rim = 1.0 - smoothstep(0.8, 1.0, max(run, side) + (n - 0.5) * 0.25);
	float a = 0.0;
	float solid = 1.0;
	vec3 c = col.rgb;
	if (style <= 2) {
		float big = texture(cells, at * 0.075 + seed).r;
		float fine = texture(cells, at * 0.21 - seed).r;
		float thin = style == 2 ? 0.05 : (style == 1 ? 0.085 : 0.11);
		thin *= 1.0 - 0.55 * run;
		float gap = max(1.0 - smoothstep(thin * 0.5, thin, big), 0.7 * (1.0 - smoothstep(thin * 0.3, thin * 0.8, fine)));
		float core = 1.0 - smoothstep(0.0, thin * 0.5, big);
		float cool = clamp(1.0 - fade * 1.5, 0.0, 1.0);
		if (style == 0) {
			a = max(gap * 0.92, 0.22 * n);
			c = mix(vec3(0.025, 0.02, 0.018), col.rgb * 1.1, core * cool * 0.85);
			c = mix(c, col.rgb, lead * 0.35);
		} else if (style == 1) {
			float beat = 0.75 + 0.25 * sin(TIME * 5.0 + n * 25.0);
			a = 0.62 + 0.3 * gap;
			c = mix(vec3(0.03, 0.014, 0.008), col.rgb * 0.9, clamp(gap * beat * cool + lead * 0.8, 0.0, 1.0));
			c = mix(c, vec3(1.0, 0.7, 0.25), core * cool * cool * 0.5);
		} else {
			a = clamp(gap * 0.9 + 0.16 * n + lead * 0.6, 0.0, 1.0);
			solid = 0.35;
			c = mix(col.rgb, vec3(1.0), core * 0.45 + lead * 0.2);
		}
	} else if (style == 3) {
		float wet = smoothstep(0.02, 0.1, n - 0.18 - 0.42 * smoothstep(0.35, 1.0, max(run, side * 0.8)));
		float shine = smoothstep(0.6, 0.72, texture(smoke, at * 0.23 - seed + TIME * 0.03).r);
		a = wet * 0.85;
		c = mix(col.rgb * (0.3 + 0.6 * n), mix(col.rgb, vec3(1.0), 0.55), shine * 0.7 + lead * 0.4);
	} else if (style == 4) {
		float r = length(at);
		float turn = atan(at.x, at.y) * 11.0 / TAU + seed;
		float spoke = abs(fract(turn) - 0.5);
		float strand = 1.0 - smoothstep(0.02, 0.045, (0.5 - spoke) * r * 0.57);
		float hoop = r * 2.6 + 0.9 * spoke * spoke * 4.0 * 0.4 + n * 0.5;
		strand = max(strand, 1.0 - smoothstep(0.05, 0.13, abs(fract(hoop) - 0.5)));
		a = clamp(strand * 0.85 + 0.1 * n, 0.0, 1.0);
		c = col.rgb * (0.65 + 0.4 * n);
	} else if (style == 5) {
		float s = UV.y;
		float across = width > 0.0 ? at.x * 1.3 : mix(r0, r1, run) * 1.05;
		float with = width > 0.0 ? at.y : (UV.y * 2.0 - 1.0) * arc * r1 * 0.3;
		float cut = texture(smoke, vec2(floor(across) * 0.37 + seed, with * 0.05)).r;
		float line = abs(fract(across + 0.12 * sin(with * 0.8 + seed * 9.0)) - 0.5);
		float w = 0.3 * smoothstep(0.4, 0.62, cut) * (0.55 + 0.9 * texture(smoke, at * 0.5 + seed).r);
		come = width > 0.0 ? come : 1.0 - smoothstep(front - 0.05, front, s);
		a = (1.0 - smoothstep(w * 0.55, w + 0.001, line)) * step(0.01, w) * smoothstep(0.15, 0.4, run) * 0.9;
		// a dark cut with a pale broken lip
		c = mix(vec3(0.02, 0.015, 0.013), vec3(0.3, 0.26, 0.22), smoothstep(w * 0.45, w * 0.8 + 0.001, line) * 0.7);
	} else if (style == 6) {
		float band = smoothstep(front - 0.45, front - 0.04, run) * (1.0 - smoothstep(front - 0.04, front, run));
		a = band * band * (0.45 + 0.7 * n);
		solid = 0.3;
		c = mix(col.rgb, vec3(1.0), band * band * 0.35);
		come = 1.0;
		rim = 1.0 - smoothstep(0.94, 1.0, run);
	} else {
		float s = UV.y;
		float tail = smoothstep(front - 0.75, front, s) * (1.0 - smoothstep(front - 0.02, front, s));
		float streak = texture(smoke, vec2(run * 1.6 + seed, s * 0.35)).r;
		float body = smoothstep(0.3, 0.92, run) * (1.0 - smoothstep(0.95, 1.0, run));
		a = tail * tail * body * smoothstep(0.25, 0.7, streak + 0.35 * run) * (1.0 - smoothstep(0.75, 1.0, side));
		solid = 0.35;
		c = mix(col.rgb, vec3(1.0), clamp(tail * tail * run * 0.7, 0.0, 1.0));
		come = 1.0;
		rim = 1.0;
	}
	a = clamp(a * come * rim * (1.0 - fade), 0.0, 1.0);
	ALPHA = a * solid;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a;
}
