shader_type spatial;
// Ice crystals drawn as one MultiMesh. INSTANCE_CUSTOM: x when the crystal comes (0..1), y a random
// number. "front" sweeps 0..1 and pushes them out of the ground one after another; "melt" sinks them
// again. Solid, with the light inside the ice painted on, so that it shows in the dark crypt.
render_mode unshaded, cull_back, shadows_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 pale : source_color = vec4(0.9, 0.98, 1.0, 1.0);
uniform vec4 body : source_color = vec4(0.36, 0.7, 0.95, 1.0);
uniform vec4 deep : source_color = vec4(0.08, 0.27, 0.55, 1.0);
uniform float front = 1.0;
uniform float melt = 0.0;
uniform float veins = 0.0;   // 1 for real ice: cracks and clouds inside it, frost at its foot
varying float tall;
varying float rnd;
varying vec3 at;

void vertex() {
	rnd = INSTANCE_CUSTOM.y;
	tall = VERTEX.y;
	at = vec3(VERTEX.x * 9.0, VERTEX.y * 4.0, VERTEX.z * 9.0) + rnd * 30.0;
	float since = (front - INSTANCE_CUSTOM.x) * 7.0;
	// the wave lifts them to nearly twice their height as it passes, then they settle
	float up = clamp(since, 0.0, 1.0);
	up = up * (1.0 + 0.9 * sin(clamp(since * 0.45, 0.0, 1.0) * 3.14159));
	float left = clamp(1.0 - melt * (1.3 + rnd * 0.8) + 0.25, 0.0, 1.0);
	VERTEX.y *= up * left;
	VERTEX.xz *= min(up * 2.0, 1.0) * smoothstep(0.0, 0.3, left);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float face = clamp(dot(n, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - face, 2.0);
	vec3 sky = normalize((VIEW_MATRIX * vec4(0.35, 0.8, 0.45, 0.0)).xyz);
	float lit = clamp(dot(n, sky) * 0.5 + 0.5, 0.0, 1.0);
	vec3 c = mix(deep.rgb, body.rgb, clamp(lit * 0.9 + tall * 0.35, 0.0, 1.0));
	c = mix(c, pale.rgb, clamp(rim * 0.55 + smoothstep(0.55, 1.0, tall) * 0.55 + smoothstep(0.82, 0.95, lit) * 0.5, 0.0, 1.0));
	if (veins > 0.0) {
		float cloud = noise3(at * 1.3);
		float crack = 1.0 - smoothstep(0.0, 0.045, abs(noise3(at * vec3(2.2, 1.6, 2.2) + 9.0) - 0.5));
		c = mix(c, deep.rgb * 0.8, smoothstep(0.35, 0.75, cloud) * 0.5 * (1.0 - tall * 0.6));
		c = mix(c, pale.rgb, crack * 0.7 + (1.0 - smoothstep(0.0, 0.22, tall + (cloud - 0.5) * 0.2)) * 0.45);
		c *= 0.72 + 0.4 * smoothstep(0.0, 0.7, tall);
	}
	ALBEDO = c * (0.95 + 0.2 * rnd);
}
