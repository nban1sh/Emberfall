// Daylight through the chapel's stained glass: the window's picture on the floor, and the shaft it falls in.
// COLOR.a: 1 for the picture, less for a shaft, which fades towards its edges (UV) and its end.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D glass : source_color, filter_linear_mipmap_anisotropic;
uniform float glow = 1.0;

void fragment() {
	if (COLOR.a > 0.9) {
		ALBEDO = textureLod(glass, UV, 2.5).rgb * COLOR.rgb * glow;
	} else {
		float edge = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.75, UV.y);
		ALBEDO = COLOR.rgb * edge * (1.0 - UV.x) * COLOR.a * glow;
	}
}
