// The crypt's ceilings: the walls' masonry (or bare rock) overhead, sooty, fallen away in patches to the rock
// behind. A lighter relation of crypt_wall.gdshader, since a roof can fill half the screen: no ground, embers or
// drips, one look-up where the wall takes up to three, no anisotropic filtering (it cost more than all the rest),
// and beyond FINE metres no bumps.
// Vertex colour rgb is the cave's own shading. scripts/crypt_builder.gd _roof_mat copies the walls' settings.
shader_type spatial;
render_mode diffuse_burley;

#include "res://assets/shaders/crypt_light.gdshaderinc"
#include "res://assets/shaders/crypt_stone_light.gdshaderinc"

uniform sampler2D wall_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wall_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 wall_tint : source_color = vec4(1.0);
uniform vec4 rock_tint : source_color = vec4(1.0);
uniform float wall_size = 3.0;
uniform float rock_size = 3.5;
uniform float wall_n_flip = 1.0;
uniform float grey = 0.0;
uniform float broken = 0.0;
uniform float dark = 0.4;            // against the walls' own colour

const float FINE = 16.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void lay(sampler2D tex, sampler2D nrm, float size, float flip, vec3 p, vec3 dx, vec3 dy, vec3 w, bool fine,
		out vec3 col, out vec3 lean) {
	col = vec3(0.0);
	lean = vec3(0.0);
	p /= size; dx /= size; dy /= size;
	if (w.y > 0.0) {
		col += textureGrad(tex, p.xz, dx.xz, dy.xz).rgb * w.y;
		if (fine) {
			vec2 n = textureGrad(nrm, p.xz, dx.xz, dy.xz).xy * 2.0 - 1.0;
			lean += vec3(n.x, 0.0, n.y * flip) * w.y;
		}
	}
	if (w.x > 0.0) {
		vec2 u = vec2(p.z, -p.y), a = vec2(dx.z, -dx.y), b = vec2(dy.z, -dy.y);
		col += textureGrad(tex, u, a, b).rgb * w.x;
		if (fine) {
			vec2 n = textureGrad(nrm, u, a, b).xy * 2.0 - 1.0;
			lean += vec3(0.0, -n.y * flip, n.x) * w.x;
		}
	}
	if (w.z > 0.0) {
		vec2 u = vec2(p.x + 0.37, -p.y), a = vec2(dx.x, -dx.y), b = vec2(dy.x, -dy.y);
		col += textureGrad(tex, u, a, b).rgb * w.z;
		if (fine) {
			vec2 n = textureGrad(nrm, u, a, b).xy * 2.0 - 1.0;
			lean += vec3(n.x, -n.y * flip, 0.0) * w.z;
		}
	}
}

void fragment() {
	vec3 p = wpos;
	vec3 dx = dFdx(p) * 0.6, dy = dFdy(p) * 0.6;     // a little sharper, for want of anisotropic filtering
	bool fine = -VERTEX.z < FINE;
	vec3 n = wnrm / max(length(wnrm), 1e-5);
	// Sharp weights: nearly every spot is painted from one side only.
	vec3 w = abs(n) * vec3(1.0, 1.15, 1.0);
	w = max(w - max(w.x, max(w.y, w.z)) * 0.88, vec3(0.0));
	w /= max(w.x + w.y + w.z, 1e-5);

	float n1 = texture(noise_tex, p.xz * 0.03).r;
	float n2 = texture(noise_tex, p.xz * 0.12 + vec2(0.4, 0.7)).r;
	float gone = broken > 0.0 ? (n1 - 0.5) * 2.2 + (n2 - 0.5) * 0.9 + broken - 0.5 : -1.0;

	vec3 c = vec3(0.0), lean = vec3(0.0);
	float k = 0.0;
	if (gone < 0.38) {
		lay(wall_tex, wall_n, wall_size, wall_n_flip, p, dx, dy, w, fine, c, lean);
		float l = dot(c, vec3(0.3, 0.59, 0.11));
		k = smoothstep(0.0, 0.16, gone - clamp(l * 2.4, 0.0, 1.0) * 0.22);
		c = mix(c, vec3(l), grey) * wall_tint.rgb * (0.75 + 0.5 * n2);
	} else {
		k = 1.0;
	}
	if (k > 0.0) {
		vec3 rc, rl;
		lay(rock_tex, rock_n, rock_size, 1.0, p, dx, dy, w, fine, rc, rl);
		c = mix(c, rc * rock_tint.rgb * (0.7 + 0.6 * n2), k);
		lean = mix(lean, rl * 1.3, k);
	}
	c *= pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * dark;
	vec3 nn = normalize(n + lean - n * dot(lean, n));

	ALBEDO = c;
	EMISSION = half_light(c, nn);
	ROUGHNESS = 0.9;
	bump_n = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	bump_shine = shine(bump_n, 0.93, 0.3);
}
