shader_type spatial;
// What an attack leaves burning or standing on the floor. UV.x: 0 in the middle to 1 at the rim.
// style 0 a liquid (water, wax), 1 burning slag under a black crust.
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec4 col : source_color = vec4(1.0, 0.4, 0.1, 1.0);
uniform float life = 1.0;
uniform float radius = 3.0;
uniform float seed = 0.0;
uniform int style = 0;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform sampler2D smoke : repeat_enable, filter_linear_mipmap;

void fragment() {
	vec2 at = UV2 * radius;
	float n = texture(smoke, at * 0.09 + seed).r;
	float d = UV.x + (n - 0.5) * 0.28;
	float body = 1.0 - smoothstep(0.86, 0.95, d);
	float rim = smoothstep(0.62, 0.9, d) * body;
	if (style == 1) {
		float crust = texture(cells, at * 0.13 + seed + TIME * 0.004).r;
		float crack = 1.0 - smoothstep(0.05, 0.3, crust);
		float beat = 0.75 + 0.25 * sin(TIME * 2.4 + n * 22.0);
		ALBEDO = mix(vec3(0.05, 0.015, 0.008), col.rgb, clamp(crack * beat + rim * 0.55, 0.0, 1.0));
		ALBEDO = mix(ALBEDO, vec3(1.0, 0.8, 0.38), crack * crack * 0.55 * beat);
		ALPHA = body * 0.9 * life;
	} else {
		float m = texture(smoke, at * 0.16 - seed + vec2(TIME * 0.025, TIME * 0.017)).r;
		float ripple = smoothstep(0.03, 0.0, abs(m - 0.5)) + smoothstep(0.62, 0.7, m) * 0.5;
		ALBEDO = mix(col.rgb * (0.35 + 0.5 * n), mix(col.rgb, vec3(1.0), 0.5), clamp(ripple * 0.6 + rim * 0.5, 0.0, 1.0));
		ALPHA = body * (0.62 + 0.25 * rim) * life;
	}
}
