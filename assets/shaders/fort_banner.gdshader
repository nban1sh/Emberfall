shader_type spatial;
// The banners over the fort's square (scripts/fort_wins.gd): painted by vertex colour, all in one mesh.
// Alpha is how far down the cloth a point hangs: 0 at the rope, 1 at the tips. UV.x is which banner it is. The swing
// must stay straight from top to foot: cloth, border and sign lie millimetres apart and would cut through each other.
render_mode diffuse_lambert_wrap;

void vertex() {
	VERTEX.z += (sin(TIME * 1.3 + UV.x * 1.9) * 0.14 + sin(TIME * 2.9 + UV.x * 5.0) * 0.03) * COLOR.a;
}

void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ROUGHNESS = 0.95;
}
