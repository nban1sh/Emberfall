shader_type spatial;
// The Ember Forge's coals and crystals: grey paint in vertex colour, lit from within in the ember's
// colour, or dead stone while lit is 0.
render_mode unshaded, shadows_disabled;

uniform vec4 col : source_color = vec4(1.0);
uniform float lit = 0.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float up = 0.55 + 0.45 * clamp(dot(NORMAL, normalize((VIEW_MATRIX * vec4(0.2, 1.0, 0.3, 0.0)).xyz)), 0.0, 1.0);
	float breath = 0.82 + 0.18 * sin(TIME * 1.7 + at.x * 5.0 + at.y * 7.0 + at.z * 4.0);
	vec3 dead = vec3(0.05, 0.047, 0.045) * (0.5 + COLOR.r) * up;
	// max(): MSAA can pull vertex colour a hair below 0, and pow of a negative base gives NaN
	// (black on Low, a white blob with glow on).
	vec3 hot = (col.rgb * col.rgb * (0.12 + 1.1 * COLOR.r) + vec3(0.25) * pow(max(COLOR.r, 0.0), 4.0) * up) * breath;
	ALBEDO = mix(dead, hot, lit);
}
