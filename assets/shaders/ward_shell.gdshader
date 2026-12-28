shader_type spatial;
// The shell round somebody who has a shield that soaks up damage: panes of cut glass with light in the seams
// (style 0, the Arcanist's) or rows of golden scales (style 1, the Cleric's). Clear in front of the body, stronger
// toward the outline. "hit" flares it when it soaks up a blow, "on" builds it pane by pane.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(0.22, 0.52, 1.0, 1.0);
uniform int style = 0;
uniform float on = 0.0;
uniform float hit = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float rim = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float turn = atan(at.x, at.z) / TAU + 0.5;
	float seam = 0.0;
	float id = 0.0;
	float inner = 0.0;
	if (style == 0) {
		vec2 s = vec2(1.0, 1.7320508);
		vec2 p = vec2(turn * 9.0, at.y * 1.65 + 9.0);
		vec2 c1 = floor(p / s) + 0.5;
		vec2 c2 = floor((p - s * 0.5) / s) + 1.0;
		vec2 q1 = p - c1 * s;
		vec2 q2 = p - c2 * s;
		bool first = dot(q1, q1) < dot(q2, q2);
		vec2 q = abs(first ? q1 : q2);
		vec2 c = first ? c1 : c2;
		float d = max(dot(q, s * 0.5), q.x);
		id = hash3(vec3(mod(c.x, 9.0), c.y, 3.0));
		seam = smoothstep(0.445, 0.485, d);
		inner = smoothstep(0.2, 0.5, d);
	} else {
		float row = floor(at.y / 0.36);
		vec2 f = vec2(fract(turn * 11.0 + 0.5 * mod(row, 2.0)) - 0.5, fract(at.y / 0.36));
		float arc = 0.92 * (1.0 - sqrt(max(1.0 - 4.0 * f.x * f.x, 0.0)));
		float d = f.y - arc;
		id = hash3(vec3(floor(turn * 11.0 + 0.5 * mod(row, 2.0)), row, 3.0));
		seam = 1.0 - smoothstep(0.04, 0.11, abs(d));
		inner = d > 0.0 ? 1.0 - smoothstep(0.0, 0.6, d) : 0.25;
	}
	float come = smoothstep(id * 0.7, id * 0.7 + 0.3, on);
	float beat = 0.5 + 0.5 * sin(TIME * 1.6 + id * 20.0);
	float edge = smoothstep(0.1, 0.75, rim);
	float out_ = 1.0 - smoothstep(0.86, 1.0, rim);   // no hard outline
	float a = seam * (0.13 + 0.75 * edge) + inner * edge * 0.3 + edge * edge * 0.16 + beat * beat * edge * 0.12;
	a += hit * (seam * 0.5 + inner * 0.25 * step(0.45, id)) + (1.0 - come) * come * 1.6;
	a = clamp(a, 0.0, 0.95) * out_ * come;
	vec3 c = mix(col.rgb * 0.75, col.rgb, seam);
	c = mix(c, vec3(1.0), clamp(seam * edge * 0.45 + hit * 0.45 * seam + (1.0 - come) * 0.4, 0.0, 0.8));
	a *= 0.62 + 0.38 * max(hit, 1.0 - smoothstep(0.6, 1.0, on));   // quiet while nothing happens: it may stand for half a minute
	ALPHA = a * 0.55;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a * 1.2;
}
