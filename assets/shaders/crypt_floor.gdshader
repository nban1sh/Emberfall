// The crypt's floors: worn paving with dirt, gravel or ash drifted into the joints and against the
// walls, damp patches that catch the firelight, and (in the vault) embers glowing in the cracks.
shader_type spatial;
render_mode diffuse_burley;

#include "res://assets/shaders/crypt_ground.gdshaderinc"

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	Ground g = ground_at(p, dFdx(p), dFdy(p), COLOR, TIME);
	ALBEDO = g.albedo;
	ROUGHNESS = g.rough;
	SPECULAR = g.spec;
	EMISSION = g.glow;
	NORMAL = normalize((VIEW_MATRIX * vec4(g.bump.x, sqrt(max(1.0 - dot(g.bump, g.bump), 0.05)), g.bump.y, 0.0)).xyz);
}
