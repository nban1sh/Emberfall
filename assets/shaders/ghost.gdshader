shader_type spatial;
// A shade of the dead: faint in the middle, bright at the edges, fading out toward the feet.
render_mode unshaded, cull_back, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.6, 0.9, 1.0, 1.0);
varying float up;

void vertex() {
	up = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - NODE_POSITION_WORLD.y;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	float lit = 0.5 + 0.5 * NORMAL.y;   // a little light from above, so the face and folds read
	ALBEDO = tint.rgb * (0.2 + 0.45 * lit + edge);
	ALPHA = clamp((0.38 + edge * 0.6) * smoothstep(0.0, 0.7, up) * (0.9 + 0.1 * sin(TIME * 1.7)), 0.0, 1.0);
}
