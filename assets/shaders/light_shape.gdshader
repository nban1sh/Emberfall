shader_type spatial;
// Things made of light: wings, a hammer. UV runs -1 to 1 over each feather or face, UV2.x says when it comes (0..1).
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.76, 0.3, 1.0);
uniform float on = 0.0;    // 0 to 1: one part after another
uniform float die = 0.0;   // 1: burnt away
uniform float solid = 0.7;
uniform float closed = 0.0;   // 1 for a solid thing, whose far side is not drawn
varying vec3 at;
varying vec3 way;

void vertex() {
	at = VERTEX;
	way = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float turned = dot(normalize(way + vec3(0.0, 0.0, 1e-5)), VIEW);
	if (closed > 0.5 && turned < 0.0) {
		discard;
	}
	float e = max(abs(UV.x), abs(UV.y));
	float here = smoothstep(0.0, 0.25, on * 1.25 - UV2.x);
	float n = noise3(at * 4.0) * 0.6 + noise3(at * 13.0) * 0.4;
	float gone = die * 1.15 - 0.1;
	float keep = smoothstep(gone, gone + 0.05, n);
	float lip = keep * (1.0 - smoothstep(gone + 0.05, gone + 0.16, n)) * step(0.01, die);
	float rim = smoothstep(0.72, 0.95, e);
	float rib = 1.0 - smoothstep(0.03, 0.12, abs(UV.x));
	float barb = smoothstep(0.35, 0.7, noise3(vec3(abs(UV.x) * 2.0 - UV.y * 6.0, UV2.x * 40.0, 2.0)));
	float a = clamp(0.34 + 0.22 * barb + rim * 0.5 + rib * 0.25 + lip, 0.0, 1.0) * here * keep;
	vec3 c = mix(col.rgb * 0.62, col.rgb, clamp(barb * 0.5 + n * 0.4, 0.0, 1.0));
	c = mix(c, vec3(1.0, 0.95, 0.8), clamp(rim * 0.6 + rib * 0.25 + lip + (1.0 - here) * 0.6, 0.0, 1.0));
	if (closed > 0.5) {
		// worked gold: each face its own shade, light only along the edges
		vec3 up = (VIEW_MATRIX * vec4(0.3, 0.9, 0.3, 0.0)).xyz;
		float lit = clamp(dot(normalize(way), normalize(up)) * 0.5 + 0.5, 0.0, 1.0);
		c = mix(col.rgb * (0.18 + 0.75 * lit) * (0.75 + 0.5 * n), vec3(1.0, 0.93, 0.7), smoothstep(0.8, 0.97, e) * 0.85 + lip * 0.5);
		a = here * keep;
	}
	ALPHA = a * solid;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a * 1.1;
}
