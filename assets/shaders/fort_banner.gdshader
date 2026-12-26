shader_type spatial;
// The banners over the fort's square (scripts/fort_wins.gd): painted by vertex colour, all in one mesh.
// Alpha is how far down the cloth a point hangs: 0 at the rope, 1 at the tips, which the wind moves most.
render_mode diffuse_lambert_wrap;

void vertex() {
	float down = COLOR.a * COLOR.a;
	VERTEX.z += (sin(TIME * 1.3 + VERTEX.x * 0.8) * 0.16 + sin(TIME * 2.9 + VERTEX.x * 2.1) * 0.04) * down;
}

void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ROUGHNESS = 0.95;
}
