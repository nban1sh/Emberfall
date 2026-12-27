shader_type spatial;
// Three painted stars going round a stunned head, each with a tail of light behind it, in one draw.
// UV: across a star (-1 to 1), or along a tail (0 at the star, 1 at its end) and over it (-1 to 1).
// UV2: where on the ring (0 to 1), and 1 for a tail.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec4 hot : source_color = vec4(1.0, 0.93, 0.55, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.62, 0.12, 1.0);
uniform vec4 ink : source_color = vec4(0.27, 0.08, 0.02, 1.0);
varying float kind;
varying float which;

void vertex() {
	kind = UV2.y;
	which = floor(UV2.x * 3.0 + 0.01);
	float s = length(MODEL_MATRIX[1].xyz);
	float a = (UV2.x - UV.x * kind * 0.26) * TAU + TIME * 3.4;
	// the ring rocks as it turns, like a coin about to fall over
	vec3 on = vec3(cos(a), 0.0, sin(a));
	on.y = 0.2 * sin(a + TIME * 1.1) + 0.06 * sin(TIME * 5.0 + which * 2.0) * (1.0 - UV.x * kind);
	vec3 v = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + on * 0.4 * s, 1.0)).xyz;
	if (kind < 0.5) {
		float t = 0.35 * sin(TIME * 4.0 + which * 2.1);
		v.xy += mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * UV * 0.23 * s;
		v -= normalize(v) * 0.02 * s;
	} else {
		v.y += UV.y * 0.085 * s * (1.0 - UV.x);
	}
	VERTEX = v;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

// distance to a five-pointed star, points r from the middle
float star(vec2 p, float r, float rf) {
	const vec2 k1 = vec2(0.809016994375, -0.587785252292);
	const vec2 k2 = vec2(-0.809016994375, -0.587785252292);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

void fragment() {
	if (kind > 0.5) {
		float y = abs(UV.y);
		float a = (1.0 - UV.x) * (1.0 - UV.x) * (1.0 - y * y);
		ALPHA = a * 0.55;
		ALBEDO = mix(mid.rgb, hot.rgb, (1.0 - y) * (1.0 - UV.x)) * a;
	} else {
		float d = star(UV, 0.62, 0.48) - 0.07;
		float soft = max(fwidth(UV.x), 0.01);
		float line = 1.0 - smoothstep(0.1 - soft, 0.1 + soft, d);
		float body = 1.0 - smoothstep(-soft, soft, d);
		float glow = pow(clamp(1.0 - length(UV), 0.0, 1.0), 2.0) * 0.5;
		vec3 c = mix(mid.rgb, hot.rgb, smoothstep(-0.55, 0.45, UV.y + UV.x * -0.3));
		c = mix(c, vec3(1.0), smoothstep(-0.12, -0.3, d) * 0.55);
		c = mix(ink.rgb, c * 1.1, body);
		ALPHA = clamp(line + glow * 0.4 * (1.0 - line), 0.0, 1.0);
		ALBEDO = c * line + mid.rgb * glow * (1.0 - line);
	}
	PREMUL_ALPHA_FACTOR = 1.0;
}
