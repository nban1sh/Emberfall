// Barrels, crates and chests above ground (assets/props/stores, made by art-src/stores): vertex colour gives the
// paint, with its shade and lit edges; one of the crypt's painted surfaces gives the grain. One material for all.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2DArray paint : source_color, filter_linear_mipmap, repeat_enable;
uniform float paint_mean = 0.214;    // mid grey, linear: the average of every surface

varying flat float layer;

void vertex() {
	layer = floor(UV2.x + 0.5);
}

void fragment() {
	vec3 g = texture(paint, vec3(UV, layer)).rgb / paint_mean;
	ALBEDO = COLOR.rgb * mix(vec3(1.0), g, clamp(COLOR.a * 1.4, 0.3, 1.0));
	bool iron = layer > 1.5 && layer < 2.5;
	ROUGHNESS = iron ? 0.5 : 0.85;
	SPECULAR = iron ? 0.6 : 0.3;
}
