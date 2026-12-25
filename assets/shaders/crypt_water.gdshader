// Standing flood water in the crypt: a shallow, murky sheet that lets the flagstones through, moves a little,
// throws the fires back in broken streaks and ends in an uneven shore. There is no sky down here to mirror, so
// the painted half-light gives it its cool sheen; without that a smooth dark surface draws as plain black.
// It is see-through and covers whole rooms, so keep it cheap: two looks at one small texture, no screen or depth.
shader_type spatial;
render_mode blend_mix, diffuse_lambert;

#include "res://assets/shaders/crypt_light.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float wander = 1.0;              // how far the noise eats into the shore: none where a basin gives it its shape
uniform vec4 murk : source_color = vec4(0.13, 0.19, 0.20, 1.0);
uniform vec4 sheen : source_color = vec4(0.58, 0.74, 0.78, 1.0);

varying vec2 wp;       // in the world

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float broad = texture(noise_tex, wp * 0.034).r;
	float fine = texture(noise_tex, wp * 0.11 + vec2(TIME * 0.006, TIME * -0.004)).r;

	// UV.x is the depth (crypt_props.gd _water). On a flat floor it is how far in from the sheet's edge we are, and
	// the shore wanders in from there so that the straight edge itself is never seen.
	float deep = UV.x - wander * (0.15 + smoothstep(0.25, 0.75, broad) * 2.0 + (fine - 0.5) * 0.7);
	float body = smoothstep(0.0, 0.9, deep);
	float lip = smoothstep(0.0, 0.12, deep) * (1.0 - smoothstep(0.12, 0.45, deep));

	// Slow crossing ripples, bent by the noise so that they don't run in rows.
	vec2 q = wp + (vec2(broad, fine) - 0.5) * 5.0;
	vec2 tilt = vec2(
		sin(q.x * 2.3 + q.y * 0.9 + TIME * 0.9) * 0.030 + sin(q.y * 5.1 - q.x * 3.3 - TIME * 1.4) * 0.022,
		cos(q.y * 2.0 - q.x * 1.1 + TIME * 0.8) * 0.030 + cos(q.x * 4.7 + q.y * 3.9 + TIME * 1.3) * 0.022);
	vec3 n = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float crest = smoothstep(0.025, 0.075, tilt.x + tilt.y + (fine - 0.5) * 0.08);
	ALBEDO = murk.rgb;
	EMISSION = half_light(murk.rgb, n) + half_light(sheen.rgb, n) * (glance * 0.6 + crest * 0.22 + lip * 0.25);
	ALPHA = smoothstep(0.0, 0.12, deep) * mix(0.30, 0.62, body) + glance * 0.25 * body;
	ROUGHNESS = 0.16;
	SPECULAR = 0.7;
}
