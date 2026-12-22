shader_type spatial;
// The light on an enchanted or tempered weapon: a slow wave along the blade in the enchantment's
// colour, brighter at its edges, and embers breathing under the metal, stronger with each heat.
render_mode blend_add, unshaded, cull_back, shadows_disabled;

uniform vec4 glow : source_color = vec4(0.0);
uniform vec4 ember : source_color = vec4(0.0);
uniform float heat = 0.0;   // 0.25 for each heat the piece has been through
varying float along;
varying vec3 at;

void vertex() {
	along = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	at = VERTEX * mat3(vec3(length(MODEL_MATRIX[0].xyz), 0.0, 0.0), vec3(0.0, length(MODEL_MATRIX[1].xyz), 0.0), vec3(0.0, 0.0, length(MODEL_MATRIX[2].xyz)));
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float wave = 0.65 + 0.35 * sin(along * 9.0 - TIME * 2.2);
	vec3 p = at * 26.0;
	float vein = sin(p.x + 1.7 * sin(p.y * 0.7 + TIME * 0.5)) + sin(p.y * 1.1 + 1.9 * sin(p.z * 0.9)) + sin(p.z * 1.3 + p.x * 0.6 - TIME * 0.7);
	vein = smoothstep(1.6 - heat * 1.6, 2.6 - heat * 0.6, vein + 0.5);
	float breath = 0.8 + 0.2 * sin(TIME * 1.6);
	ALBEDO = glow.rgb * (0.1 + edge * 0.5) * wave + ember.rgb * heat * breath * (0.1 + 0.55 * vein + 0.5 * edge);
}
