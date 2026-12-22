shader_type spatial;
// A flame of the Ember Forge: one card that turns toward the viewer, licked into shape by noise.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 col : source_color = vec4(1.0, 0.54, 0.23, 1.0);
uniform float seed = 0.0;
uniform float strength = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 to = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 z = normalize(vec3(to.x, 0.001, to.z));
	// Straight above the flame z is vertical and the cross is zero; normalizing that gives NaN
	// (black on Low, a white blob with glow on), so fall back to world x there.
	vec3 side = cross(vec3(0.0, 1.0, 0.0), z);
	float side_len = length(side);
	vec3 x = side_len > 1e-6 ? side / side_len : vec3(1.0, 0.0, 0.0);
	float s = length(MODEL_MATRIX[1].xyz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(MODEL_MATRIX[3].xyz + (x * VERTEX.x + vec3(0.0, VERTEX.y, 0.0)) * s, 1.0)).xyz;
}

void fragment() {
	// max(): MSAA can extrapolate UV.y a hair past 1, and pow(up, 0.8) of a negative up gives NaN
	// (black on Low, a white blob with glow on). The flame is 0 below up = 0 anyway.
	float up = max(1.0 - UV.y, 0.0);
	float t = TIME * 1.5 + seed;
	float n = noise(vec2(UV.x * 4.0 + seed, UV.y * 3.0 + t * 1.6)) * 0.65 + noise(vec2(UV.x * 9.0 - seed, UV.y * 7.0 + t * 2.7)) * 0.35;
	float x = (UV.x - 0.5) * 2.0 + (n - 0.5) * 0.9 * up;
	float width = mix(0.85, 0.12, pow(up, 0.8)) * smoothstep(0.0, 0.1, up + 0.04);
	float body = 1.0 - smoothstep(width * 0.35, width, abs(x));
	body *= smoothstep(1.0, 0.45, up + (n - 0.5) * 0.9) * smoothstep(0.0, 0.12, up);
	float core = body * body * (1.0 - up);
	ALBEDO = (col.rgb * body + mix(col.rgb, vec3(1.0), 0.65) * core * 0.8) * strength;
}
