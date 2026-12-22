// The crypt's rubble, bones, urns, irons and the rest (assets/crypt/decor): painted in vertex colour,
// with stone grain added where the paint's alpha asks for it.
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D grain_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);     // the stone of this part of the crypt; bone, wood and iron keep their paint
uniform float grain_size = 1.4;
uniform float grain_mean = 0.19;    // the texture's average brightness, so grain keeps the paint's tone

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = mat3(MODEL_MATRIX) * NORMAL;
	wnrm = wn / max(length(wn), 1e-5);   // a zero normal would give NaN: black on Low, a white blob with glow
}

void fragment() {
	vec3 w = wnrm * wnrm;
	vec3 p = wpos / grain_size;
	vec3 g = texture(grain_tex, p.zy).rgb * w.x + texture(grain_tex, p.xz) .rgb * w.y + texture(grain_tex, p.xy).rgb * w.z;
	float k = dot(g, vec3(0.3, 0.59, 0.11)) / grain_mean;
	ALBEDO = COLOR.rgb * mix(vec3(0.85), tint.rgb, smoothstep(0.55, 0.8, COLOR.a)) * mix(1.0, clamp(k, 0.35, 1.9), COLOR.a * 0.75);
	ROUGHNESS = mix(0.62, 0.92, COLOR.a);
	SPECULAR = 0.35;
}
