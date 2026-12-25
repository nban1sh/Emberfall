// The crypt's walls: masonry (or bare rock) that breaks away to the living rock behind it, stained by
// damp and dust, with the ground outside banked up against its foot.
// Vertex colour rgb is the cave's own shading; alpha is as for the floor (0 against the rock, 1 in the
// open), so the lowest hand's breadth of wall is coloured exactly like the floor it meets.
shader_type spatial;
render_mode diffuse_burley;

#include "res://assets/shaders/crypt_ground.gdshaderinc"
#include "res://assets/shaders/crypt_stone_light.gdshaderinc"

uniform sampler2D wall_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 wall_tint : source_color = vec4(1.0);
uniform vec4 rock_tint : source_color = vec4(1.0);
uniform vec4 stain : source_color = vec4(0.3, 0.3, 0.3, 1.0);  // what damp turns the stone
uniform vec4 moss : source_color = vec4(0.0);                  // a is how much grows
uniform float wall_size = 3.0;
uniform float rock_size = 3.5;
uniform float wall_n_flip = 1.0;
uniform float grey = 0.0;            // how much of the masonry's own colour is taken out
uniform float broken = 0.0;          // 0 whole masonry, 1 mostly fallen
uniform bool wall_light_joints = false;
uniform float top_y = 5.0;           // above this the masonry gives way to rock
uniform float floor_y = 0.0;
uniform float bank = 0.35;           // how high the ground drifts up the wall, in metres

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// One surface laid on from the sides (and from above where the wall leans over). lean is how far its
// bumps push the normal, in world space.
void lay(sampler2D tex, sampler2D nrm, float size, float flip, vec3 p, vec3 dx, vec3 dy, vec3 w,
		out vec3 col, out vec3 lean) {
	col = vec3(0.0);
	lean = vec3(0.0);
	p /= size; dx /= size; dy /= size;
	if (w.x > 0.0) {
		vec2 u = vec2(p.z, -p.y), a = vec2(dx.z, -dx.y), b = vec2(dy.z, -dy.y);
		vec2 n = textureGrad(nrm, u, a, b).xy * 2.0 - 1.0;
		col += textureGrad(tex, u, a, b).rgb * w.x;
		lean += vec3(0.0, -n.y * flip, n.x) * w.x;
	}
	if (w.z > 0.0) {
		vec2 u = vec2(p.x + 0.37, -p.y), a = vec2(dx.x, -dx.y), b = vec2(dy.x, -dy.y);
		vec2 n = textureGrad(nrm, u, a, b).xy * 2.0 - 1.0;
		col += textureGrad(tex, u, a, b).rgb * w.z;
		lean += vec3(n.x, -n.y * flip, 0.0) * w.z;
	}
	if (w.y > 0.0) {
		vec2 n = textureGrad(nrm, p.xz, dx.xz, dy.xz).xy * 2.0 - 1.0;
		col += textureGrad(tex, p.xz, dx.xz, dy.xz).rgb * w.y;
		lean += vec3(n.x, 0.0, n.y * flip) * w.y;
	}
}

void fragment() {
	vec3 p = wpos;
	vec3 dx = dFdx(p), dy = dFdy(p);
	float h = p.y - floor_y;
	vec3 n = wnrm / max(length(wnrm), 1e-5);
	// Where the rock folds sharply the smoothed normal can point along the face; go by the face itself
	// there, or the stone smears.
	vec3 face = cross(dy, dx);
	face = length(face) > 1e-12 ? normalize(face) : n;   // no screen slope (tiny or edge-on): NaN otherwise
	face *= dot(face, n) < 0.0 ? -1.0 : 1.0;
	vec3 w = pow(abs(mix(n, face, smoothstep(0.9, 0.7, dot(face, n)))), vec3(5.0));
	w.y *= smoothstep(0.45, 0.8, abs(n.y));
	float wsum = w.x + w.y + w.z;
	w = wsum > 1e-4 ? w / wsum : vec3(0.5, 0.0, 0.5);   // 0/0 would paint the pixel NaN
	// A side that adds next to nothing fades out before it is left out: each one costs up to six textures.
	w = max(w - 0.07, vec3(0.0));
	w /= w.x + w.y + w.z;

	// Two scales of noise that run along the wall, whichever way it faces.
	vec2 along = vec2((p.x + p.z * 0.83), p.y * 1.25);
	float n1 = texture(noise_tex, along * 0.03).r;
	float n2 = texture(noise_tex, along * 0.12 + vec2(0.4, 0.7)).r;
	float drip = texture(noise_tex, vec2(along.x * 0.16, p.y * 0.012)).r;   // runs down the wall

	vec3 c, lean;
	lay(wall_tex, wall_n, wall_size, wall_n_flip, p, dx, dy, w, c, lean);
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	float high = clamp(wall_light_joints ? 1.0 - l * 1.6 : l * 2.4, 0.0, 1.0);
	if (wall_light_joints) {
		c *= mix(0.35, 1.0, smoothstep(0.0, 0.3, high));
	}
	c = mix(c, vec3(l), grey) * wall_tint.rgb * (0.75 + 0.5 * n2);

	// The masonry falls away stone by stone, from the top down and in patches.
	if (broken > 0.0) {
		float gone = (n1 - 0.5) * 2.2 + (n2 - 0.5) * 0.9 + broken - 0.5 + smoothstep(top_y - 2.4, top_y + 1.6, h + (n1 - 0.5) * 4.0) * 1.6;
		float k = smoothstep(0.0, 0.16, gone - high * 0.22);
		if (k > 0.0) {
			vec3 rc, rl;
			lay(rock_tex, rock_n, rock_size, 1.0, p, dx, dy, w, rc, rl);
			c = mix(c, rc * rock_tint.rgb * (0.7 + 0.6 * n2), k);
			lean = mix(lean, rl * 1.3, k);
			high = mix(high, clamp(dot(rc, vec3(0.6)), 0.0, 1.0), k);
			// the broken edge stands proud and throws a dark line on the rock behind
			c *= 1.0 - 0.45 * smoothstep(0.0, 0.5, k) * (1.0 - smoothstep(0.1, 0.4, gone - high * 0.22));
		}
	}

	// Damp: dark runs from above and a tide line above the ground.
	float low = 1.0 - smoothstep(0.2, 2.4, h + (n2 - 0.5) * 1.6);
	float damp = clamp(smoothstep(0.5, 0.85, drip) * smoothstep(0.3, 2.0, h) * 0.6 + low * 0.45, 0.0, 1.0);
	c = mix(c, c * stain.rgb * 2.0, damp);
	float r = mix(0.93, mix(0.8, 0.5, wet), damp);
	if (moss.a > 0.0) {
		float g = smoothstep(0.62, 1.05, moss.a * (low * 0.7 + smoothstep(0.5, 0.85, drip) * 0.3) + n2 * 0.55 + (0.5 - high) * 0.3);
		c = mix(c, moss.rgb * (0.6 + 0.8 * l), g * 0.8);
		r = mix(r, 0.95, g);
	}
	vec3 glow = vec3(0.0);
	if (ember > 0.0) {
		float crack = 1.0 - smoothstep(0.04, 0.3, high);
		glow = vec3(1.0, 0.23, 0.03) * crack * smoothstep(0.5, 0.7, n1 + low * 0.12) * low * ember
				* (0.8 + 0.2 * sin(TIME * 0.9 + n2 * 18.0));
	}
	c *= pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec3 nn = normalize(n + lean - n * dot(lean, n));
	float spec = 0.3;

	// The ground: the floor itself at the very foot, then its loose dirt lying up against the stones.
	float reach = bank * (0.35 + 1.5 * n2) + (0.45 - high) * 0.22;
	float g = 1.0 - smoothstep(-0.09, 0.09, h - max(reach, 0.1));
	if (g > 0.0) {
		float up = smoothstep(0.05, 0.22, h);
		Ground f;
		vec3 gn = vec3(0.0, 1.0, 0.0);
		if (up < 1.0) {
			f = ground_at(p.xz, dx.xz, dy.xz, COLOR, TIME);
			gn = normalize(vec3(f.bump.x, sqrt(max(1.0 - dot(f.bump, f.bump), 0.05)), f.bump.y));
		} else {   // all loose dirt here: nothing of the floor shows
			f.albedo = vec3(0.0);
			f.rough = 0.95;
			f.spec = 0.3;
			f.glow = vec3(0.0);
		}
		if (up > 0.0) {
			vec3 dc, dl;
			lay(dirt_tex, dirt_n, dirt_size, 1.0, p, dx, dy, w, dc, dl);
			dc *= dirt_tint.rgb * pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * (1.0 - 0.5 * wet * 0.25);
			f.albedo = mix(f.albedo, dc, up);
			f.glow *= 1.0 - up;
			f.rough = mix(f.rough, 0.95, up);
			vec3 soft = normalize(n + vec3(0.0, 0.8, 0.0));
			gn = normalize(mix(gn, normalize(soft + dl - soft * dot(dl, soft)), up));
		}
		c = mix(c, f.albedo, g);
		r = mix(r, f.rough, g);
		spec = mix(spec, f.spec, g);
		glow = mix(glow, f.glow, g);
		nn = normalize(mix(nn, gn, g));
	}

	ALBEDO = c;
	EMISSION = glow + half_light(c, nn);
	ROUGHNESS = 0.9;
	bump_n = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	bump_shine = shine(bump_n, r, spec);
}
