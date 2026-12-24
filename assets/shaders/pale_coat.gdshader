shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_disabled;
// Old wax and bone dust over a creature that keeps its own hide underneath (crypt.gd DEEP_LOOK "bone").
uniform vec3 coat : source_color = vec3(0.70, 0.62, 0.48);
varying vec3 up_n;
varying vec3 at;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.5);
}

float blotch(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	up_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
}

void fragment() {
	float b = blotch(at * 7.0);
	float k = clamp(0.62 + up_n.y * 0.3 + (b - 0.5) * 0.5, 0.0, 0.94);
	ALBEDO = coat * (0.8 + 0.2 * b);
	ROUGHNESS = 0.85;
	ALPHA = k;
}
