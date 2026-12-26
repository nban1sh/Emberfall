shader_type spatial;
// The wave an enemy's attack sends out: a crest that curls forward and runs from the start of the marked
// area to its end, never past it. style 0 dust and dirt, 1 fire, 2 ghostly light, 3 water, wax or venom.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/attack_shape.gdshaderinc"

uniform vec4 col : source_color = vec4(0.6, 0.5, 0.4, 1.0);
uniform int style = 0;
uniform float tall = 1.5;
varying float along;   // metres sideways, to keep the pattern the same size
varying float rag;

void vertex() {
	float side = UV.y * 2.0 - 1.0;
	float up = UV.x;
	float reach = mix(r0, r1, front);
	float far = width > 0.0 ? 1.0 : max(reach, 1.0);
	along = width > 0.0 ? side * width * 0.5 : side * arc * 0.5 * min(r1, 6.0);
	rag = textureLod(smoke, vec2(along * 0.11 + seed, front * 0.35 + seed), 0.0).r;
	float h = tall * smoothstep(0.0, 0.2, front) * (1.0 - 0.7 * smoothstep(0.6, 1.0, front));
	h *= (0.35 + 1.3 * rag) * (1.0 - smoothstep(0.7, 1.0, shape_side(side)));
	float deep = min(tall * 0.95, reach);
	vec3 p = shape_at(side, max(reach - deep * (1.0 - up), 0.0));
	// the foot hangs below the floor, so that no gap shows on uneven ground
	p.y = h * sin(up * 2.3) - 0.35 * (1.0 - smoothstep(0.0, 0.25, up));
	VERTEX = p;
}

void fragment() {
	float up = UV.x;
	float n = texture(smoke, vec2(along * 0.22 + seed, up * 0.28 - TIME * 0.35)).r;
	float m = texture(smoke, vec2(along * 0.55 - seed, up * 0.7 - TIME * 0.8)).r;
	float foot = smoothstep(0.0, 0.3, up);
	float side = 1.0 - smoothstep(0.75, 1.0, shape_side(UV.y * 2.0 - 1.0));
	float a;
	float solid;
	vec3 c;
	if (style == 0) {
		float body = 1.0 - smoothstep(0.5, 0.95, up + (n - 0.5) * 1.2);
		a = foot * body * 0.8;
		solid = 1.0;
		c = col.rgb * (0.35 + 0.75 * m + 0.35 * up);
	} else if (style == 1) {
		float heat = (1.0 - up) * 0.75 + (n - 0.5) * 1.5 + 0.35 * m;
		a = foot * smoothstep(0.12, 0.45, heat + 0.1) * (1.0 - smoothstep(0.55, 1.0, up + (m - 0.5) * 1.3));
		solid = 0.65;
		c = mix(vec3(0.55, 0.05, 0.01), col.rgb, smoothstep(0.2, 0.55, heat));
		c = mix(c, vec3(1.0, 0.66, 0.2), smoothstep(0.65, 1.1, heat));
	} else if (style == 2) {
		float lip = smoothstep(0.62, 0.9, up) * (1.0 - smoothstep(0.93, 1.0, up));
		float streak = texture(smoke, vec2(along * 0.9 + seed, up * 0.12 - TIME * 0.25)).r;
		a = foot * (0.12 + 0.75 * smoothstep(0.42, 0.75, streak) * (1.0 - up * 0.4)) + lip * (0.35 + 0.5 * n);
		a *= 1.0 - smoothstep(0.96, 1.0, up);
		solid = 0.4;
		c = mix(col.rgb * 0.8, mix(col.rgb, vec3(1.0), 0.65), clamp(lip + smoothstep(0.62, 0.8, streak) * 0.5, 0.0, 1.0));
	} else {
		float foam = smoothstep(0.62, 0.9, up * 0.75 + m * 0.5);
		a = foot * (1.0 - smoothstep(0.75, 1.0, up + (n - 0.5) * 0.7)) * 0.88;
		solid = 1.0;
		c = mix(col.rgb * (0.3 + 0.7 * n), mix(col.rgb, vec3(1.0), 0.6), foam);
	}
	a = clamp(a * side * (1.0 - fade), 0.0, 1.0);
	ALPHA = a * solid;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a;
}
