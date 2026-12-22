shader_type spatial;
// The light on an enchanted weapon: a slow wave along the blade, brighter at its edges.
render_mode blend_add, unshaded, cull_back, shadows_disabled;

uniform vec4 glow : source_color = vec4(1.0);
varying float along;

void vertex() {
	along = VERTEX.y * length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float wave = 0.65 + 0.35 * sin(along * 9.0 - TIME * 2.2);
	ALBEDO = glow.rgb * (0.1 + edge * 0.5) * wave;
}
