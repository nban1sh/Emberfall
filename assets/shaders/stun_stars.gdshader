shader_type spatial;
// Three pale streaks of light chasing each other round a stunned head, in one draw.
// UV: across a streak's head (-1 to 1), or along its tail (0 at the head, 1 at its end) and over it (-1 to 1).
// UV2: where on the ring (0 to 1), and 1 for a tail.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

varying float kind;
varying float which;

void vertex() {
	kind = UV2.y;
	which = floor(UV2.x * 3.0 + 0.01);
	float s = length(MODEL_MATRIX[1].xyz);
	float a = (UV2.x - UV.x * kind * 0.3) * TAU + TIME * 4.2;
	// the ring rocks as it turns, like a coin about to fall over
	vec3 on = vec3(cos(a), 0.0, sin(a));
	on.y = 0.2 * sin(a + TIME * 1.1) + 0.06 * sin(TIME * 5.0 + which * 2.0) * (1.0 - UV.x * kind);
	vec3 v = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + on * 0.4 * s, 1.0)).xyz;
	if (kind < 0.5) {
		float t = 0.35 * sin(TIME * 4.0 + which * 2.1);
		v.xy += mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * UV * 0.08 * s;
		v -= normalize(v) * 0.02 * s;
	} else {
		v.y += UV.y * 0.035 * s * (1.0 - UV.x);
	}
	VERTEX = v;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float a = 0.0;
	if (kind > 0.5) {
		float y = abs(UV.y);
		a = smoothstep(0.0, 0.12, UV.x) * (1.0 - UV.x) * (1.0 - y * y);
	} else {
		a = pow(clamp(1.0 - length(UV), 0.0, 1.0), 2.0);
	}
	ALPHA = a * 0.6;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = vec3(1.0, 0.95, 0.82) * a;
}
