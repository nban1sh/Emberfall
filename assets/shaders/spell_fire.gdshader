shader_type spatial;
// A ball of fire. In flight it points along -Z and trails tongues of flame behind it; as a blast it
// swells and burns away through the holes that "burnt" opens. Solid, so it costs little to draw.
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 hot : source_color = vec4(1.0, 0.86, 0.42, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.4, 0.06, 1.0);
uniform vec4 deep : source_color = vec4(0.5, 0.05, 0.01, 1.0);
uniform float tail = 1.6;    // how far the flames stream out behind, in radii
uniform float rough = 0.25;  // how ragged the surface is
uniform float burnt = 0.0;   // 0 whole, 1 all burnt away
uniform float seed = 0.0;
varying vec3 at;
varying float back;

void vertex() {
	vec3 n = normalize(VERTEX + vec3(0.0, 1e-5, 0.0));
	back = max(n.z, 0.0);
	float t = TIME * 5.0 + seed;
	float a = noise3(n * 2.6 + vec3(seed, 0.0, -t));
	VERTEX += n * (a - 0.4) * rough;
	VERTEX.z += tail * back * back * (0.35 + a);
	VERTEX.xy *= 1.0 - 0.35 * back * min(tail, 1.0);
	at = VERTEX;
}

void fragment() {
	float t = TIME * 3.2 + seed;
	vec3 p = at * vec3(2.6, 2.6, 1.7) + vec3(seed, -t * 0.35, -t);
	float n = noise3(p) * 0.65 + noise3(p * 2.3 + 3.7) * 0.35;
	// the tail and a dying blast break up into tongues
	float gone = max(burnt * 1.15, back * min(tail, 1.0) * 0.62);
	if (n < gone) {
		discard;
	}
	float face = abs(dot(normalize(NORMAL), VIEW));
	float heat = clamp(n * 1.1 + face * 0.75 - 0.36 - back * 0.3 - burnt * 0.45, 0.0, 1.0);
	vec3 c = mix(deep.rgb, mid.rgb, smoothstep(0.08, 0.42, heat));
	c = mix(c, hot.rgb * 1.5, smoothstep(0.45, 0.85, heat));
	ALBEDO = c * 1.25;
}
