// The Buried Court's candle wax: painted in vertex colour and solid, not see-through, which keeps it cheap.
// Wax looks like wax because light gets a little way into it, so its thin edges glow warm.
shader_type spatial;
render_mode diffuse_burley;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	// slow bands where one night's wax set over another's
	float band = 0.5 + 0.5 * sin(wpos.y * 9.0 + 1.4 * sin(wpos.x * 2.7 + wpos.z * 3.1));
	vec3 c = COLOR.rgb * mix(0.80, 1.04, band);
	ALBEDO = mix(c, c * vec3(1.15, 0.98, 0.74), rim * 0.7);
	ROUGHNESS = mix(0.38, 0.52, band);
	SPECULAR = 0.45;
	EMISSION = COLOR.rgb * vec3(1.0, 0.62, 0.30) * (0.03 + 0.10 * rim);
}
