// Shared lighting for every character, creature and monster, so models from different packs sit
// together. Soft wrap light with a gentle step toward bands, a soft rim, no hard highlights.
// Settings come from data/art.json "char_style" through scripts/char_style.gd.

#include "res://assets/shaders/crypt_light.gdshaderinc"

uniform float band_count = 3.0;
uniform float band_strength : hint_range(0.0, 1.0) = 0.35;
uniform float wrap : hint_range(0.0, 1.0) = 0.35;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.18;
uniform float rim_power = 3.0;
uniform float spec_strength : hint_range(0.0, 1.0) = 0.08;

// Down in the crypt, pale cloth and skin would outshine the stone round them: the paler, the more is held back.
// cam_y: the camera's height. Portraits are drawn up in the daylight even while the player is below.
float below(float cam_y) {
	return crypt_in * step(cam_y, -20.0);
}

vec3 crypt_tone(vec3 c, float cam_y) {
	return c * mix(vec3(1.0), vec3(0.86, 0.83, 0.90) / (1.0 + 1.3 * dot(c, vec3(0.3, 0.59, 0.11))), below(cam_y));
}

#ifdef PEOPLE
// 1 on bare skin, and 1 on hair: set in fragment(). Hair also hands over which way its strands run.
varying float skin_here;
#endif
#ifdef STRANDS
varying float strand_shift;
#endif

void light() {
	// A model with a broken normal (zero length, or NaN from a normal map on a mesh with no tangents)
	// would light as NaN: black on Low and a white glowing blob where glow is on. Go by the light
	// alone there, so the pixel still gets lit.
	vec3 nrm = NORMAL;
	if (any(isnan(nrm)) || dot(nrm, nrm) < 1e-8) {
		nrm = LIGHT;
	}
	float nl = dot(nrm, LIGHT);
	float att = clamp(ATTENUATION, 0.0, 1.0);
	float d = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float x = d * band_count;
	float stepped = (floor(x) + smoothstep(0.42, 0.58, fract(x))) / band_count;
	float soft = mix(d, stepped, band_strength);
	float rim = pow(1.0 - clamp(dot(nrm, VIEW), 0.0, 1.0), rim_power) * clamp(nl + 0.4, 0.0, 1.0);
	vec3 shade = vec3(soft);
#ifdef PEOPLE
	// Skin: no steps in the light, and where it turns away from the sun it goes warm and red, not grey.
	float round_light = smoothstep(0.0, 1.0, clamp((nl + 0.30) / 1.25, 0.0, 1.0));
	vec3 flesh = vec3(round_light) + vec3(0.11, 0.028, 0.012) * smoothstep(-0.45, 0.05, nl) * (1.0 - smoothstep(0.10, 0.65, nl));
	shade = mix(shade, flesh, skin_here);
#endif
	vec3 diffuse = (shade + rim * rim_strength) * att * LIGHT_COLOR / PI;
	diffuse *= mix(1.0, 1.0 / (1.0 + 1.0 * dot(ALBEDO, vec3(0.3, 0.59, 0.11))), below(INV_VIEW_MATRIX[3].y));
	// A tiny lift keeps the half vector from being zero length (light straight behind the eye).
	vec3 h = normalize(LIGHT + VIEW + vec3(0.0, 0.0001, 0.0));
	float s = pow(clamp(dot(nrm, h), 0.0, 1.0), 24.0) * clamp(nl, 0.0, 1.0);
#ifdef DULL_CLOTH
	s *= 1.0 - 0.9 * smoothstep(0.8, 0.95, ROUGHNESS);   // armour shader: cloth hardly shines, leather and metal do
#endif
#ifdef PEOPLE
	// a wide, faint sheen on skin in place of the small plastic spot
	float sheen = pow(clamp(dot(nrm, h), 0.0, 1.0), 7.0) * clamp(nl, 0.0, 1.0) * 0.30;
	s = mix(s, sheen, skin_here);
#endif
#ifdef STRANDS
	// a broad soft sheen that breaks up along the strands, never a hard spot
	s = pow(clamp(dot(nrm, h), 0.0, 1.0), 9.0) * clamp(nl + 0.1, 0.0, 1.0) * 0.55 * (0.12 + 0.88 * strand_shift * strand_shift);
#endif
	vec3 spec = s * spec_strength * att * LIGHT_COLOR;
	// Last guard: never add NaN or infinity to the pixel.
	if (!any(isnan(diffuse)) && !any(isinf(diffuse))) {
		DIFFUSE_LIGHT += diffuse;
	}
	if (!any(isnan(spec)) && !any(isinf(spec))) {
		SPECULAR_LIGHT += spec;
	}
}
