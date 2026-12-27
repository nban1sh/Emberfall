// What the crypt's ground looks like at a point, shared by crypt_floor.gdshader and by the foot of
// the walls in crypt_wall.gdshader, so that the ground runs up the rock with no line between them.
// dx and dy are the screen derivatives of p.
#include "res://assets/shaders/crypt_light.gdshaderinc"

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
uniform float ember_spread = 0.0;   // more of the ground glows, 0 to about 0.2
uniform float pave_n_flip = 1.0;    // -1 for a normal map with green pointing up the picture


struct Ground {
	vec3 albedo;
	vec2 bump;      // how far the normal leans along world x and z
	float rough;
	float spec;
	vec3 glow;
};

// shade: the cave's vertex colour. rgb is its shading; a is 0 at the foot of a wall and 1 in the open.
Ground ground_at(vec2 p, vec2 dx, vec2 dy, vec4 shade, float now) {
	Ground g;
	float n1 = textureGrad(noise_tex, p * 0.021, dx * 0.021, dy * 0.021).r;
	float n2 = textureGrad(noise_tex, p * 0.093 + vec2(0.37, 0.11), dx * 0.093, dy * 0.093).r;
	vec2 pp = p / pave_size;
	vec2 pd = p / dirt_size;
	vec3 a = textureGrad(pave_tex, pp, dx / pave_size, dy / pave_size).rgb;
	float la = dot(a, vec3(0.3, 0.59, 0.11));
	float high = clamp(light_joints ? 1.0 - la * 1.6 : la * 2.4, 0.0, 1.0);
	float edge = 1.0 - shade.a;

	// Dirt lies deepest by the walls and in patches, and fills the joints before it covers a stone.
	float cover = dirt + edge * 0.55 + smoothstep(0.55, 0.95, edge) * 0.9 + (n1 - 0.5) * 1.5 + (n2 - 0.5) * 0.7;
	float m = smoothstep(high * 0.75, high * 0.75 + 0.42, cover);
	// Only what shows is looked up: most of the floor is either bare stone or buried.
	vec3 d = vec3(0.0), na = vec3(0.0), nd = vec3(0.0);
	if (m > 0.0) {
		d = textureGrad(dirt_tex, pd, dx / dirt_size, dy / dirt_size).rgb;
		nd = textureGrad(dirt_n, pd, dx / dirt_size, dy / dirt_size).xyz * 2.0 - 1.0;
	}
	if (m < 1.0) {
		na = textureGrad(pave_n, pp, dx / pave_size, dy / pave_size).xyz * 2.0 - 1.0;
		na.y *= pave_n_flip;
	}
	g.bump = mix(na.xy, nd.xy, m);

	// Paving stones differ a little from one patch to the next.
	vec3 c = mix(a * pave_tint.rgb * (0.78 + 0.5 * n2), d * dirt_tint.rgb * (0.8 + 0.4 * n1), m);
	float r = mix(0.82, 0.96, m);

	float puddle = 0.0;
	if (wet > 0.0) {
		float w = smoothstep(0.62 - wet * 0.22, 0.74 - wet * 0.22, 1.0 - n1 + (n2 - 0.5) * 0.35);
		w *= smoothstep(0.0, 0.35, shade.a);     // water doesn't stand on the slope at a wall's foot
		puddle = w * smoothstep(0.75, 0.35, high * (1.0 - m) + 0.25 * m);
		float damp = max(w * 0.8, wet * 0.25);
		c *= mix(1.0, 0.5, damp);
		r = mix(r, 0.42, damp);
		r = mix(r, 0.1, puddle);
		g.bump *= 1.0 - 0.9 * puddle;
	}
	g.glow = vec3(0.0);
	if (ember > 0.0) {
		float joint = (1.0 - smoothstep(0.05, 0.42, high)) * (1.0 - m * 0.8);
		float hot = smoothstep(0.5 - ember_spread, 0.72 - ember_spread, n1 + (n2 - 0.5) * 0.4);
		float pulse = 0.8 + 0.2 * sin(now * 0.9 + n2 * 18.0);
		g.glow = vec3(1.0, 0.23, 0.03) * joint * hot * pulse * ember;
	}
	g.albedo = c * pow(max(shade.rgb, vec3(0.0)), vec3(2.2));
	g.rough = r;
	g.spec = mix(0.3, 0.6, puddle);
	return g;
}
