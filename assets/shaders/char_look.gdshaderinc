// Shared lighting for every character, creature and monster, so models from different packs sit
// together. Soft wrap light with a gentle step toward bands, a soft rim, no hard highlights.
// Settings come from data/art.json "char_style" through scripts/char_style.gd.

uniform float band_count = 3.0;
uniform float band_strength : hint_range(0.0, 1.0) = 0.35;
uniform float wrap : hint_range(0.0, 1.0) = 0.35;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.18;
uniform float rim_power = 3.0;
uniform float spec_strength : hint_range(0.0, 1.0) = 0.08;

void light() {
	float nl = dot(NORMAL, LIGHT);
	float att = clamp(ATTENUATION, 0.0, 1.0);
	float d = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float x = d * band_count;
	float stepped = (floor(x) + smoothstep(0.42, 0.58, fract(x))) / band_count;
	float soft = mix(d, stepped, band_strength);
	DIFFUSE_LIGHT += soft * att * LIGHT_COLOR / PI;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power) * clamp(nl + 0.4, 0.0, 1.0);
	DIFFUSE_LIGHT += rim * rim_strength * att * LIGHT_COLOR / PI;
	// A tiny lift keeps the half vector from being zero length (light straight behind the eye),
	// which would give NaN and paint the pixel black (update 11 guess at the black-on-Low models).
	vec3 h = normalize(LIGHT + VIEW + vec3(0.0, 0.0001, 0.0));
	float s = pow(clamp(dot(NORMAL, h), 0.0, 1.0), 24.0) * clamp(nl, 0.0, 1.0);
#ifdef DULL_CLOTH
	s *= 1.0 - 0.9 * smoothstep(0.8, 0.95, ROUGHNESS);   // armour shader: cloth hardly shines, leather and metal do
#endif
	SPECULAR_LIGHT += s * spec_strength * att * LIGHT_COLOR;
}
