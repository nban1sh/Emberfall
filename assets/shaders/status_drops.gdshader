shader_type spatial;
// Blood that falls off a wounded body and spots the ground, and bubbles of poison that rise and pop:
// solid beads, all of them everywhere one MultiMesh. The instance colour is the bead's.
// INSTANCE_CUSTOM: x when it started, y 0 falls or 1 rises, z the height of the ground, w a random number.
render_mode unshaded, cull_back, shadows_disabled;

uniform float now = 0.0;
varying vec3 tint;
varying float wet;   // 1 on a bead in the air, which has a glint

void vertex() {
	tint = COLOR.rgb;
	wet = 0.0;
	float age = now - INSTANCE_CUSTOM.x;
	float rnd = INSTANCE_CUSTOM.w;
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 shape = vec3(0.0);
	vec3 move = vec3(0.0);
	if (age >= 0.0 && INSTANCE_CUSTOM.y < 0.5) {
		const float HANG = 0.12;   // swells on the wound first
		float high = max(at.y - INSTANCE_CUSTOM.z, 0.0);
		float falls = sqrt(high / 4.9);
		float t = age - HANG;
		if (t < falls) {
			move.y = -4.9 * max(t, 0.0) * max(t, 0.0);
			float long = 1.0 + clamp(t * 3.0, 0.0, 0.9);
			wet = 1.0;
			shape = vec3(1.0, long, 1.0) * smoothstep(0.0, HANG, age);
		} else {
			move.y = 0.012 - high;
			float lies = t - falls;
			shape = vec3(1.2 + rnd * 0.8, 0.12, 1.2 + fract(rnd * 7.0) * 0.8) * (0.5 + 0.5 * smoothstep(0.0, 0.08, lies)) * (1.0 - smoothstep(0.8, 1.5, lies));
		}
	} else if (age >= 0.0) {
		wet = 1.0;
		float k = age / (0.7 + 0.5 * rnd);
		move = vec3(sin(age * 5.0 + rnd * 20.0) * 0.05, age * 0.42, cos(age * 4.0 + rnd * 30.0) * 0.05);
		shape = vec3(smoothstep(0.0, 0.3, k) * step(k, 1.0) * (1.0 + 0.5 * smoothstep(0.88, 1.0, k)));
	}
	VERTEX = VERTEX * shape + move / size;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 sky = normalize((VIEW_MATRIX * vec4(0.35, 0.8, 0.45, 0.0)).xyz);
	float lit = clamp(dot(n, sky) * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = tint * (0.55 + 0.7 * lit) + vec3(0.2) * wet * smoothstep(0.93, 0.99, lit);
}
