// The crypt's floors: worn paving with dirt, gravel or ash drifted into the joints and against the
// walls, damp patches that catch the firelight, and (in the vault) embers glowing in the cracks.
// Vertex colour rgb is the cave's own shading; alpha is 0 at the foot of a wall and 1 in the open.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D pave_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pave_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 pave_tint : source_color = vec4(1.0);
uniform vec4 dirt_tint : source_color = vec4(1.0);
uniform float pave_size = 3.0;      // metres one tile of the texture covers
uniform float dirt_size = 2.5;
uniform bool light_joints = false;  // the paving's joints are its lightest part, not its darkest
uniform float dirt = 0.4;           // 0 bare paving, 1 buried
uniform float wet = 0.0;
uniform float ember = 0.0;
uniform float pave_n_flip = 1.0;    // -1 for a normal map with green pointing up the picture

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = texture(noise_tex, p * 0.021).r;
	float n2 = texture(noise_tex, p * 0.093 + vec2(0.37, 0.11)).r;
	vec3 a = texture(pave_tex, p / pave_size).rgb;
	vec3 d = texture(dirt_tex, p / dirt_size).rgb;
	float la = dot(a, vec3(0.3, 0.59, 0.11));
	float high = clamp(light_joints ? 1.0 - la * 1.6 : la * 2.4, 0.0, 1.0);
	float edge = 1.0 - COLOR.a;

	// Dirt lies deepest by the walls and in patches, and fills the joints before it covers a stone.
	float cover = dirt + edge * 0.55 + (n1 - 0.5) * 1.5 + (n2 - 0.5) * 0.7;
	float m = smoothstep(high * 0.75, high * 0.75 + 0.42, cover);
	vec3 na = texture(pave_n, p / pave_size).xyz * 2.0 - 1.0;
	vec3 nd = texture(dirt_n, p / dirt_size).xyz * 2.0 - 1.0;
	na.y *= pave_n_flip;
	vec2 nn = mix(na.xy, nd.xy, m);

	// Paving stones differ a little from one patch to the next.
	vec3 c = mix(a * pave_tint.rgb * (0.78 + 0.5 * n2), d * dirt_tint.rgb * (0.8 + 0.4 * n1), m);
	float r = mix(0.82, 0.96, m);

	float puddle = 0.0;
	if (wet > 0.0) {
		float w = smoothstep(0.62 - wet * 0.22, 0.74 - wet * 0.22, 1.0 - n1 + (n2 - 0.5) * 0.35);
		puddle = w * smoothstep(0.75, 0.35, high * (1.0 - m) + 0.25 * m);
		float damp = max(w * 0.8, wet * 0.25);
		c *= mix(1.0, 0.5, damp);
		r = mix(r, 0.42, damp);
		r = mix(r, 0.1, puddle);
		nn *= 1.0 - 0.9 * puddle;
	}
	if (ember > 0.0) {
		float joint = (1.0 - smoothstep(0.05, 0.42, high)) * (1.0 - m * 0.8);
		float hot = smoothstep(0.5, 0.72, n1 + (n2 - 0.5) * 0.4);
		float pulse = 0.8 + 0.2 * sin(TIME * 0.9 + n2 * 18.0);
		EMISSION = vec3(1.0, 0.23, 0.03) * joint * hot * pulse * ember;
	}

	ALBEDO = c * pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ROUGHNESS = r;
	SPECULAR = mix(0.3, 0.6, puddle);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn.x, sqrt(max(1.0 - dot(nn, nn), 0.05)), nn.y, 0.0)).xyz);
}
