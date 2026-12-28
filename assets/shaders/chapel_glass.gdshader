// The chapel's stained glass (art-src/chapel/glass.py). By day it glows into the room, by night out of it:
// scripts/chapel_glass.gd sets how much.
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D glass : source_color, filter_linear_mipmap_anisotropic;
uniform float glow = 0.5;

void fragment() {
	vec3 c = texture(glass, UV).rgb;
	ALBEDO = c * 0.45;
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
	EMISSION = c * glow;
}
