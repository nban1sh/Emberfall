shader_type spatial;
// Rings painted on the ground round somebody or something, all on one flat square (UV2 runs -1 to 1).
// style 0: the ring under the target, with four claws. 1: a chain. 2: the edge of a trap. 3: where you clicked.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.25, 0.2, 1.0);
uniform int style = 0;
uniform float turn = 0.0;     // radians a second
uniform float thick = 0.06;   // of the ring, as a share of its radius
uniform float links = 9.0;    // pairs of links in the chain
uniform float fade = 0.0;
varying vec2 p;

void vertex() {
	p = UV2;
	// a little toward the viewer, so that uneven ground doesn't bite into it
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = v - normalize(v) * 0.14;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

float band(float d, float w, float soft) {
	return 1.0 - smoothstep(w - soft, w + soft, abs(d));
}

void fragment() {
	float r = length(p);
	float soft = max(fwidth(r), 0.004);
	float ang = atan(p.x, p.y) + TIME * turn;
	float share = ang / TAU;
	vec2 dir = vec2(sin(ang), cos(ang));
	float n = noise3(vec3(dir * 3.2, 1.0)) * 0.6 + noise3(vec3(dir * 9.0, r * 9.0)) * 0.4;
	float body = 0.0;
	float ink = 0.0;
	float glow = 0.0;
	float bright = 0.0;
	if (style == 1) {
		// links lying flat and links seen from the side, by turns
		float u = fract(share * links) - 0.5;
		float len = TAU * 0.78 / links;
		float v = r - 0.78;
		vec2 q = vec2(abs(u) * len, v);
		float flat_ = length(vec2(max(q.x - len * 0.13, 0.0), q.y)) - len * 0.2;
		float loop = abs(flat_) - len * 0.05;
		vec2 s = vec2((0.5 - abs(u)) * len, v);
		float bar = length(vec2(max(s.x - len * 0.17, 0.0), s.y)) - len * 0.07;
		float d = min(loop, bar);
		body = 1.0 - smoothstep(-soft, soft, d);
		ink = 1.0 - smoothstep(len * 0.03 - soft, len * 0.05 + soft, d);
		bright = smoothstep(0.0, -len * 0.05, d) * (0.45 + 0.55 * smoothstep(-0.03, 0.05, v)) * (0.6 + 0.6 * n);
		glow = (1.0 - smoothstep(0.0, 0.2, abs(v))) * 0.22;
	} else if (style == 3) {
		// a ring that stays, with four arrowheads that nod toward the middle
		float nod = 0.07 * sin(TIME * 6.0);
		vec2 q = abs(p);
		q = q.x > q.y ? q : q.yx;
		q.x -= nod;
		float tip = max(q.y - (q.x - 0.44) * 0.55, max(0.44 - q.x, q.x - 0.82 + q.y * 0.5));
		float ring = abs(r - 0.82) - thick * (0.8 + 0.4 * n);
		float d = min(tip, ring);
		body = 1.0 - smoothstep(-soft, soft, d);
		ink = 1.0 - smoothstep(0.06 - soft, 0.06 + soft, d);
		bright = 0.2 + 0.3 * n;
		glow = (1.0 - smoothstep(0.5, 1.0, r)) * 0.2;
	} else {
		float at = style == 0 ? 0.8 : 1.0 - thick * 1.6;
		float w = thick * (0.45 + 0.75 * n);
		float gap = style == 2 ? smoothstep(0.3, 0.42, noise3(vec3(dir * 5.0, 8.0))) : 1.0;
		float d = r - at;
		body = band(d, w, soft) * gap;
		ink = band(d, w + thick * 0.45, soft) * gap;
		if (style == 0) {
			// claws on the outside that hook inward
			float u = (fract(share * 4.0) - 0.5) * TAU / 4.0;
			float k = clamp((r - 0.62) / 0.36, 0.0, 1.0);
			float claw = abs(u * r + (1.0 - k) * 0.07) - 0.085 * k * (1.0 - smoothstep(0.86, 1.0, k));
			float in_ = step(0.62, r) * step(r, 0.98);
			body = max(body, (1.0 - smoothstep(-soft, soft, claw)) * in_);
			ink = max(ink, (1.0 - smoothstep(0.02, 0.02 + soft * 2.0, claw)) * in_);
		}
		bright = (0.25 + 0.6 * n) * (1.0 - smoothstep(0.0, w + 0.001, abs(d)));
		glow = exp(-abs(d) * 14.0) * 0.4 * gap + (style == 0 ? 0.08 * (1.0 - smoothstep(0.6, 0.8, r)) : 0.0);
	}
	float edge = 1.0 - smoothstep(0.94, 1.0, r);
	vec3 c = mix(col.rgb * (0.75 + 0.35 * n), vec3(1.0), clamp(bright, 0.0, 1.0) * 0.5);
	float solid = max(body, ink * 0.7);
	vec3 lit = c * body + col.rgb * 0.08 * max(solid - body, 0.0) + col.rgb * glow * (1.0 - solid);
	float on = col.a * (1.0 - fade) * edge;
	ALPHA = clamp(solid + glow * 0.3 * (1.0 - solid), 0.0, 1.0) * on;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = lit * on;
}
