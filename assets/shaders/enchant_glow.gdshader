shader_type spatial;
// The light on an enchanted or tempered weapon: a slow wave along the blade in the enchantment's
// colour, brighter at its edges, and hot cracks breathing in the metal, more of them with each heat.
// The light is added; only the cracks cover the metal, or they would not show on bright steel.
render_mode blend_premul_alpha, unshaded, cull_back, shadows_disabled;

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
	vec3 p = at * 34.0;
	p += 0.9 * sin(p.yzx * 0.8 + TIME * 0.12);
	float a = abs(sin(p.x * 1.1 + 1.6 * sin(p.y * 0.55)) + sin(p.y * 0.75 + 1.3 * sin(p.z * 0.9 + p.x * 0.5)));
	float crack = 1.0 - smoothstep(0.02, 0.2 + 0.5 * heat, a);
	float where_hot = 0.5 + 0.5 * sin(at.y * 11.0 - TIME * 0.6 + 2.0 * sin(at.y * 5.0));
	crack *= smoothstep(0.9 - heat, 1.1 - heat * 0.6, where_hot + 0.25 * heat);
	float breath = 0.8 + 0.2 * sin(TIME * 1.6);
	vec3 deep = ember.rgb * ember.rgb;   // richer than the ember itself, so that pale ones keep their colour
	vec3 hot = mix(deep, ember.rgb * 1.5, crack * crack) * breath;
	ALPHA = clamp(crack * (0.55 + 0.4 * heat) + heat * 0.12, 0.0, 0.95) * step(0.01, heat);
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = glow.rgb * (0.1 + edge * 0.5) * wave + hot * ALPHA + ember.rgb * heat * breath * edge * 0.5;
}
